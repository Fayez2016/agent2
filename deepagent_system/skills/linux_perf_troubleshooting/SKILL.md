---
name: linux-perf-troubleshooting
description: RHEL Linux CPU, memory, disk I/O, and network performance triage via read-only Ansible telemetry.
---

# Linux Performance & Problem Troubleshooting SOP

## 1. Non-Disruptive Telemetry First
1. Check host reachability (`ansible_check_host_online`) and baseline facts (`ansible_get_server_info`).
2. Gather CPU, memory, I/O, and service diagnostics via `ansible_run_command` (with HITL approval) using read-only tools:
   - CPU / Load: `uptime`, `mpstat -P ALL 1 3`, `ps -eo pid,ppid,cmd,%cpu,%mem --sort=-%cpu | head -n 15`
   - Memory / OOM: `free -h`, `vmstat 1 5`, `dmesg -T | grep -i -E 'oom|killed process' | tail -n 20`
   - Storage / I/O: `df -h`, `iostat -xz 1 3`
   - Logs: `journalctl -p err -n 50 --no-pager`

## 2. Remediation & Escalation
- If `/var` or `/tmp` is full, use `ansible_expand_fs` or clean verified stale logs.
- Never kill production database/cluster processes without explicit HITL approval.
- Summarize bottleneck metrics and recommendations to `{recipient_email}`.
