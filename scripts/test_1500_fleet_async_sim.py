#!/usr/bin/env python3
"""
Realistic 1,500-Server Fleet Patching Simulation Test:
- Randomizes failures (PKG_LOCK, REBOOT_HANG, STORAGE_FULL, RPM_CONFLICT) and pre-existing offline (dark) hosts.
- Simulates multi-page AAP pagination (page_size=200 -> 8 pages for 1,500 servers) and paginated job_events.
- Simulates multi-turn async polling (job stays 'running' across initial poll before completing).
- Verifies zero stdout bloat, exact host counts (1,500/1,500), and 100% failure categorization accuracy.
"""

import json
import random
import subprocess
import sys


def run_1500_simulation():
    seed = random.randint(1000, 99999)
    print(f"================================================================================")
    print(f" 🧪 1,500-SERVER RANDOMIZED FLEET PATCHING & PAGINATION SIMULATION (seed={seed})")
    print(f"================================================================================")

    inner_script = f"""
import json, random, time
from unittest.mock import patch, MagicMock
from ansible_mcp_server import (
    ansible_launch_fleet_patch,
    ansible_check_job_status,
    ansible_evaluate_job_run,
)

rng = random.Random({seed})
TOTAL_HOSTS = 1500
PAGE_SIZE = 200

# Randomly pick 15-35 active failures and 5-15 pre-existing offline (dark) hosts
all_indices = list(range(1, TOTAL_HOSTS + 1))
rng.shuffle(all_indices)
num_failed = rng.randint(15, 35)
num_dark = rng.randint(5, 15)
failed_indices = set(all_indices[:num_failed])
dark_indices = set(all_indices[num_failed:num_failed + num_dark])

failure_types = [
    ("Stage 1: Apply OS Package Updates", "Failed to acquire DNF lock /var/run/yum.pid held by PID 4412", "PKG_LOCK"),
    ("Stage 4: Post-Reboot SSH Verification", "Timed out waiting for connection on port 22 after reboot", "REBOOT_HANG"),
    ("Stage 1: Apply OS Package Updates", "At least 1800MB more space needed on the /var filesystem", "STORAGE_FULL"),
    ("Stage 1: Apply OS Package Updates", "Transaction test error: Conflicting package dependencies", "RPM_CONFLICT"),
]

expected_failures = {{}}
host_records = []
for i in range(1, TOTAL_HOSTS + 1):
    h_name = f"rhel-srv{{i:04d}}.enterprise.local"
    is_dark = i in dark_indices
    is_failed = i in failed_indices
    if is_failed:
        task, msg, cat = rng.choice(failure_types)
        expected_failures[h_name] = {{"category": cat, "task": task, "msg": msg}}
    host_records.append({{
        "id": i,
        "failed": is_failed,
        "dark": is_dark,
        "summary_fields": {{"host": {{"id": 1000 + i, "name": h_name}}}}
    }})

poll_calls = {{"count": 0}}

def mock_post(url, **kwargs):
    resp = MagicMock()
    resp.status_code = 201
    resp.json.return_value = {{"id": 88150}}
    return resp

def mock_get(url, **kwargs):
    resp = MagicMock()
    resp.status_code = 200
    if url.endswith("/api/"):
        resp.json.return_value = {{"version": "v2"}}
    elif "job_templates" in url:
        resp.json.return_value = {{"count": 1, "results": [{{"id": 131, "name": "Unified Fleet Patch"}}]}}
    elif "/jobs/88150/job_host_summaries/" in url:
        page = int(url.split("page=")[1].split("&")[0]) if "page=" in url else 1
        start = (page - 1) * PAGE_SIZE
        end = min(start + PAGE_SIZE, TOTAL_HOSTS)
        next_url = f"/api/controller/v2/jobs/88150/job_host_summaries/?page={{page+1}}" if end < TOTAL_HOSTS else None
        resp.json.return_value = {{"count": TOTAL_HOSTS, "next": next_url, "results": host_records[start:end]}}
    elif "/jobs/88150/job_events/" in url:
        # Paginate failed events at 10 per page to stress event pagination
        ev_page = int(url.split("page=")[1].split("&")[0]) if "page=" in url else 1
        ev_list = [
            {{"event_data": {{"host": h, "task": info["task"], "res": {{"msg": info["msg"]}}}}}}
            for h, info in expected_failures.items()
        ]
        ev_start = (ev_page - 1) * 10
        ev_end = min(ev_start + 10, len(ev_list))
        next_ev = f"/api/controller/v2/jobs/88150/job_events/?failed=true&page={{ev_page+1}}" if ev_end < len(ev_list) else None
        resp.json.return_value = {{"count": len(ev_list), "next": next_ev, "results": ev_list[ev_start:ev_end]}}
    elif "/jobs/88150/" in url:
        poll_calls["count"] += 1
        # Simulate job running on first 2 polls, then succeeding on 3rd poll
        status = "running" if poll_calls["count"] < 3 else "successful"
        resp.json.return_value = {{"id": 88150, "status": status}}
    return resp

with patch("ansible_mcp_server.requests.post", side_effect=mock_post), \
     patch("ansible_mcp_server.requests.get", side_effect=mock_get):

    # 1. Async launch
    t0 = time.time()
    launch_res = json.loads(ansible_launch_fleet_patch(target_group="Enterprise_1500_Prod", excluded_hosts="db-ha-01", reboot_if_needed=True))
    t_launch = time.time() - t0
    assert launch_res.get("status") == "launched", f"Expected launched, got {{launch_res}}"
    assert launch_res.get("async") is True
    assert len(json.dumps(launch_res)) < 512, "Launch payload too large!"
    job_id = launch_res["job_id"]

    # 2. First poll (wait_seconds=1 -> returns running, finished=False)
    poll1 = json.loads(ansible_check_job_status(job_id, wait_seconds=1))
    assert poll1.get("finished") is False, f"Expected finished=False on poll 1, got {{poll1}}"

    # 3. Second poll (wait_seconds=10 -> transitions to successful, finished=True)
    poll2 = json.loads(ansible_check_job_status(job_id, wait_seconds=10))
    assert poll2.get("finished") is True and poll2.get("status") == "successful", f"Expected finished=True, got {{poll2}}"

    # 4. Paginated evaluation across 8 host pages + multiple event pages
    eval_res = json.loads(ansible_evaluate_job_run(job_id))
    expected_success = TOTAL_HOSTS - num_failed - num_dark
    assert eval_res["total_processed"] == TOTAL_HOSTS, f"Expected {{TOTAL_HOSTS}}, got {{eval_res['total_processed']}}"
    assert eval_res["success_count"] == expected_success, f"Expected {{expected_success}} ok, got {{eval_res['success_count']}}"
    assert eval_res["failed_count"] == num_failed, f"Expected {{num_failed}} failed, got {{eval_res['failed_count']}}"
    assert eval_res["pre_existing_offline_count"] == num_dark, f"Expected {{num_dark}} dark, got {{eval_res['pre_existing_offline_count']}}"
    assert len(eval_res["failed_hosts_details"]) == num_failed, "Mismatch in failed_hosts_details count!"

    for h, info in expected_failures.items():
        assert eval_res["failed_hosts_details"][h]["category"] == info["category"], f"Category mismatch for {{h}}"

    print(json.dumps({{
        "status": "PASS",
        "seed": {seed},
        "launch_seconds": round(t_launch, 4),
        "launch_bytes": len(json.dumps(launch_res)),
        "total_processed": eval_res["total_processed"],
        "success_count": eval_res["success_count"],
        "failed_count": eval_res["failed_count"],
        "pre_existing_offline_count": eval_res["pre_existing_offline_count"],
        "eval_payload_bytes": len(json.dumps(eval_res)),
    }}, indent=2))
"""

    proc = subprocess.run(
        ["podman", "exec", "-i", "deepagent-ansible-mcp", "python3", "-c", inner_script],
        capture_output=True, text=True
    )
    if proc.returncode != 0:
        print("❌ 1,500-Server Simulation FAILED:")
        print(proc.stdout)
        print(proc.stderr)
        sys.exit(1)

    print(proc.stdout)
    print("✅ 1,500-SERVER RANDOMIZED SIMULATION & MULTI-PAGE EVALUATION PASSED!")


if __name__ == "__main__":
    run_1500_simulation()
