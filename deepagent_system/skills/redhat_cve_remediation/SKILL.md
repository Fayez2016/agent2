---
name: redhat-cve-remediation
description: Red Hat AI Ecosystem pattern for RHEL CVE assessment, errata verification, and targeted security patching via Satellite/AAP.
---

# Red Hat CVE Remediation Skill

1. **Identify Affected Packages & Advisories:** Verify target CVEs/RHSA errata against Satellite/RHEL repos on target hosts using `ansible_get_server_info` or read-only `dnf updateinfo list --cve <CVE>` (via `ansible_run_command` with HITL approval).
2. **Apply Targeted Updates:** Use `ansible_patch_fleet` for fleet-wide security updates, then check `ansible_evaluate_job_run` (`failed_groups`) for any blocked hosts.
3. **Reboot & Verify:** Reboot only hosts with `need_to_restart=true` (`ansible_reboot_fleet` with HITL approval), verify SSH reachability (`ansible_check_host_online`), and report CVE closure status to `{recipient_email}`.
