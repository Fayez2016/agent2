# DeepAgent Security Release, Hardening, Enhancements & Quay Optimization Plan

**Created:** 2026-12-09  
**Updated:** 2026-12-09 (Added Phase 0, Red Hat AI MCP/Skills, Laptop→Quay→Airgap Automation, Unified Stage-Gate Testing & Diagnostic Dump)  
**Target Registry:** `quay.io/souffm0a/*`

---

## 1. Scope & Objectives

1. **Upgrade All Components & Adopt New Framework Capabilities (First Step):**
   - Bump all Python dependencies, MCP servers, frontend assets, and container base images to their latest stable, patched releases.
   - Audit `langchain-docs` MCP and release notes for new native features/enhancements in the upgraded `deepagents`, `langgraph`, `langchain-mcp-adapters`, and `fastmcp` releases.
2. **Remediate All VA Security Findings:**
   - Upgrade Nginx (`>= 1.30.8` or vendor-patched), enforce security headers (`server_tokens off;`, `X-Frame-Options`, `X-Content-Type-Options`, `Content-Security-Policy`), and replace/manage the self-signed `CN=deepagent.local` certificate.
   - Rebuild all **7** container images on latest patched base images, strip build/network tools (`curl`, `git`, `build-essential`) from runtime layers, and pin `urllib3>=1.26.19` and `aiohttp>=3.14.4`.
   - **Remove legacy `ollama` / `langchain-ollama`** completely across dependencies, Python code, Web UI, Compose, and airgap scripts.
3. **Restrict Network & Port Exposure:**
   - Close external `8642` and `8080` across Compose, Podman Pod scripts, and `firewalld`; restrict `9443` via `firewalld` rich rules (or `127.0.0.1` binding).
4. **Include All Remaining Enhancements & Red Hat AI Ecosystem Integration:**
   - Universal `ToolTraceMiddleware` (`FUTURE_ENHANCEMENTS.md` §1).
   - Native DeepAgents / LangGraph audit & dead-code cleanup (`FUTURE_ENHANCEMENTS.md` §2).
   - Job-agnostic zero-loss `failed_groups` in `ansible_evaluate_job_run` + failure-signature cataloguing in `rhel_diagnostician` (`FUTURE_ENHANCEMENTS.md` §3).
   - Dynamic `{recipient_email}` alignment & cache invalidation (`FUTURE_ENHANCEMENTS.md` §4).
   - Planned Domain Expansions (`FUTURE_ENHANCEMENTS.md` §5): **PCS HA Failover Troubleshooting**, **Linux Performance & Problem Troubleshooting**, and **Red Hat AI Ecosystem Skills & MCP Integration** (`PHASE_4_REDHAT_ECOSYSTEM_SKILLS_PLAN.md`).
   - Phase 3 rootless Podman hardening & sanitized `db/init.sql` seed data.
5. **Automate Laptop → Quay → Airgap Server Release & Keep Snapshot/Ingest Tooling:**
   - Single automated pipeline from laptop build/scan/push to Quay.io, carrier extraction, and snapshot-wrapped airgap deployment with automatic rollback.
   - Retain and reuse existing snapshot, prompt/skill ingest, and rollback scripts to speed up setup and prevent regressions.
6. **Unified Stage-Gate Testing & Diagnostic Dump:**
   - Combine scattered test scripts into one unified test runner executed **after each stage**, paired with a diagnostic dump script that captures structured logs/state for joint analysis.

---

## Phase 0 — Component Upgrades & New Feature Discovery (First Task)

Before modifying application code or building images, upgrade all components to their latest stable releases and evaluate newly available native features:

1. **Upgrade Python & AI Stack to Latest Stable Releases:**
   - Resolve latest compatible versions for `deepagents`, `langgraph`, `langchain`, `langchain-openai`, `langchain-mcp-adapters`, `langgraph-checkpoint-postgres`, `fastapi`, `uvicorn`, `httpx`, `mcp`, `pydantic`, `pydantic-settings`, `psycopg2-binary`, `flask`, `requests`, `urllib3>=1.26.19`, and `aiohttp>=3.14.4`.
   - Pin exact tested versions (or a shared `constraints.txt`) across `deepagent_system/requirements.txt` and all microservice Dockerfiles (`ansible-mcp`, `sop-mcp`, `mock-aap`, `web-ui`).
2. **Upgrade Base Container Images & Frontend:**
   - Select latest patched base tags for Python (`python:3.11-slim` / `3.12-slim` or UBI9 Python), PostgreSQL (`postgres:16-alpine` / latest `16.x`), and Nginx (`>= 1.30.8` or latest vendor-patched non-root image).
   - Check `deepagent_system/web_ui/` frontend dependencies/assets for available updates.
3. **Evaluate New Features & Enhancements (`langchain-docs` MCP):**
   - Query `langchain-docs` MCP for new native capabilities in the upgraded `deepagents`, `langgraph`, and `langchain-mcp-adapters` releases (e.g., native `AgentMiddleware` hooks, `ToolCallLimitMiddleware` / `ModelCallLimitMiddleware`, `SkillsMiddleware` / `CompositeBackend`, `AsyncPostgresSaver`, `subgraphs=True, version="v2"` streaming, context summarization, native HITL interrupt improvements).
   - Document any adopted new features and breaking-change adjustments before executing Phase 1.

**Stage 0 Gate:** Run unified test suite (`--stage preflight`) + dependency/import check.

---

## Phase 1 — Code, Config, Enhancements & Red Hat AI Integration

### 1.1 Complete `ollama` / `langchain-ollama` Removal
- **Dependencies & Env:** Remove `ollama` / `langchain-ollama` from `deepagent_system/requirements.txt`, `deepagent_system/.env.example`, and skip `build_offline_ollama.sh`.
- **Backend Code:**
  - `deepagent_system/app/agent_engine.py`: Remove the silent `else: # ollama / local` fallback; enforce explicit provider validation (`custom_openai`, `openrouter`, `groq`).
  - `deepagent_system/app/config.py`: Remove `ollama_host`, `ollama_model`, `ollama_temperature`, `OLLAMA_HOST`, `OLLAMA_MODEL`.
  - `deepagent_system/app/supervisor.py`: Replace the Ollama-only `_check_llm()` probe (which currently returns `True` blindly for other providers) with a real async HTTP probe against `{base_url}/models` (with timeout, auth header, and TLS CA/verify support).
  - `deepagent_system/app/api/v1/settings.py`: Remove `ollama` provider options/endpoints.
- **Web UI & Scripts:** Remove `<option value="ollama">` from `deepagent_system/web_ui/index.html` and `deepagent_system/web_ui/app.js`; remove Ollama services/refs from `deepagent_system/docker-compose.deepagent.yml`, `deploy_from_offline_bundle.sh`, `deepagent_system/scripts/bundle_airgap_release.sh`, and `staging/k8s/02-ollama-deployment.yaml`.

### 1.2 Universal Tool-Call Traceability (`ToolTraceMiddleware`)
- Implement `ToolTraceMiddleware(AgentMiddleware)` (`from langchain.agents.middleware import AgentMiddleware`, implementing both `wrap_tool_call` and `awrap_tool_call`, verified against `langchain-docs` MCP) in `deepagent_system/app/`.
- Attach `[ToolTraceMiddleware()]` **both** to `create_deep_agent(..., middleware=[...])` **and** to every subagent dict in `subagent_configs` (DB-loaded and fallback subagents in `agent_engine.py`), so root delegations, subagents, and all MCP tool calls emit clean `TOOL_TRACE` logs without FastMCP `/mcp 400` noise or secret leakage.

### 1.3 Native DeepAgents / LangGraph Audit & Dead-Code Cleanup
- **Remove stale duplicates:** Delete nested `deepagent_system/app/app/` and `deepagent_system/app/app/app/` (currently baked into `deepagent-core` by `deepagent.Dockerfile`) and unused `deepagent_system/app/domain/tools/ansible_mcp_tools.py`.
- **Fix Skills Loading:** Copy/mount `skills/*/SKILL.md` in `deepagent.Dockerfile` and configure `CompositeBackend(default=StateBackend(), routes={"/app/skills/": FilesystemBackend(root_dir="/app/skills", virtual_mode=True)})` so disk skills (including Red Hat AI skills) load dynamically without container rebuilds.
- **Persistent Checkpointer & Native Streaming:** Wire `AsyncPostgresSaver` / `PostgresSaver` (`langgraph-checkpoint-postgres`) into `create_deep_agent(..., checkpointer=...)`; stream with `subgraphs=True, version="v2"` and `config={"configurable": {"thread_id": thread_id}, "recursion_limit": ...}` in `app/api/v1/chat.py`; unify duplicated SSE vs REST loops; replace manual `seen_signatures` loop-breaking and fabricated fallback matrices in `chat.py` with native `ToolCallLimitMiddleware` / `ModelCallLimitMiddleware` and accurate error reporting.
- **Engine & FastAPI Cleanup:** Deduplicate `AgentRepository.get_agent_by_key(domain_key)` in `agent_engine.py`, wire per-subagent `model` support, and replace deprecated `@app.on_event("startup")` in `main.py` with FastAPI `lifespan`.

### 1.4 Job-Agnostic Error Grouping & Failure-Pattern Tuning
- Update `ansible_evaluate_job_run(job_id)` in `deepagent_system/ansible_mcp_server.py` to group failures by `(category, failed_task, error_snippet)` into `failed_groups` sorted by `count` descending, listing **all** affected hostnames (`hosts: [...]`, `count: N` with zero truncation cap).
- Use a job-agnostic pattern table (`SSH_UNREACHABLE`, `AUTH_PERMISSION`, `STORAGE_FULL`, `CLUSTER_OR_SERVICE`, `PKG_LOCK`, `RPM_CONFLICT`, `REPO_NETWORK_FAIL`, fallback `TASK_FAILED`).
- Catalog recurring real-world failure signatures (DNF locks, `/var` or `/boot` space, repo timeouts, reboot hangs, RPM conflicts) in `rhel_diagnostician` and update `config/agents_fleet.yaml` + `deepagent_system/skills/fleet_patching/SKILL.md` to consume `failed_groups`.

### 1.5 Notification Email Alignment & Cache Invalidation
- Replace hardcoded emails (`youremail@enterprise.local`, `admin@enterprise.local`, personal Gmail defaults) in `config/agents_fleet.yaml`, `skills/*/SKILL.md`, `app/prompts.py`, `ansible_playbooks/send_email_notification.yml`, `api/v1/settings.py`, `web_ui/index.html`, and `db/init.sql` with `{recipient_email}` / env-backed defaults (`NOTIFICATION_EMAIL`).
- Invalidate `_COMPILED_AGENTS` cache in `agent_engine.py` whenever `/v1/settings/notification_email` or `/v1/studio/*` updates settings so changes apply immediately without container restarts.

### 1.6 Red Hat AI Ecosystem MCP/Skills & Domain Expansions
- **Red Hat AI Skills Ingestion (`PHASE_4_REDHAT_ECOSYSTEM_SKILLS_PLAN.md`):**
  - Pre-package or volume-mount certified Red Hat `.md` skills (`SKILL.md` format, e.g., RHEL CVE Remediator, OpenShift/RHEL Health Check, Satellite Content Syncer) into `/app/skills/` via `CompositeBackend`/`FilesystemBackend` (zero code rebuild for future skill drops).
- **Dynamic Red Hat MCP Server Binding:**
  - Ensure `MultiServerMCPClient` cleanly loads and hot-reloads external Red Hat FastMCP server endpoints registered in PostgreSQL `mcp_servers` (and `domain_subagents` records).
- **Planned Domain Expansions (`FUTURE_ENHANCEMENTS.md` §5):**
  - Add YAML + SOP definitions in `config/agents_fleet.yaml` and `skills/` for **PCS High-Availability Failover Troubleshooting** and **Linux Performance & Problem Troubleshooting**.

**Stage 1 Gate:** Run unified test suite (`--stage code`) verifying `ToolTraceMiddleware`, `failed_groups`, skills loading, Red Hat MCP registration, and zero `ollama` refs.

---

## Phase 2 — Container Hardening & Rebuild (All 7 Images)

### 2.1 Inventory & Dockerfile Fixes (All 7 Microservices)
1. `deepagent-core` (`deepagent_system/deepagent.Dockerfile`)
2. `deepagent-ansible-mcp` (promote & harden `legacy_hermes_backup/ansible_mcp.Dockerfile` → `deepagent_system/ansible_mcp.Dockerfile`)
3. `deepagent-sop-mcp` (`deepagent_system/sop_mcp_server/Dockerfile`)
4. `deepagent-hitl-db` (`deepagent_system/db/Dockerfile` — `postgres:16-alpine` + sanitized `db/init.sql` with historical dev rows in `conversation_threads`, `conversation_messages`, `hitl_requests`, `collected_events` cleared)
5. `deepagent-mock-aap` (`deepagent_system/mock_aap/mock_aap.Dockerfile` — reconcile `mock_aap/mock_aap.py` vs `deepagent_system/mock_aap.py`)
6. `deepagent-hitl-web` (`deepagent_system/web_ui.Dockerfile`)
7. `deepagent-proxy` (`deepagent_system/reverse_proxy/Containerfile`)

### 2.2 Base OS, Python & Nginx CVE Remediation
- **Strip runtime tools:** Remove `curl`, `git`, and `build-essential` from final runtime layers (multi-stage build in `deepagent.Dockerfile`; Python stdlib `urllib.request` for any in-container probes). Run `apt-get update && apt-get upgrade -y` during build.
- **Pin Python packages:** Remove unused `langchain-community` (and `langgraph-cli[inmem]` if not needed in prod) from `deepagent_system/requirements.txt`. Enforce `urllib3>=1.26.19` and `aiohttp>=3.14.4` across `requirements.txt` and all service Dockerfiles (`sop-mcp`, `ansible-mcp`, `mock-aap`, `web-ui`).
- **Nginx (`reverse_proxy/Containerfile` & `nginx.conf`):**
  - Upgrade from `ubi9/nginx-122:latest` to a patched Nginx base (`>= 1.30.8` or latest vendor-patched image compatible with non-root UID `1001`).
  - Maintain **one canonical** `deepagent_system/reverse_proxy/nginx.conf` (remove stale heredoc copies from `deploy_from_quay.sh`, `deploy_from_offline_bundle.sh`, `pull_and_deploy_*.sh`, and `build_offline_carrier_bundle.sh`) with `server_tokens off;`, `X-Frame-Options "SAMEORIGIN"`, `X-Content-Type-Options "nosniff"`, and `Content-Security-Policy "frame-ancestors 'self';"`.
  - Align upstream hostnames with the chosen production topology (`127.0.0.1` for Podman Pod vs service DNS names for Compose bridge, or `envsubst` templating) and add `proxy_buffering off;` / `Connection "";` on `/mcp/*`.
- **TLS Certificate (`CN=deepagent.local`):**
  - Provision an enterprise CA-signed `server.crt` / `server.key` with target host SANs (or document a formal VA exception if self-signed is required in airgap).
  - Mount certs at runtime (`chmod 600` on `server.key`) rather than baking private keys into Quay images; remove `chmod 777`/`644` on SSL dirs and gate `CN=deepagent.local` auto-generation in scripts behind an explicit dev-only flag.

### 2.3 Rootless Podman Hardening
- Enforce `--cap-drop=ALL`, `storage.conf` `ignore_chown_errors = "true"`, PostgreSQL socket routed to `/tmp` (or disabled via `-c unix_socket_directories=''`), and `127.0.0.1` intra-pod binding.

**Stage 2 Gate:** Run `trivy image --severity HIGH,CRITICAL` on all 7 built images + unified test suite (`--stage containers`).

---

## Phase 3 — Firewall & Port Exposure Hardening

1. **Close `8642` and `8080` across Compose & Pod scripts:**
   - Remove `8642:8642` and `8080:8080` from `deepagent_system/docker-compose.production.yml`, `deploy_from_quay.sh`, `offline_install.sh`, and `pull_and_deploy_*.sh` (publish only `9443:9443`, or `127.0.0.1:9443:9443` if tunneled).
   - Update post-deploy health checks in `deploy_from_quay.sh`, `deploy_from_offline_bundle.sh`, and `offline_install.sh` from `http://localhost:8642/...` to `https://127.0.0.1:9443/health` (or `/v1/system/supervisor`). Remove/update hardcoded `localhost:8642` in `deepagent_system/web_ui/src/App.tsx`.
2. **Restrict `9443` via `firewalld` on the target host:**
   ```bash
   sudo firewall-cmd --permanent --remove-port=8080/tcp
   sudo firewall-cmd --permanent --remove-port=9443/tcp
   sudo firewall-cmd --permanent --remove-port=8642/tcp

   # Allow 9443 ONLY from approved admin/jump-host/client IPs
   sudo firewall-cmd --permanent --add-rich-rule='rule family="ipv4" source address="<APPROVED_IP_OR_CIDR>" port port="9443" protocol="tcp" accept'

   sudo firewall-cmd --reload
   sudo firewall-cmd --list-all
   ```

**Stage 3 Gate:** Run unified test suite (`--stage network`) verifying `8080`/`8642` closed externally and `9443` TLS + headers + firewalld rules.

---

## Phase 4 — Automated Laptop → Quay.io → Airgap Server Release Pipeline

Automate the full release lifecycle from build laptop to airgap server through `quay.io/souffm0a/*`:

```text
[Laptop: Build + Test + Trivy Scan]
        │  (./release_to_quay.sh --version v1.3.0 --with-carrier)
        ▼
[Quay.io: quay.io/souffm0a/* (7 Images + deepagent-offline-bundle:latest)]
        │  (pull_and_extract_from_quay.sh on connected transfer host)
        ▼
[Airgap Transfer Bundle (.tar.gz + .sha256)]
        │  (scripts/apply_update_with_snapshot_and_rollback.sh + offline_install.sh)
        ▼
[Airgap Server: Snapshot → Load → Ingest Skills/Prompts → Smoke Test → Auto-Rollback on Failure]
```

1. **Rotate & Remove Hardcoded Secrets:**
   - **Rotate `QUAY_TOKEN` on Quay.io** and remove all hardcoded defaults from `push_to_quay.sh`, `build_and_push_quay_dual.sh`, `build_and_push_quay_bundle_carrier.sh`, `deploy_from_quay.sh`, `pull_and_deploy_offline.sh`, and `pull_and_deploy_online.sh`. Require `QUAY_TOKEN` via env var or `podman login quay.io`.
   - Remove hardcoded `POSTGRES_PASSWORD=secret456`, `AAP_TOKEN=mock-token`, and `hermes-api-secret` defaults; inject runtime secrets via `.env.production` (including `OPENAI_API_BASE`, `OPENAI_API_KEY`, `LLM_PROVIDER`).
2. **Unified Automated Release Script (Laptop → Quay):**
   - Consolidate `build_and_publish_all.sh`, `push_to_quay.sh`, `build_and_push_quay_dual.sh`, `build_and_push_quay_bundle_carrier.sh`, and `airgap_carrier_tools/build_offline_carrier_bundle.sh` into one parameterized script (`./release_to_quay.sh --version <tag> [--with-carrier]`):
     1. Builds all 7 images with `--pull --no-cache`.
     2. Runs Stage 2 `trivy` CVE gate + unified tests (aborts push on failure).
     3. Tags & pushes all 7 images to `quay.io/souffm0a/*:<tag>` and `:latest`.
     4. Packages and pushes the unified carrier bundle to `quay.io/souffm0a/deepagent-offline-bundle:<tag>` (fixing the `deepagent-tarball` vs `deepagent-offline-bundle` mismatch with `pull_and_extract_from_quay.sh`).
3. **Automated Airgap Ingestion & Deployment:**
   - Connected transfer host runs `./pull_and_extract_from_quay.sh` (verifying `.sha256`).
   - Airgap server executes deployment wrapped in `scripts/apply_update_with_snapshot_and_rollback.sh` + `offline_install.sh`, automatically running post-deploy health/smoke checks and rolling back if any gate fails.

**Stage 4 Gate:** Run unified test suite (`--stage airgap-e2e`) on the deployed airgap stack.

---

## Phase 5 — Operational Tooling: Snapshot, Skill/Prompt Ingestion & Rollback

Retain and standardize existing operational scripts to speed up setup, prevent prior configuration-drift issues, and guarantee safe rollback:

1. **Snapshot & Auto-Rollback:**
   - Keep `scripts/apply_update_with_snapshot_and_rollback.sh`, `scripts/pod_snapshot_and_test.sh`, and `backup_deepagent_all.sh` as mandatory wrappers around every airgap container/config update.
2. **Skill, Prompt & Agent Ingestion (Zero-Rebuild Sync):**
   - Keep `manage_fleet_config.sh`, `scripts/sync_agents.py`, `update_prompts_and_sop.sh`, and `scripts/sync_updated_fleet_prompts.sh` to declaratively sync `config/agents_fleet.yaml`, `skills/*/SKILL.md` (including Red Hat AI skills), and PostgreSQL `domain_agents` / `domain_subagents` / `mcp_servers` without rebuilding images.
   - Ensure `manage_fleet_config.sh sync` triggers `_COMPILED_AGENTS` cache invalidation so updated prompts/emails take effect immediately.

---

## Phase 6 — Unified Stage-Gate Testing & Diagnostic Dump

1. **Consolidate Scattered Test Scripts Into One Unified Runner:**
   - Merge/orchestrate `deepagent_system/tests/run_all_verification_tests.py`, `run_comprehensive_e2e_test.py`, `scripts/test_e2e_patching_and_email.py`, `scripts/test_1500_fleet_async_sim.py`, `scripts/test_airgap_health_and_auth.sh`, and `scripts/audit_airgap_fleet_readiness.sh` into a single CLI runner (e.g., `scripts/run_release_gates.py --stage <preflight|code|containers|network|airgap-e2e|all>`).
   - Execute the corresponding `--stage` gate **after every phase** before advancing to the next phase.
2. **Diagnostic Dump Script for Joint Analysis:**
   - Create/standardize a diagnostic dump script (e.g., `scripts/dump_release_diagnostics.sh`, extending `scripts/diagnose_long_patch_job.sh` and `scripts/check_integrity.sh`) that outputs a timestamped, sanitized archive/report containing:
     - Stage-gate test results & exit codes
     - `podman ps -a`, `podman images`, `podman inspect` summaries, and container logs (`TOOL_TRACE`, errors)
     - PostgreSQL `domain_agents`, `domain_subagents`, `mcp_servers`, and `system_settings` status (secrets redacted)
     - `firewall-cmd --list-all`, listening sockets (`ss -tulpn`), and `nginx -T` / header checks
   - Use this dump after any stage failure or post-deployment check so we can analyze root causes together quickly.
