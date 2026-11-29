---
name: deepagent-production-ops
description: >-
  Production code update (snapshot/test/rollback), declarative YAML/prompt/SOP sync,
  LangGraph/DeepAgents MCP best-practice verification, and sanitized Resend email
  dispatch workflow for the DeepAgent SRE platform.
---

# DeepAgent Production Operations & Update Skill

Use this skill whenever updating production code, tuning agent prompts/SOPs, or dispatching updated code and reports in `/home/fayez/agent2`.

---

## 0. Model Routing & Native LangGraph MCP Mandate

- **Architecture & Code Review (`gemini-4-neon-high`):** Keep architecture design, planning, and final code/diff review on **Gemini 4 Neon**.
- **File Editing, Routine Tasks, Email Dispatch & Testing (`gemini-4-hydrogen-high`):** Use **Gemini 4 Hydrogen** (directly when active, or via `swarm(action="add", model="gemini-4-hydrogen-high", ...)` when on Neon) for file edits, small scripts, Resend email dispatch, and test execution, with Neon reviewing complex code/architecture changes before delivery.
- **Native LangGraph / DeepAgents Code Only:** Always consult `langchain-docs` MCP (`search_docs_by_lang_chain` / `query_docs_filesystem_docs_by_lang_chain`) before writing or reviewing any LangGraph/DeepAgents code, and strictly use native framework APIs over custom workarounds.

---

## 1. Two Approved Update Workflows

Always determine which of the two update paths applies before making changes:

### Path 1: Production Code Update (Snapshot -> Update -> Test -> Rollback/Proceed)
Use when modifying Python application code (`deepagent_system/`), MCP servers (`ansible_mcp_server.py`, `sop_mcp_server.py`), or container services:

1. **Verify Native DeepAgents / LangGraph Best Practices First:**
   - Query the connected `langchain-docs` MCP server (`search_docs_by_lang_chain` / `query_docs_filesystem_docs_by_lang_chain`) to ensure any changes align with native `deepagents` and `langgraph` patterns (e.g., `create_deep_agent`, `task` delegation, middleware, checkpointing, HITL).
2. **Execute via Safe Snapshot & Rollback Wrapper:**
   - Run all code updates through `scripts/apply_update_with_snapshot_and_rollback.sh <update_script.sh>`:
     1. Takes a pre-update container snapshot (`scripts/pod_snapshot_and_test.sh snapshot`).
     2. Applies the update script.
     3. Runs the 5-point smoke test (`scripts/pod_snapshot_and_test.sh test`).
     4. Automatically rolls back all containers on failure, or proceeds on pass.
3. **Container Scope & E2E Verification:**
   - If containerized services or MCP servers are updated, provide a self-contained hot-fix script for the airgap server.
   - Verify end-to-end behavior locally with `python3 scripts/test_e2e_patching_and_email.py`.

### Path 2: Declarative YAML, Prompts & SOP Update (Zero-Code)
Use when tuning agent personas, system prompts, tool bindings, or SOPs without touching application code:

1. **Edit Declarative Config:** Update `config/agents_fleet.yaml` or SOP markdown files.
2. **Sync to PostgreSQL:** Run `./manage_fleet_config.sh sync`.
3. **Verify Locally:** Run `python3 scripts/test_e2e_patching_and_email.py`.

---

## 2. Email Dispatch for Updated Code & Reports

`send_email_inline_body.py` (via Resend API / SMTP fallback) is the standard tool for dispatching updated code, hot-fix scripts, and verification reports:

```bash
python3 send_email_inline_body.py \
  --to fayez.soufyani@gmail.com \
  --subject "<Sanitized Subject>" \
  --script <path/to/sanitized_script_or_report>
```

> **Strict Corporate Privacy Mandate:** Before sending any email, sanitize all content. NEVER include company names (e.g., Aramco), internal private IPs (`10.x`, `172.x`, `192.168.x`), employee usernames, or internal production hostnames. Use generic placeholders (`enterprise`, `rhel-node01`, `enterprise.local`).

---

## 3. Operational Guardrails

- **HITL Mode:** Keep `hitl_mode` optional (`autonomous` by default, switchable via Web UI or `/v1/settings/hitl_mode`) unless explicitly requested otherwise.
- **Autostart:** `deepagent-pod.service` (`Linger=yes`) manages automatic startup of `deepagent-prod-pod` on boot.
- **MCP Connectivity:** `langchain-docs` is configured in `.agents/mcp_config.json` (`https://docs.langchain.com/mcp`).
