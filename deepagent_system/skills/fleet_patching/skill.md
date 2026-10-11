---
name: fleet-patching
description: Standard Operating Procedure for batch OS package patching, managed reboot sequencing, port 22 uptime validation, and final summary reporting across standalone RHEL Linux fleets.
---

# Enterprise Standalone Fleet Patching Procedure

This skill provides step-by-step guidance for executing batch maintenance, kernel updates, managed reboots, and verification across standalone enterprise Linux servers.

## Execution Rules & Planning
1. **Always Use Planning Tool**: Immediately call `write_todos` to initialize and track the fleet patching stages across all targeted hosts.
2. **Unified Parameters**: Use `target_group`, `excluded_hosts`, and `reboot_if_needed`.
3. **Direct Unified Launch**: Do NOT execute ad-hoc discovery probes (`get_server_info`). The unified playbook handles pre-flight, batching, rebooting, and verification natively.
4. **Deterministic Evaluation**: Once the job finishes, evaluate the AAP job recap. If `total_processed == 0` or hosts were skipped by limits, report as `INCOMPLETE / SKIPPED`. Never report false success.
5. **Exception-Only Reporting**: Emit high-level tallies for healthy machines. Do NOT output hundreds of individual success rows.
6. **Strict Circuit Breaker**: Fixer agent is limited to max 2 retries and max 1 out-of-band power cycle before escalating to a ServiceNow incident ticket.
7. **Strict Completion Boundary**: Once `ansible_check_host_online` confirms SSH connectivity on port 22, the procedure is **100% COMPLETE**.
8. **PROHIBITION ON AD-HOC KERNEL / BOOTLOADER COMMANDS**:
   - NEVER execute ad-hoc grubby, bootloader edits, `dnf remove kernel`, or `dnf reinstall kernel` commands via `ansible_run_command`.
   - If a minor kernel version mismatch or BLS warning is observed, log it as an `INFO/WARNING` in the final summary report for system administrator review.
   - Do NOT attempt destructive package modifications on a live running system.

## Step-by-Step SOP Stages

### Stage 1: Target Fleet Segregation
- Target Definition: Use specified `target_group` and apply `excluded_hosts`.
- Isolate any Pacemaker HA cluster nodes for sequential maintenance via `pcs_cluster_specialist`.

### Stage 2: Unified Batch Execution & Conditional Reboot
- Tool: `ansible_launch_fleet_patch`
- Arguments: `{"target_group": "<target_group>", "excluded_hosts": "<excluded_hosts>", "reboot_if_needed": true}`
- Description: Launch unified playbook (`unified_fleet_patch.yml`) natively handling rolling batches (serial: 200), package updates, reboot checking (`needs-restarting -r`), and post-reboot SSH verification.

### Stage 3: Deterministic Job Evaluation & Verification
- Tool: `ansible_evaluate_job_run`
- Arguments: `{"job_id": <job_id>}`
- Description: Deterministically query AAP job recaps and failed events. If `total_processed == 0` or hosts were skipped by AAP limit, report as `INCOMPLETE / SKIPPED`. Never report false success.

### Stage 4: Bounded Triage Delegation
- If failures are observed, extract error signatures and delegate failed hosts map to `rhel_diagnostician`.

### Stage 5: Final SRE Summary Report & Email Notification
- Tool: `ansible_send_email`
- Arguments: `{"recipient": "youremail@enterprise.local", "subject": "[SRE Report] Fleet Patching Completed", "body": "<structured-dashboard-summary>"}`
- Description: Synthesize structured multi-line executive dashboard table, and dispatch sanitized plain-text notification email.
