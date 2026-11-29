# DeepAgent Future Enhancements Backlog

Consolidated backlog of deferred container/code improvements and post-patching domain enhancements (kept separate from immediate 600-host patching validation).

---

## 1. Universal Tool-Call Traceability — Native `ToolTraceMiddleware` (Option 1)
- **Scope:** Container code update (`deepagent-service` → `deepagent_system/app/agent_engine.py`, requires snapshot-wrapped container hot-fix on airgap server).
- **Design:** Implement a single native `langchain.agents.middleware.AgentMiddleware` (`ToolTraceMiddleware`) with `wrap_tool_call` and `awrap_tool_call`, attached once to `create_deep_agent(..., middleware=[...])` and to every subagent in `subagent_configs`.
- **Benefit:**
  - Automatically logs every current and future tool call (root agent `task` delegations, subagents, Ansible MCP, SOP MCP, and any future MCP servers) with zero per-tool maintenance.
  - Produces a clean, single chronological timeline in `podman logs deepagent-service | grep TOOL_TRACE` (free from FastMCP's 10-second `GET /mcp 400` health-check noise).

## 2. Full DeepAgent Clean & Native Implementation Audit
- **Scope:** Codebase audit & cleanup across `deepagent_system/` (verified against `langchain-docs` MCP before any edit; tested locally with snapshot/rollback before airgap packaging).
- **Objectives:**
  - Audit `agent_engine.py`, streaming (`main.py`), subagent construction, checkpointing, middleware, and HITL integration against the latest official `deepagents` / `langgraph` native primitives via `langchain-docs` MCP.
  - Replace any legacy boilerplate or custom wrappers with clean, native framework APIs.
  - Keep container boundaries clean and modular.

## 3. Enterprise Patching Failure-Pattern Tuning & Zero-Loss Error Grouping
- **Scope:** Post-trial refinement after observing real enterprise failures during patching runs.
- **Objectives:**
  - Catalog recurring real-world failure signatures (DNF locks, `/var` or `/boot` space, repo timeouts, reboot hangs, RPM conflicts) before expanding automated remediation in `rhel_diagnostician`.
  - *(Optional, if mass-failure output ever grows noisy)*: Group identical failures in `ansible_evaluate_job_run` by `(category, failed_task, error_snippet)` and list **all** affected hostnames under each unique error — reducing LLM tokens 5×–10× with **zero dropped hostnames** (no truncation cap).

## 4. Minor Prompt & Notification Cleanups
- Align hardcoded placeholder email recipients in subagent prompts with `{recipient_email}` (backed by PostgreSQL `system_settings.notification_email`) alongside playbook overrides.

## 5. Planned Domain Expansions (After 600-Host Patching Succeeds)
1. **PCS High-Availability Failover Troubleshooting** (zero-code YAML + SOP).
2. **Linux Performance & Problem Troubleshooting** (zero-code YAML + SOP).
3. **Phase 4 (Deferred):** External Red Hat AI skills & MCP catalog integration.
