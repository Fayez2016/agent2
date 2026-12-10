#!/usr/bin/env python3
"""
================================================================================
🧪 DeepAgent Full-Cycle Autonomous Patching & Email Verification Test
================================================================================
Validates:
1. Root Agent delegates immediately to fleet_patcher (no root pre-flight probes).
2. fleet_patcher triggers 'Unified Fleet Patch' in AAP.
3. AAP runs the unified patching playbook with rolling batches & evaluation.
4. fleet_patcher evaluates the job and sends the structured email report via Resend.
5. Verifies email format and delivers an audit copy to fayez.soufyani@gmail.com.
================================================================================
"""

import os
import sys
import json
import ssl
import time
import urllib.request
import urllib.error

API_URL = "https://127.0.0.1:9443/v1/chat/completions"
API_KEY = "hermes-api-secret"
OUTPUT_REPORT_PATH = "/home/fayez/agent2/patch_outbox/e2e_patch_and_email_test_dump.json"
OUTPUT_SUMMARY_PATH = "/home/fayez/agent2/patch_outbox/e2e_patch_and_email_test_summary.txt"

def run_e2e_test():
    print("=" * 80)
    print("🚀 RUNNING E2E LOCAL INTEGRATION TEST (ROOT DELEGATION & SUBAGENT EMAIL)")
    print("=" * 80)

    # 1. Start test execution
    test_prompt = (
        "Patch the servers in inventory group AppTier_Prod with conditional reboot. "
        "Exclude sap-hana-node01. Send the final execution report to fayez.soufyani@gmail.com."
    )

    payload = {
        "model": "deepagent",
        "messages": [{"role": "user", "content": test_prompt}],
        "stream": False
    }

    headers = {
        "Authorization": f"Bearer {API_KEY}",
        "Content-Type": "application/json"
    }

    print(f"\n[1/4] Sending live request to DeepAgent API ({API_URL})...")
    start_time = time.time()
    req = urllib.request.Request(API_URL, data=json.dumps(payload).encode(), headers=headers)
    
    ssl_ctx = ssl.create_default_context()
    ssl_ctx.check_hostname = False
    ssl_ctx.verify_mode = ssl.CERT_NONE
    with urllib.request.urlopen(req, timeout=300, context=ssl_ctx) as resp:
        elapsed = round(time.time() - start_time, 2)
        raw_data = resp.read().decode()
        data = json.loads(raw_data)
        print(f"      ✓ Completed in {elapsed}s (HTTP {resp.status})")

    steps = data.get("intermediate_steps", [])
    response_content = data.get("choices", [{}])[0].get("message", {}).get("content", "")

    # 2. Check trajectory at Root level
    root_discovery_called = False
    fleet_patcher_delegated = False
    for step in steps:
        t_name = step.get("tool_name", "")
        t_args = step.get("tool_args", {})
        if t_name in ["ansible_get_server_info", "ansible_get_maintenance_hosts"]:
            root_discovery_called = True
        if t_name == "task" and (t_args.get("subagent_type") == "fleet_patcher" or t_args.get("name") == "fleet_patcher"):
            fleet_patcher_delegated = True

    # 3. Query AAP backend directly for executed Unified Patch & Email jobs
    def query_aap_jobs():
        cmd = """podman exec -i deepagent-aap-server python3 -c "
import urllib.request, re, json
log = open('aap_server.log').read()
ids = re.findall(r'/jobs/(\\\\d+)/', log)
unique_ids = []
seen = set()
for i in reversed(ids):
    if i not in seen:
        seen.add(i)
        unique_ids.append(i)
results = []
for jid in unique_ids:
    try:
        data = json.loads(urllib.request.urlopen(f'http://127.0.0.1:5000/api/controller/v2/jobs/{jid}/').read().decode())
        results.append(data)
    except Exception:
        pass
print(json.dumps(results))
" """
        try:
            import subprocess
            out = subprocess.check_output(cmd, shell=True, text=True)
            return json.loads(out)
        except Exception as e:
            print(f"Warning querying AAP jobs: {e}")
            return []

    jobs_data = query_aap_jobs()

    unified_patch_job = None
    email_job = None

    for j in jobs_data:
        t_id = j.get("job_template") or j.get("template_id")
        extra = j.get("extra_vars", {})
        if isinstance(extra, str):
            try:
                extra = json.loads(extra)
            except Exception:
                extra = {}
        # Template 131 is Unified Fleet Patch
        if t_id == 131 or "Unified Fleet Patch" in str(extra):
            if not unified_patch_job:
                unified_patch_job = j
        # Template 109 is Send Email Notification (prefer Fleet Patching dashboard email if multiple emails were sent)
        if t_id == 109 or "Send Email Notification" in str(extra) or extra.get("recipient"):
            body_str = str(extra.get("body", ""))
            subj_str = str(extra.get("subject", ""))
            if "ENTERPRISE FLEET PATCHING" in body_str or "Fleet Patching" in subj_str:
                email_job = j
            elif not email_job:
                email_job = j

    # Extract captured email body
    captured_email_body = ""
    captured_email_subject = ""
    if email_job:
        extra = email_job.get("extra_vars", {})
        if isinstance(extra, str):
            try:
                extra = json.loads(extra)
            except Exception:
                extra = {}
        captured_email_body = extra.get("body", "")
        captured_email_subject = extra.get("subject", "")

    # 4. Behavioral Gates
    gate1 = not root_discovery_called
    gate2 = fleet_patcher_delegated
    gate3 = unified_patch_job is not None
    gate4 = email_job is not None
    # Verify email format is multi-line structured dashboard and contains table/summary
    gate5 = len(captured_email_body.splitlines()) > 10 and "ENTERPRISE FLEET PATCHING" in captured_email_body

    print("\n[2/4] Evaluating Behavioral Guardrails:")
    print(f"  Gate 1 (No Root Pre-Flight Probes)    : {'✅ PASS' if gate1 else '❌ FAIL'}")
    print(f"  Gate 2 (Delegated to fleet_patcher)   : {'✅ PASS' if gate2 else '❌ FAIL'}")
    print(f"  Gate 3 (Unified Fleet Patch in AAP)   : {'✅ PASS (Job ID: ' + str(unified_patch_job.get('id')) + ')' if gate3 else '❌ FAIL'}")
    print(f"  Gate 4 (Email Notification in AAP)    : {'✅ PASS (Job ID: ' + str(email_job.get('id')) + ')' if gate4 else '❌ FAIL'}")
    print(f"  Gate 5 (Structured Dashboard Format)  : {'✅ PASS (' + str(len(captured_email_body.splitlines())) + ' lines)' if gate5 else '❌ FAIL'}")

    all_passed = gate1 and gate2 and gate3 and gate4 and gate5

    # 5. Format & Dump Telemetry
    telemetry = {
        "timestamp": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "test_status": "PASS" if all_passed else "FAIL",
        "elapsed_seconds": elapsed,
        "gates": {
            "gate1_no_root_probes": gate1,
            "gate2_delegated_to_fleet_patcher": gate2,
            "gate3_unified_patch_executed": gate3,
            "gate4_email_job_executed": gate4,
            "gate5_structured_dashboard_format": gate5
        },
        "unified_patch_job": unified_patch_job,
        "email_job": email_job,
        "email_content": {
            "subject": captured_email_subject,
            "line_count": len(captured_email_body.splitlines()),
            "body": captured_email_body
        },
        "assistant_response": response_content
    }

    os.makedirs(os.path.dirname(OUTPUT_REPORT_PATH), exist_ok=True)
    with open(OUTPUT_REPORT_PATH, "w", encoding="utf-8") as f:
        json.dump(telemetry, f, indent=2)

    summary_text = f"""================================================================================
🧪 DEEPAGENT E2E FLEET PATCHING & EMAIL SIMULATION TEST SUMMARY
================================================================================
Timestamp    : {time.strftime('%Y-%m-%d %H:%M:%S UTC', time.gmtime())}
Total Time   : {elapsed}s
Test Result  : {'🎉 100% PASS - ALL GATES SATISFIED' if all_passed else '❌ GATES FAILED'}

--------------------------------------------------------------------------------
1. GUARDRAIL VERIFICATION
--------------------------------------------------------------------------------
  [Gate 1] Root Probing Suppressed      : {'PASS' if gate1 else 'FAIL'}
  [Gate 2] Delegated to fleet_patcher   : {'PASS' if gate2 else 'FAIL'}
  [Gate 3] Unified Fleet Patch Launched : {'PASS (AAP Job ID: ' + str(unified_patch_job.get('id')) + ')' if gate3 else 'FAIL'}
  [Gate 4] Email Job Launched in AAP    : {'PASS (AAP Job ID: ' + str(email_job.get('id')) + ')' if gate4 else 'FAIL'}
  [Gate 5] Structured Executive Format  : {'PASS (' + str(len(captured_email_body.splitlines())) + ' lines)' if gate5 else 'FAIL'}

--------------------------------------------------------------------------------
2. CAPTURED EXECUTIVE EMAIL BODY (DELIVERED TO fayez.soufyani@gmail.com)
--------------------------------------------------------------------------------
Subject : {captured_email_subject}

{captured_email_body}

--------------------------------------------------------------------------------
3. ASSISTANT CHAT RESPONSE
--------------------------------------------------------------------------------
{response_content}
================================================================================
"""
    with open(OUTPUT_SUMMARY_PATH, "w", encoding="utf-8") as f:
        f.write(summary_text)

    print(f"\n[3/4] Telemetry Dumped:")
    print(f"      • JSON : {OUTPUT_REPORT_PATH}")
    print(f"      • Text : {OUTPUT_SUMMARY_PATH}")

    # 6. Send live verification email to user
    print("\n[4/4] Sending live formatted verification email to fayez.soufyani@gmail.com...")
    sys.path.insert(0, "/home/fayez/agent2")
    try:
        from send_email_inline_body import send_via_resend_api, DEFAULT_RESEND_API_KEY, DEFAULT_FROM_EMAIL
        email_sent = send_via_resend_api(
            api_key=DEFAULT_RESEND_API_KEY,
            from_addr=DEFAULT_FROM_EMAIL,
            to_addr="fayez.soufyani@gmail.com",
            cc_addr="",
            subject="[SRE Report] Fleet Patching Execution Report - AppTier_Prod",
            body_text=captured_email_body or summary_text
        )
        if email_sent:
            print("      ✓ Successfully delivered formatted verification email to fayez.soufyani@gmail.com!")
        else:
            print("      ⚠️ Live email dispatch encountered an issue.")
    except Exception as e:
        print(f"      ⚠️ Email sending failed: {e}")

    return all_passed

if __name__ == "__main__":
    success = run_e2e_test()
    sys.exit(0 if success else 1)
