# DeepAgent Release & Airgap Deployment Runbook (`v1.3.0+`)

**Target Registry:** `quay.io/souffm0a/*`  
**Ingress Port:** `9443/tcp` (HTTPS TLS 1.2/1.3 only; `8080`, `8443`, `8642` closed)

---

## 1. Laptop — Build, Verify & Push to Quay.io

1. **Authenticate to Quay.io** (using your robot account or rotated CLI token):
   ```bash
   podman login quay.io -u 'souffm0a+agent'
   ```
2. **Build, Run Stage Gates, Scan & Push All 7 Images + Carrier Bundle:**
   ```bash
   ./scripts/release_to_quay.sh --version v1.3.0 --with-carrier
   ```
   - Useful flags:
     - `--skip-push`: Build and verify locally without pushing.
     - `--push-only`: Skip rebuild and push existing `localhost/deepagent-*:<tag>` images.
     - `--require-trivy`: Abort if `trivy` is missing or finds `HIGH`/`CRITICAL` CVEs.
3. **(Recommended) Run Isolated Airgap Simulation on Laptop:**
   Tests pulling the carrier bundle from Quay and running `offline_install.sh` in a blank-slate Podman store on port `9444` without touching your running local pod:
   ```bash
   ./scripts/simulate_airgap_pull_and_deploy.sh
   ```
   *(Pass `--insecure` if behind a corporate SSL-intercepting proxy.)*

---

## 2. Connected Transfer Host — Pull & Extract Carrier Bundle

Pull `quay.io/souffm0a/deepagent-offline-bundle:latest` and unpack the release package:
```bash
./pull_and_extract_from_quay.sh --dest-dir ./airgap_release_v1.3.0
# Add --insecure if behind an SSL-intercepting proxy
```
Transfer either `./airgap_release_v1.3.0/deepagent-offline-carrier-bundle.tar.gz` (and `tar -xzf` on the server) or the unpacked `deepagent-offline-carrier-bundle-<version>/` directory to the airgap server.

---

## 3. Airgap Server — Deploy, Configure TLS, Systemd & Firewall

1. **Prepare Runtime Secrets & TLS Certs:**
   - Place `.env.production` in the bundle directory (`POSTGRES_PASSWORD`, `AAP_TOKEN`, `CUSTOM_OPENAI_*`, `API_SERVER_KEY`).
   - Place enterprise CA-signed `server.crt` and `server.key` (`chmod 600 server.key`) in `ssl/` (or export `SSL_DIR=/path/to/ssl`).
2. **Deploy (with Snapshot/Rollback Wrapper):**
   ```bash
   cd deepagent-offline-carrier-bundle-v1.3.0
   ./offline_install.sh
   ```
   - `offline_install.sh` loads `deepagent_images.tar.gz`, starts all 7 containers in `deepagent-prod-pod` on port `9443`, verifies `7/7` health checks, and automatically runs `setup_deepagent_systemd.sh` + `setup_deepagent_backup_timer.sh` (`SETUP_SYSTEMD=1`).
   - Overridable env vars: `POD_NAME`, `HTTPS_PORT`, `DB_VOLUME`, `SSL_DIR`, `SETUP_SYSTEMD`.
3. **Sync Declarative Agents & Prompts:**
   ```bash
   ./manage_fleet_config.sh sync
   ```
4. **Restrict Access via `firewalld`:**
   ```bash
   sudo firewall-cmd --permanent --remove-port=8080/tcp || true
   sudo firewall-cmd --permanent --remove-port=8443/tcp || true
   sudo firewall-cmd --permanent --remove-port=8642/tcp || true
   sudo firewall-cmd --permanent --remove-port=9443/tcp || true
   sudo firewall-cmd --permanent --add-rich-rule='rule family="ipv4" source address="<APPROVED_IP_OR_CIDR>" port port="9443" protocol="tcp" accept'
   sudo firewall-cmd --reload
   sudo firewall-cmd --list-all
   ```

---

## 4. Post-Deploy Verification & Diagnostic Dump

```bash
python3 scripts/run_release_gates.py --stage network
./scripts/dump_release_diagnostics.sh
```
- Full E2E patching + email test (when mock AAP is enabled): `python3 scripts/test_e2e_patching_and_email.py`.

---

## 5. Fast Config/Skill-Only Updates (Zero Rebuild)

For prompt, subagent, or skill changes (`config/agents_fleet.yaml`, `deepagent_system/skills/*/SKILL.md`) that do not modify Python code or dependencies:
```bash
./manage_fleet_config.sh sync
```
*(Automatically invalidates `_COMPILED_AGENTS` cache on settings/studio updates without restarting containers.)*
