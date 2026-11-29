#!/usr/bin/env bash
# ==============================================================================
# Self-Contained Hot-Fix: Async Long-Job Polling & 2,000-Host AAP Pagination
# ==============================================================================
# 1. Takes pre-update Podman snapshot of deepagent-ansible-mcp.
# 2. Patches /app/ansible_mcp_server.py inside deepagent-ansible-mcp:
#    - Adds timeout=15 to AAP HTTP calls
#    - Async launch for long-running templates (Unified Fleet Patch, Patch Fleet, Reboot Fleet)
#    - Adds ansible_check_job_status(job_id, wait_seconds=120)
#    - Adds AAP 'next' pagination loops in ansible_evaluate_job_run(job_id)
# 3. Updates fleet_patcher & ha_cluster_patcher bindings in PostgreSQL (hitl DB).
# 4. Runs verification checks and auto-rolls back on failure.
# ==============================================================================
set -uo pipefail

SNAPSHOT_TAG="backup_longjob_$(date +%Y%m%d_%H%M%S)"
TARGET_CONTAINER="deepagent-ansible-mcp"
DB_CONTAINER="deepagent-hitl-db"

echo "================================================================================"
echo "  DeepAgent Hot-Fix: Async Long-Job Framework & AAP Pagination"
echo "================================================================================"

echo "[1/5] Taking pre-update Podman snapshot (${TARGET_CONTAINER}:${SNAPSHOT_TAG})..."
if ! podman commit "${TARGET_CONTAINER}" "localhost/${TARGET_CONTAINER}:${SNAPSHOT_TAG}" >/dev/null 2>&1; then
    echo "ERROR: Failed to snapshot ${TARGET_CONTAINER}. Aborting."
    exit 1
fi
echo "  Snapshot saved: localhost/${TARGET_CONTAINER}:${SNAPSHOT_TAG}"

rollback() {
    echo ""
    echo "ERROR DETECTED! Rolling back ${TARGET_CONTAINER} to localhost/${TARGET_CONTAINER}:${SNAPSHOT_TAG}..."
    podman stop -t 5 "${TARGET_CONTAINER}" >/dev/null 2>&1 || true
    podman rm -f "${TARGET_CONTAINER}" >/dev/null 2>&1 || true
    podman run -d --name "${TARGET_CONTAINER}" --pod deepagent-prod-pod -w /app \
        "localhost/${TARGET_CONTAINER}:${SNAPSHOT_TAG}" python ansible_mcp_server.py >/dev/null
    echo "Rollback complete."
    exit 1
}

echo "[2/5] Applying idempotent patch to /app/ansible_mcp_server.py inside ${TARGET_CONTAINER}..."
if ! podman exec -i "${TARGET_CONTAINER}" python3 - << 'PY_PATCH'
import re, sys

path = "/app/ansible_mcp_server.py"
with open(path, "r") as f:
    src = f.read()

if "def ansible_check_job_status(" in src and "_resolve_next_url" in src:
    print("  Already patched (idempotent skip).")
    sys.exit(0)

# 1. Ensure wait_for_completion and get_job_output have timeout=15
src = src.replace(
    "resp = requests.get(url, headers=get_headers, verify=False)",
    "resp = requests.get(url, headers=get_headers, verify=False, timeout=15)"
)

# 2. Inject _get_aap_credentials and LONG_RUNNING_TEMPLATES before wait_for_completion
helper_block = '''def _get_aap_credentials() -> tuple:
    """Resolves AAP host and token from PostgreSQL system_settings with environment fallback."""
    aap_host = None
    aap_token = None
    conn = get_db_connection()
    cur = conn.cursor()
    try:
        cur.execute("SELECT key, value FROM system_settings WHERE key IN ('aap_host', 'aap_token');")
        rows = dict(cur.fetchall())
        aap_host = rows.get("aap_host")
        aap_token = rows.get("aap_token")
    except Exception as e:
        logger.warning(f"Could not read AAP credentials from system_settings: {e}")
    finally:
        cur.close()
        conn.close()
    if not aap_host:
        aap_host = os.getenv("AAP_HOST", "")
    if not aap_token:
        aap_token = os.getenv("AAP_TOKEN", "")
    return aap_host, aap_token

LONG_RUNNING_TEMPLATES = {"Unified Fleet Patch", "Patch Fleet", "Reboot Fleet"}

'''
if "_get_aap_credentials" not in src:
    src = src.replace("def wait_for_completion(", helper_block + "def wait_for_completion(")

# 3. Update run_ansible_job_logic signature & async return
src = src.replace(
    "def run_ansible_job_logic(template_name: str, extra_vars: Dict[str, Any], is_high_risk: bool = False) -> str:",
    "def run_ansible_job_logic(template_name: str, extra_vars: Dict[str, Any], is_high_risk: bool = False, async_mode: Optional[bool] = None) -> str:"
)

old_launch_block = """        job_id = launch_job(template_id, extra_vars, headers, api_base)
        status = wait_for_completion(job_id, headers, api_base)"""
new_launch_block = """        job_id = launch_job(template_id, extra_vars, headers, api_base)
        use_async = async_mode if async_mode is not None else (template_name in LONG_RUNNING_TEMPLATES)
        if use_async:
            return json.dumps({
                "status": "launched",
                "job_id": job_id,
                "template": template_name,
                "async": True,
                "message": "Long-running job launched asynchronously. Poll status using ansible_check_job_status(job_id) until finished, then call ansible_evaluate_job_run(job_id)."
            })
        status = wait_for_completion(job_id, headers, api_base)"""
if "use_async" not in src:
    assert old_launch_block in src, "Could not locate launch_job block in ansible_mcp_server.py"
    src = src.replace(old_launch_block, new_launch_block, 1)

# 4. Replace ansible_evaluate_job_run with paginated version + ansible_check_job_status
eval_pattern = re.compile(
    r"@mcp\.tool\(\)\ndef ansible_evaluate_job_run\(job_id: int\) -> str:.*?except Exception as e:\n\s+logger\.error\(f\"Error in evaluate_job_run\(\{job_id\}\): \{e\}\"\)\n\s+return json\.dumps\(\{\"error\": str\(e\), \"job_id\": job_id\}\)",
    re.DOTALL
)

new_tools_block = '''def _resolve_next_url(api_base: str, next_val: Optional[str]) -> Optional[str]:
    """Resolves relative or absolute AAP pagination 'next' URLs."""
    if not next_val:
        return None
    if next_val.startswith("http://") or next_val.startswith("https://"):
        return next_val
    from urllib.parse import urlparse
    parsed = urlparse(api_base)
    origin = f"{parsed.scheme}://{parsed.netloc}"
    return f"{origin}{next_val}" if next_val.startswith("/") else f"{api_base.rstrip('/')}/{next_val}"

@mcp.tool()
def ansible_check_job_status(job_id: int, wait_seconds: int = 120) -> str:
    """Polls an asynchronously launched AAP job up to wait_seconds (default 120s, max 180s).
    Returns immediately once the job finishes, or returns status='running' if still in progress.
    """
    aap_host, aap_token = _get_aap_credentials()
    aap_host = aap_host or "127.0.0.1:5000"
    aap_token = aap_token or "mock-token"
    headers = {"Authorization": f"Bearer {aap_token}", "Content-Type": "application/json"}
    get_headers = {"Authorization": f"Bearer {aap_token}"}
    bounded_wait = max(0, min(int(wait_seconds), 180))
    try:
        api_base = get_aap_api_base(aap_host, headers)
        url = f"{api_base}/jobs/{job_id}/"
        deadline = time.time() + bounded_wait
        while True:
            resp = requests.get(url, headers=get_headers, verify=False, timeout=15)
            resp.raise_for_status()
            last_status = resp.json().get("status", "unknown")
            if last_status in ["successful", "failed", "error", "canceled"]:
                return json.dumps({"job_id": job_id, "status": last_status, "finished": True})
            if time.time() >= deadline:
                return json.dumps({
                    "job_id": job_id,
                    "status": last_status,
                    "finished": False,
                    "message": "Job still running in AAP. Call ansible_check_job_status(job_id) again to continue waiting."
                })
            time.sleep(min(5, max(1, int(deadline - time.time()))))
    except Exception as e:
        logger.error(f"Error in ansible_check_job_status({job_id}): {e}")
        return json.dumps({"job_id": job_id, "error": str(e)})

@mcp.tool()
def ansible_evaluate_job_run(job_id: int) -> str:
    """Deterministically queries AAP job_host_summaries and failed job_events across all pages."""
    aap_host, aap_token = _get_aap_credentials()
    aap_host = aap_host or "127.0.0.1:5000"
    aap_token = aap_token or "mock-token"
    headers = {"Authorization": f"Bearer {aap_token}", "Content-Type": "application/json"}
    get_headers = {"Authorization": f"Bearer {aap_token}"}
    try:
        api_base = get_aap_api_base(aap_host, headers)
        sum_url = f"{api_base}/jobs/{job_id}/job_host_summaries/?page_size=1000"
        successful_hosts = []
        failed_hosts = set()
        offline_hosts = set()
        while sum_url:
            sum_resp = requests.get(sum_url, headers=get_headers, verify=False, timeout=15)
            if sum_resp.status_code != 200:
                logger.warning(f"Failed to query job_host_summaries on {sum_url}: {sum_resp.status_code}")
                break
            sum_data = sum_resp.json()
            for item in sum_data.get("results", []):
                h_name = item.get("summary_fields", {}).get("host", {}).get("name", "unknown")
                if item.get("dark"):
                    offline_hosts.add(h_name)
                elif item.get("failed"):
                    failed_hosts.add(h_name)
                else:
                    successful_hosts.append(h_name)
            sum_url = _resolve_next_url(api_base, sum_data.get("next"))

        failed_details = {}
        if failed_hosts:
            ev_url = f"{api_base}/jobs/{job_id}/job_events/?failed=true&page_size=100"
            while ev_url:
                ev_resp = requests.get(ev_url, headers=get_headers, verify=False, timeout=15)
                if ev_resp.status_code != 200:
                    break
                ev_data_json = ev_resp.json()
                for ev in ev_data_json.get("results", []):
                    ev_data = ev.get("event_data", {})
                    h_name = ev_data.get("host")
                    if h_name in failed_hosts and h_name not in failed_details:
                        task = ev_data.get("task", "Unknown Task")
                        res_data = ev_data.get("res", {})
                        err_msg = str(res_data.get("msg") or res_data.get("stderr") or res_data.get("error") or "Execution failure")
                        if "reboot" in task.lower() or "port 22" in err_msg.lower() or "connection" in err_msg.lower():
                            cat = "REBOOT_HANG"
                        elif "lock" in err_msg.lower() or "yum.pid" in err_msg.lower():
                            cat = "PKG_LOCK"
                        elif "space" in err_msg.lower() or "storage" in err_msg.lower():
                            cat = "STORAGE_FULL"
                        elif "conflict" in err_msg.lower() or "transaction" in err_msg.lower():
                            cat = "RPM_CONFLICT"
                        else:
                            cat = "GENERAL_PATCH_FAIL"
                        failed_details[h_name] = {"category": cat, "failed_task": task, "error_snippet": err_msg[:200]}
                ev_url = _resolve_next_url(api_base, ev_data_json.get("next"))

        total = len(successful_hosts) + len(failed_hosts) + len(offline_hosts)
        return json.dumps({
            "job_id": job_id,
            "total_processed": total,
            "success_count": len(successful_hosts),
            "failed_count": len(failed_hosts),
            "pre_existing_offline_count": len(offline_hosts),
            "pre_existing_offline_hosts": list(offline_hosts),
            "failed_hosts_details": failed_details
        })
    except Exception as e:
        logger.error(f"Error in evaluate_job_run({job_id}): {e}")
        return json.dumps({"error": str(e), "job_id": job_id})'''

assert eval_pattern.search(src), "Could not match ansible_evaluate_job_run in ansible_mcp_server.py"
src = eval_pattern.sub(new_tools_block, src, count=1)

with open(path, "w") as f:
    f.write(src)
print("  Successfully patched /app/ansible_mcp_server.py")
PY_PATCH
then
    rollback
fi

echo "[3/5] Restarting ${TARGET_CONTAINER} and verifying Python syntax..."
podman restart "${TARGET_CONTAINER}" >/dev/null || rollback
sleep 3
podman exec "${TARGET_CONTAINER}" python3 -m py_compile /app/ansible_mcp_server.py || rollback

echo "[4/5] Adding ansible_check_job_status to fleet_patcher and ha_cluster_patcher in PostgreSQL..."
podman exec -i "${DB_CONTAINER}" psql -h 127.0.0.1 -U hermes -d hitl -c "
UPDATE domain_subagents
SET tool_bindings = (
    SELECT jsonb_agg(DISTINCT elem)
    FROM jsonb_array_elements(tool_bindings || '[\"ansible_check_job_status\"]'::jsonb) AS elem
)
WHERE name IN ('fleet_patcher', 'ha_cluster_patcher')
  AND NOT (tool_bindings @> '[\"ansible_check_job_status\"]'::jsonb);
" >/dev/null || rollback

echo "[5/5] Verifying live endpoints..."
MCP_OK=$(podman exec -i deepagent-service python3 -c "
import urllib.request, urllib.error
try:
    req = urllib.request.Request('http://127.0.0.1:8000/mcp', headers={'Accept': 'application/json, text/event-stream'})
    with urllib.request.urlopen(req, timeout=5) as r: pass
except urllib.error.HTTPError as e:
    if e.code not in (200, 400, 406): raise
print('OK')
" 2>/dev/null || echo "FAIL")
[ "$MCP_OK" = "OK" ] || rollback

HTTPS_CODE=$(curl -k -s -o /dev/null -w "%{http_code}" https://127.0.0.1:8443/health || echo "000")
[ "$HTTPS_CODE" = "200" ] || rollback

echo "================================================================================"
echo "  HOT-FIX APPLIED & VERIFIED SUCCESSFULLY!"
echo "  Snapshot retained at: localhost/${TARGET_CONTAINER}:${SNAPSHOT_TAG}"
echo "================================================================================"
