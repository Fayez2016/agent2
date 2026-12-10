# Manual Verification Runbook for DeepAgent on Temporary Staging Machine

This runbook provides step-by-step commands you can execute tomorrow directly on the temporary staging machine (or remotely via SSH) to manually verify all aspects of the DeepAgent ecosystem.

---

## 1. Quick Access to the Temporary Machine

### Option A: From WSL / Linux Terminal on the Temp Machine
Open your WSL terminal as user `fayez`:
```bash
cd /home/fayez/agent2
```

### Option B: Remote SSH from Any Machine on the Local Network
```bash
ssh -p 2222 fayez@192.168.100.76
cd /home/fayez/agent2
```

---

## 2. Test Step 1: Automated 5-Point Health Verification
Execute the pre-configured smoke test suite:
```bash
bash scripts/pod_snapshot_and_test.sh test
```

**Expected Result:**
```text
====================================================
>>> Running DeepAgent Smoke Test...
====================================================
 [1/5] Checking container states ... PASS (All 5 containers running)
 [2/5] Verifying deepagent-service Python imports ... PASS
 [3/5] Checking FastMCP listeners (Ports 8000 & 8001) ... PASS
 [4/5] Checking internal API backend (Port 8642) ... PASS
 [5/5] Checking External HTTPS Endpoint (Port 8443) ... PASS (HTTP 200 OK)
====================================================
🎉 SMOKE TEST PASSED: System is completely healthy.
```

---

## 3. Test Step 2: Live Proxy Health & MCP Latency Probes
Inspect the detailed JSON health check through the secure Nginx reverse proxy:
```bash
curl -k -s https://127.0.0.1:8443/health | python3 -m json.tool
```

**What to Check:**
- `"database": {"status": "healthy"}`
- `"llm_gateway": {"status": "healthy", "model": "qwen/qwen-2.5-72b-instruct"}`
- `"mcp_servers" -> "ansible"`: `status: "healthy"`
- `"mcp_servers" -> "sop"`: `status: "healthy"`

---

## 4. Test Step 3: Database & Historical State Verification
Confirm the PostgreSQL database contains all historical incident threads and records:
```bash
podman exec -e PGPASSWORD=secret456 deepagent-hitl-db psql -h 127.0.0.1 -U hermes -d hitl -c "\dt"
```

Verify historical incident threads via the API:
```bash
curl -s -k https://127.0.0.1:8443/v1/threads | python3 -m json.tool | head -n 30
```

---

## 5. Test Step 4: End-to-End Agent Query & LLM Inference Test
Authenticate as operator and send an actual inference prompt to DeepAgent:

```bash
# 1. Obtain operator session token
TOKEN=$(curl -s -k -X POST https://127.0.0.1:8443/v1/auth/login \
  -H "Content-Type: application/json" \
  -d '{"username": "admin", "password": "admin123"}' | python3 -c 'import sys, json; print(json.load(sys.stdin)["session_token"])')

echo "Acquired Session Token: $TOKEN"

# 2. Send inference request to the Agent Engine
curl -s -k -X POST https://127.0.0.1:8443/v1/chat/completions \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $TOKEN" \
  -d '{
    "model": "deepagent",
    "messages": [
      {"role": "user", "content": "Hello DeepAgent, state your name and confirm you are running on the staging environment."}
    ],
    "stream": false
  }' | python3 -m json.tool
```

**Expected Result:**
Returns HTTP 200 with JSON payload containing:
```json
"choices": [
  {
    "message": {
      "role": "assistant",
      "content": "..."
    }
  }
]
```

---

## 6. Test Step 5: Web UI Dashboard Access
From the Windows host browser on the temporary machine (or any device on your Wi-Fi):
1. Open your browser: `https://localhost:8443` (or `https://192.168.100.76:8443`)
2. Accept the self-signed SSL certificate notice.
3. Login credentials:
   - **Username:** `admin`
   - **Password:** `admin123`
4. Confirm you can see the active chat session, system status, and historical threads.

---

## 7. Test Step 6: Antigravity CLI (`agy`) Verification
Confirm that the `agy` assistant is fully operational and has loaded the synced context:
```bash
cd /home/fayez/agent2
agy --version
```
To start an interactive coding / migration session:
```bash
agy
```
You can ask `agy`:
> *"What is the status of the DeepAgent pod and what is our plan to migrate back to the primary laptop?"*

It will read directly from the synchronized brain artifacts in `~/.gemini/antigravity-cli/brain/7b57ee46-0bef-49b5-8c29-c6da61df5f2f/`.

---

## Summary Checklist

| Gate | Check | Command / URL |
| :--- | :--- | :--- |
| **Gate 1** | Pod & 5 containers running | `podman ps` |
| **Gate 2** | 5-point automated smoke test | `bash scripts/pod_snapshot_and_test.sh test` |
| **Gate 3** | Proxy & FastMCP health | `curl -k https://127.0.0.1:8443/health` |
| **Gate 4** | End-to-End Chat Inference | `POST /v1/chat/completions` (with admin token) |
| **Gate 5** | Web Dashboard | `https://localhost:8443` (`admin` / `admin123`) |
| **Gate 6** | `agy` CLI Assistant | `agy --version` |
