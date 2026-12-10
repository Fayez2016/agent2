# AGY Autonomous Migration Directive: Staging -> Fresh Fedora Laptop

This document is the exact master prompt, operational plan, and execution runbook for **Antigravity (`agy`)** to autonomously migrate the DeepAgent ecosystem and all associated tools back from this temporary WSL staging machine to your freshly formatted Fedora laptop.

---

## 1. How to Launch AGY on the Temp Machine

Once you install Fedora on your primary laptop, open a terminal on this staging machine (or via Windows WSL):

```bash
cd /home/fayez/agent2
agy
```

Then copy and paste the prompt below into `agy`.

---

## 2. Master Prompt to Give to AGY

```text
You are the DeepAgent Migration Commander.
Our primary laptop has just been formatted with a clean installation of Fedora.
Your task is to autonomously execute the reverse-migration of DeepAgent, all container images, the PostgreSQL hitl database, the codebase, and Antigravity configuration from this temporary machine to the new Fedora laptop.

Target Fedora Laptop Details:
- Target User: fayez
- Target IP: <ENTER_NEW_FEDORA_IP_HERE>
- Protocol: SSH port 22

Execution Plan:
1. Validate SSH connectivity and authentication to fayez@<FEDORA_IP>.
2. Generate the ultra-compact 'agent2_slim.tar.gz' (< 20 MB) excluding .ollama and historical heavy bundles.
3. Dump the live PostgreSQL 'hitl' database to hitl_dump.sql.gz.
4. Export or package the required microservice container images into the migration bundle.
5. Transfer the migration bundle, git credentials (~/.git-credentials), SSH keys (~/.ssh), and agy config to the Fedora laptop.
6. Trigger remote execution of ~/migration_bundle/bootstrap_new_laptop.sh on Fedora.
7. Poll and verify all 5 smoke test gates on the new laptop:
   - All 5 containers running
   - deepagent-service Python imports pass
   - FastMCP listeners active on 8000 and 8001
   - Internal API backend healthy on 8642
   - HTTPS endpoint responding 200 OK on 8443
8. Dispatch a sanitized plain-text completion report to fayez.soufyani@gmail.com using send_email_inline_body.py (strictly adhering to corporate privacy rules).

Follow the steps outlined in /home/fayez/agent2/AGY_REVERSE_MIGRATION_FEDORA.md. Proceed autonomously step by step.
```

---

## 3. Step-by-Step Technical Execution Plan (What AGY Will Do)

```mermaid
flowchart TD
    A["User triggers AGY with IP"] --> B["Gate 1: Verify SSH to Fedora"]
    B --> C["Gate 2: Package Slim Codebase (<20MB)"]
    C --> D["Gate 3: Live PG_Dump (hitl DB)"]
    D --> E["Gate 4: Rsync Bundle to Fedora ~/migration_bundle"]
    E --> F["Gate 5: Remote Execute bootstrap_new_laptop.sh"]
    F --> G["Gate 6: Run 5-Point Smoke Verification"]
    G --> H["Gate 7: Dispatch Sanitized Confirmation Email"]
```

### Phase 1: Pre-Flight Verification on Fedora Target
On Fedora, ensure `sshd` and `podman` are installed:
```bash
sudo dnf install -y podman git rsync openssh-server
sudo systemctl enable --now sshd
```

### Phase 2: Live Export on Temporary Machine
1. **Slim Codebase Packaging:**
   ```bash
   cd /home/fayez/agent2
   tar --exclude='.ollama' \
       --exclude='deepagent-offline-carrier-bundle*' \
       --exclude='.git' \
       -czf /home/fayez/migration_bundle/code/agent2_slim.tar.gz -C /home/fayez agent2
   ```
2. **Database Snapshot:**
   ```bash
   podman exec -e PGPASSWORD=secret456 deepagent-hitl-db pg_dump -h 127.0.0.1 -U hermes -d hitl | gzip -c > /home/fayez/migration_bundle/db/hitl_dump.sql.gz
   ```

### Phase 3: High-Speed Payload Transfer
```bash
FEDORA_IP="<TARGET_IP>"

# 1. Transfer Migration Bundle
rsync -avzP /home/fayez/migration_bundle/ fayez@${FEDORA_IP}:~/migration_bundle/

# 2. Transfer Credentials & AGY Soul Config
scp ~/.git-credentials fayez@${FEDORA_IP}:~/.git-credentials
scp -r ~/.gemini fayez@${FEDORA_IP}:~/.gemini
```

### Phase 4: Remote 1-Click Execution & Smoke Testing
```bash
ssh fayez@${FEDORA_IP} "cd ~/migration_bundle && chmod +x bootstrap_new_laptop.sh && ./bootstrap_new_laptop.sh"
```

### Phase 5: Verification & Email Dispatch
AGY will confirm:
- `curl -k -s https://${FEDORA_IP}:8443/health`
- Send sanitized completion email via `python3 send_email_inline_body.py`.
