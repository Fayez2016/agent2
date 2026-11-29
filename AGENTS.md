# Environment Constraints
- **NO DIRECT SSH ACCESS:** You do not have direct SSH access to the server fleet.
- **Ansible-Only Operations:** All fleet-wide operations, including log retrieval (`journalctl`, `tail /var/log/`), service management (`systemctl`), and configuration changes, MUST be performed via Ansible commands using the configured MCP tools.
- **Airgapped Rootless Podman:** The project runs in an airgapped environment using rootless Podman, which requires `ignore_chown_errors = "true"` in `storage.conf` to handle image loading without proper subuid/subgid mapping.

# Workflow Directives
- **Incident Response:** If a service or server is reported down or failing, treat this as an immediate priority for recovery (per the Recovery-First soul directive).
- **Planned Activities:** When executing a planned activity (e.g., following `SOP_RHEL_FLEET_PATCHING.md` or a specific deployment playbook), strictly adhere to the defined procedure. Perform all steps to completion, including verification and reporting. Do not deviate to "fix" expected temporary downtime during these activities.
- **Subagent Delegation:** For long-running batch operations, heavy log analysis across multiple hosts, or complex report generation, utilize the `delegation` tool to spawn subagents. This ensures the primary agent loop remains available for high-level coordination.

# HITL Approval Mandate
- **Mandatory Approval:** Before executing any tool marked as high-risk, you MUST obtain approval via `hitl_request_approval`.
- **Strict Matching:** The `action_name` parameter MUST match the exact tool name. Use one of the following strings:
  - `PCS Node Standby`
  - `PCS Node Unstandby`
  - `PCS Cluster Stop`
  - `PCS Cluster Start`
  - `PCS Cluster Disable`
  - `PCS Cluster Enable`
  - `Patch Fleet`
  - `Reboot Fleet`
  - `PCS Maintenance Mode`
  - `PCS Resource Move`
  - `PCS Resource Clear`
  - `Reboot Host`
  - `Unified Host Power Reset`
  - `Limited Run Any Command` (Use this for `ansible_run_command`)
- **Workflow:** 1. Request HITL with the exact action name. 2. Wait for GRANTED. 3. Execute the tool.

# System Knowledge
- External tools and fleet access are provided via the Multi-Server MCP architecture:
  - **Ansible Execution MCP Server:** `http://deepagent-ansible-mcp:8000/mcp`
  - **Dedicated SOP FastMCP Server:** `http://deepagent-sop-mcp:8001/mcp`
- All agent conversational state, execution traces, and HITL authorization audits are stored in the PostgreSQL database (`hitl-db:5432`).

# Email Privacy & Anonymization Mandate
- **STRICT CORPORATE PRIVACY:** In any outbound email (scripts, notifications, reports, logs), NEVER include company names (Aramco), internal IPs (10.x, 172.x, 192.168.x), employee usernames, or production hostnames.
- **GENERALIZE ALL IDENTIFIERS:** All hostnames, clusters, domain names, and parameters in email subjects and bodies must be abstracted into generic references (e.g. `node-primary`, `rhel-srv01`, `cluster-01`, `enterprise.local`).

# Antigravity (AGY) Assistant Operational Directives
- **Direct Email Dispatch via Resend:** When the user requests to send emails, scripts, or reports, Antigravity MUST send them directly in sanitized plain text to `fayez.soufyani@gmail.com` using Resend (`python3 send_email_inline_body.py`).
- **Strict Privacy in All Emails:** Never include any references to Aramco, internal private IPs (10.x, 172.x, 192.168.x), or internal hostnames. Always sanitize to generic terms (`enterprise`, `rhel-node01`, `enterprise.local`).
- **Code Change Freeze:** Application code changes are frozen. Do NOT modify Python application code unless explicitly requested by the user. Focus work exclusively on YAML declarative configurations (`config/agents_fleet.yaml`), agent prompts, and SOPs.
- **Mandatory Safe Update Pipeline:** When an application or infrastructure update IS required, Antigravity MUST execute the update via `scripts/apply_update_with_snapshot_and_rollback.sh` to ensure pre-update snapshots, post-update smoke verification, automatic rollback on failure, and clean Git commits on success.
- **MCP & Container Scope Rule:** Whenever an MCP server (`ansible_mcp_server.py`, `sop_mcp_server.py`) or containerized service code is modified outside pure YAML configuration:
  1. Antigravity MUST explicitly notify the user that an in-container update is required on the airgap server.
  2. Antigravity MUST provide a self-contained hot-fix script with pre-update snapshot wrapper (e.g. `scripts/apply_fleet_patch_container_fix.sh`), and NEVER assume `./manage_fleet_config.sh sync` alone will update container binaries.
- **Always Test Locally First:** Always test and verify solutions locally before presenting or delivering them to the user.
- **Model Routing Strategy (Neon vs. Hydrogen):**
  - **Architecture, System Design, Planning & Code Review → Gemini 4 Neon (`gemini-4-neon-high`):** Use Neon as the primary lead/coordinator for architectural decisions, refactoring plans, root-cause design, and final code/diff reviews.
  - **File Editing, Routine Tasks, Email Dispatch & Testing → Gemini 4 Hydrogen (`gemini-4-hydrogen-high`):** Use Hydrogen for file edits, small scripts, routine operational tasks (including Resend email dispatch), and running verification or test suites (`swarm(action="add", model="gemini-4-hydrogen-high", ...)` when running on Neon), then have Neon review complex code/architecture diffs before delivery.
- **Mandatory Native LangGraph / DeepAgents Code via `langchain-docs` MCP:**
  - Before designing, editing, or reviewing any LangGraph, DeepAgents, or LangChain code (agents, subagents, middleware, HITL, streaming, checkpointing, tools), Antigravity MUST query the connected `langchain-docs` MCP server (`search_docs_by_lang_chain` / `query_docs_filesystem_docs_by_lang_chain`) first.
  - Always prefer **native LangGraph / DeepAgents APIs and built-in primitives** verified from `langchain-docs` over custom wrappers or legacy boilerplate.

