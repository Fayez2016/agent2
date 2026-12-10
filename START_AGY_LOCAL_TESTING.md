# AGY Local Verification Directive

Welcome back to your primary laptop!
This file outlines the exact local smoke test instructions for **Antigravity (`agy`)** to verify the DeepAgent ecosystem locally.

---

## 1. How to Launch AGY on this Laptop

Open your terminal on this machine:
```bash
cd ~/agent2
agy
```

---

## 2. Prompt to Paste into AGY

```text
You are Antigravity, the autonomous SRE assistant for DeepAgent.
We have just restored this workstation from the temporary staging machine.

Please perform a comprehensive local health and functionality check:
1. Verify container status: Ensure deepagent-prod-pod and all microservices (hitl-db, service, proxy, ansible-mcp, sop-mcp, webui) are running.
2. Run the 5-point smoke test script: Execute `scripts/pod_snapshot_and_test.sh test` and confirm all 5 gates pass.
3. Verify FastMCP MCP tools and endpoint health:
   - Check http://127.0.0.1:8000/mcp
   - Check http://127.0.0.1:8001/mcp
4. Verify HTTPS ingress:
   - Run `curl -k -s https://localhost:8443/health` and verify HTTP 200 OK.
5. Verify PostgreSQL database:
   - Run a test query against the `hitl` database to ensure tables and schema are intact.
6. Check systemd persistence:
   - Confirm `deepagent-pod.service` is active/enabled for the user.
7. Dispatch a sanitized plain-text confirmation report to fayez.soufyani@gmail.com using `python3 send_email_inline_body.py` adhering to all privacy mandates.

Report all test findings concisely.
```

---

## 3. Quick Terminal Test Commands (Manual Alternative)

If you wish to run quick checks manually in bash before opening `agy`:

```bash
# 1. Check Podman containers
podman ps

# 2. Run the full automated 5-point test
cd ~/agent2
./scripts/pod_snapshot_and_test.sh test

# 3. Test HTTPS endpoint directly
curl -k https://localhost:8443/health
```
