# DeepAgent Security Remediation & Firewall Reference

**Date:** 2026-12-09  
**Release:** `v1.3.0` (`quay.io/souffm0a/*`)  
**Source Assessment:** `VA-November-2026-724-Vulnerability Assessment Nov-30-26` (`Application-Overdue` & `Application-New`)

---

## 1. Security Issues Found & Verified Fixes (`v1.3.0`)

| # | VA Finding | Affected Component / Path | Fix Implemented | Verified Version / State |
| :--- | :--- | :--- | :--- | :--- |
| 1 | **Stale Podman Overlay Layers** (`libcurl` 7.76.1 / 8.14.1, `urllib3` 1.26.5, `aiohttp` 3.13.3, `libcrypto` 3.0.13, `openssl` 3.5.1, `ollama` 0.6.2) | `/opt/home/saua/.local/share/containers/storage/overlay/*` | Full Podman cleanup on host (`podman stop -a`, `podman rm -a`, `podman system prune -a --volumes -f`) + rebuilt all 7 images from scratch (`--pull --no-cache`). | All stale overlay layers removed (`27.57GB` reclaimed). |
| 2 | **Legacy `ollama` Package & Config** (`0.6.2`, vendor advisory) | `requirements.txt`, `agent_engine.py`, `config.py`, `supervisor.py`, `settings.py`, `web_ui/*`, `~/.ollama/` | Removed `ollama` / `langchain-ollama` from dependencies, backend, and UI; deleted `~/.ollama/` on target host. | Zero `ollama` references (`run_release_gates.py --stage code`: **PASS**). |
| 3 | **Outdated Nginx** (`1.22.1` < `1.30.8`) | `deepagent_system/reverse_proxy/Containerfile` (`ubi9/nginx-122`) | Upgraded proxy base to `docker.io/nginxinc/nginx-unprivileged:alpine` with `apk upgrade --no-cache`. | `nginx/1.31.7` (`deepagent-proxy:v1.3.0`). |
| 4 | **Missing Clickjacking & Security Headers + Version Banner** | `deepagent_system/reverse_proxy/nginx.conf` | Added `server_tokens off;`, `X-Frame-Options "SAMEORIGIN" always;`, `X-Content-Type-Options "nosniff" always;`, `Content-Security-Policy "frame-ancestors 'self';" always;`, and `Strict-Transport-Security`. | Verified via `run_release_gates.py --stage network`: **PASS**. |
| 5 | **Vulnerable `curl` / `libcurl`** (`7.76.1` / `8.14.1` < `8.22.0`/`8.23.0`) | `deepagent.Dockerfile`, `ansible_mcp.Dockerfile`, `sop_mcp_server/Dockerfile`, `reverse_proxy/Containerfile` | Stripped `curl`, `git`, and `build-essential` from Python runtime images (multi-stage build); upgraded Alpine `curl`/`libcurl` in proxy. | `curl-8.23.0-r0` / `libcurl-8.23.0-r0` in proxy; absent in Python runtime images. |
| 6 | **Vulnerable `openssl` / `libcrypto`** (`3.0.13` < `3.0.16`, `3.5.1` < `3.5.10`) | Python & Proxy base images | Rebuilt all images with `apt-get update && apt-get upgrade -y` (Debian) and `apk upgrade --no-cache` (Alpine). | `3.5.10-r0` (Alpine proxy) & `3.5.10-1~deb13u1` (Debian Python images). |
| 7 | **Vulnerable `urllib3` & `aiohttp`** (`urllib3` 1.26.5 < `1.26.19`, `aiohttp` 3.13.3 < `3.14.4`) | `deepagent_system/requirements.txt`, `constraints.txt`, service Dockerfiles | Pinned `urllib3>=2.8.0` and `aiohttp>=3.14.5`; removed unused `langchain-community`. | `urllib3: 2.8.0`, `aiohttp: 3.14.5` (`deepagent-service`, `deepagent-ansible-mcp`). |
| 8 | **Exposed HTTP & Direct API Ports** (`8080`, `8642`, and standard `8443`) | `reverse_proxy/nginx.conf`, `Containerfile`, `docker-compose.production.yml` | Removed `8080` and `8642` external bindings; moved HTTPS proxy port from `8443` to non-standard **`9443`**. | Only `9443` listening (`run_release_gates.py --stage network`: **PASS**). |
| 9 | **Self-Signed / Untrusted TLS Cert** (`CN=deepagent.local`) | `/etc/nginx/ssl/server.crt` & `server.key` | Removed private keys from Quay image; mount **enterprise CA-signed** cert/key at runtime (`chmod 600 server.key`). | **Action at deploy:** Mount CA-signed cert on target host (or file VA exception if self-signed). |

---

## 2. Production `firewalld` Rules (Target RHEL Host)

Run these on the target server after deploying `v1.3.0` to ensure only approved admin/client IPs can reach port **`9443`**, while `8080`, `8443`, and `8642` remain closed:

```bash
# 1. Remove old/broad port rules if present
sudo firewall-cmd --permanent --remove-port=8080/tcp || true
sudo firewall-cmd --permanent --remove-port=8443/tcp || true
sudo firewall-cmd --permanent --remove-port=8642/tcp || true
sudo firewall-cmd --permanent --remove-port=9443/tcp || true

# 2. Allow HTTPS :9443 ONLY from approved admin/jump-host/client IP or subnet
sudo firewall-cmd --permanent --add-rich-rule='rule family="ipv4" source address="<APPROVED_IP_OR_CIDR>" port port="9443" protocol="tcp" accept'

# (Optional) Repeat --add-rich-rule for additional approved source IPs/CIDRs

# 3. Reload and verify
sudo firewall-cmd --reload
sudo firewall-cmd --list-all
```

---

## 3. Post-Deploy Verification Commands

```bash
# 1. Confirm only 9443 is listening externally
ss -tulpn | grep -E '8080|8443|9443|8642'

# 2. Verify TLS headers, closed ports (8080, 8443, 8642), and :9443 health
python3 scripts/run_release_gates.py --stage network

# 3. Capture diagnostic snapshot for audit/VA closure
./scripts/dump_release_diagnostics.sh
```
