---
name: pcs-ha-troubleshooting
description: Red Hat Pacemaker/Corosync HA cluster failover diagnostics, quorum verification, split-brain recovery, and STONITH checks.
---

# PCS High-Availability Failover Troubleshooting SOP

## 1. Pre-Checks & Status
1. Call `ansible_pcs_status` / `ansible_pcs_health_check` to inspect cluster quorum, node states (`online`, `standby`, `offline`), and failed resource actions.
2. Never force-clear or move resources without checking constraint locations and STONITH fence history.

## 2. Triage & Recovery
1. **Failed Resource:** Inspect `pcs resource failcount` and `journalctl -u pacemaker -u corosync -n 100`. Clear only after verifying root cause (`ansible_pcs_resource_clear` with HITL approval).
2. **Node Standby / Unexpected Failover:** Verify node reachability (`ansible_check_host_online`), disk/storage health (`/var`), and Corosync ring status before unstandby (`ansible_pcs_node_unstandby` with HITL approval).
3. **Report:** Summarize cluster quorum state, root cause, actions taken, and send report to `{recipient_email}`.
