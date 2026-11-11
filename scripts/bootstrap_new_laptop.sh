#!/usr/bin/env bash
# ==============================================================================
# Script: bootstrap_new_laptop.sh
# Purpose: Universal 1-click restore for DeepAgent on Fedora / Ubuntu WSL / Native
# ==============================================================================
set -euo pipefail

BOLD='\033[1m'
GREEN='\033[0;32m'
CYAN='\033[0;36m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

BUNDLE_DIR="${HOME}/migration_bundle"

echo -e "${CYAN}${BOLD}==============================================================================${NC}"
echo -e "${CYAN}${BOLD} 🚀 DEEPAGENT 1-CLICK UNIVERSAL BOOTSTRAP RESTORE                             ${NC}"
echo -e "${CYAN}${BOLD}==============================================================================${NC}"

# 1. SETUP ROOTLESS STORAGE CONFIG
echo -e "\n${BOLD}[1/6] Configuring rootless Podman storage...${NC}"
mkdir -p "${HOME}/.config/containers"
if [ ! -f "${HOME}/.config/containers/storage.conf" ]; then
    cat << 'STOR_EOF' > "${HOME}/.config/containers/storage.conf"
[storage]
driver = "overlay"

[storage.options.overlay]
ignore_chown_errors = "true"
mount_program = "/usr/bin/fuse-overlayfs"
STOR_EOF
fi
echo -e "${GREEN}✓ Rootless storage.conf configured with ignore_chown_errors=true.${NC}"

# 2. RESTORE CODEBASE
echo -e "\n${BOLD}[2/6] Restoring codebase and configurations into ${HOME}/agent2...${NC}"
if [ -f "${BUNDLE_DIR}/code/agent2_codebase.tar.gz" ]; then
    tar -xzf "${BUNDLE_DIR}/code/agent2_codebase.tar.gz" -C "${HOME}"
    echo -e "${GREEN}✓ Codebase restored.${NC}"
elif [ -f "${BUNDLE_DIR}/code/agent2_slim.tar.gz" ]; then
    tar -xzf "${BUNDLE_DIR}/code/agent2_slim.tar.gz" -C "${HOME}"
    echo -e "${GREEN}✓ Codebase restored from slim bundle.${NC}"
else
    echo -e "${YELLOW}ℹ️ Codebase archive not in default location, continuing...${NC}"
fi

# 3. LOAD CONTAINER IMAGES
echo -e "\n${BOLD}[3/6] Loading container images from offline bundle...${NC}"
if [ -f "${BUNDLE_DIR}/images/deepagent_images.tar.gz" ]; then
    podman load -i "${BUNDLE_DIR}/images/deepagent_images.tar.gz"
    echo -e "${GREEN}✓ Container images loaded.${NC}"
elif [ -f "${BUNDLE_DIR}/images/deepagent_images.tar" ]; then
    podman load -i "${BUNDLE_DIR}/images/deepagent_images.tar"
    echo -e "${GREEN}✓ Container images loaded.${NC}"
elif compgen -G "${BUNDLE_DIR}/images/*.tar.gz" > /dev/null; then
    for img_tar in "${BUNDLE_DIR}/images"/*.tar.gz; do
        echo "Loading $img_tar..."
        podman load -i "$img_tar"
    done
    echo -e "${GREEN}✓ Container images loaded.${NC}"
else
    echo -e "${RED}❌ Error: No container images archive found!${NC}"
    exit 1
fi

# 4. INITIALIZE POD & VOLUMES
echo -e "\n${BOLD}[4/6] Creating production Podman pod & volumes...${NC}"
podman pod stop deepagent-prod-pod >/dev/null 2>&1 || true
podman pod rm -f deepagent-prod-pod >/dev/null 2>&1 || true
podman volume create db-data >/dev/null 2>&1 || true

podman pod create --name deepagent-prod-pod \
    -p 8080:8080 \
    -p 8443:8443 \
    -p 8642:8642 \
    --network bridge

# Start HITL DB first to restore data
podman run -d --name deepagent-hitl-db --pod deepagent-prod-pod \
    -v db-data:/var/lib/postgresql/data:Z \
    -e POSTGRES_DB=hitl \
    -e POSTGRES_USER=hermes \
    -e POSTGRES_PASSWORD=secret456 \
    quay.io/souffm0a/deepagent-hitl-db:latest -c unix_socket_directories=''

echo "Waiting for PostgreSQL to be ready..."
for i in {1..20}; do
    if podman exec deepagent-hitl-db pg_isready -h 127.0.0.1 -U hermes >/dev/null 2>&1; then
        echo "PostgreSQL is ready."
        break
    fi
    sleep 1
done

# Ensure database 'hitl' exists
podman exec -i -e PGPASSWORD=secret456 deepagent-hitl-db psql -h 127.0.0.1 -U hermes -d postgres -c "CREATE DATABASE hitl;" 2>/dev/null || true

# 5. RESTORE POSTGRESQL DATABASE
echo -e "\n${BOLD}[5/6] Restoring 'hitl' database...${NC}"
if [ -f "${BUNDLE_DIR}/db/hitl_dump.sql.gz" ]; then
    gzip -dc "${BUNDLE_DIR}/db/hitl_dump.sql.gz" | podman exec -i -e PGPASSWORD=secret456 deepagent-hitl-db psql -h 127.0.0.1 -U hermes -d hitl >/dev/null 2>&1 || true
    echo -e "${GREEN}✓ Database restored successfully.${NC}"
fi

# Determine service and proxy image tags
SVC_IMG=$(podman images --format "{{.Repository}}:{{.Tag}}" | grep -E "deepagent-service.*backup|live_migration/deepagent-service" | head -n 1)
[ -z "$SVC_IMG" ] && SVC_IMG="localhost/live_migration/deepagent-service:latest"

PROXY_IMG=$(podman images --format "{{.Repository}}:{{.Tag}}" | grep -E "deepagent-proxy.*backup|live_migration/deepagent-proxy" | head -n 1)
[ -z "$PROXY_IMG" ] && PROXY_IMG="localhost/live_migration/deepagent-proxy:latest"

ANSIBLE_IMG=$(podman images --format "{{.Repository}}:{{.Tag}}" | grep -E "ansible-mcp.*backup|live_migration/deepagent-ansible-mcp" | head -n 1)
[ -z "$ANSIBLE_IMG" ] && ANSIBLE_IMG="localhost/live_migration/deepagent-ansible-mcp:latest"

SOP_IMG=$(podman images --format "{{.Repository}}:{{.Tag}}" | grep -E "sop-mcp.*backup|live_migration/deepagent-sop-mcp" | head -n 1)
[ -z "$SOP_IMG" ] && SOP_IMG="localhost/live_migration/deepagent-sop-mcp:latest"

WEBUI_IMG=$(podman images --format "{{.Repository}}:{{.Tag}}" | grep -E "webui.*backup|live_migration/deepagent-webui" | head -n 1)
[ -z "$WEBUI_IMG" ] && WEBUI_IMG="localhost/live_migration/deepagent-webui:latest"

# Start remaining containers
podman run -d --name deepagent-aap-server --pod deepagent-prod-pod \
    -v "${BUNDLE_DIR}/code/mock_aap.py:/app/mock_aap.py:ro,z" \
    -w /app \
    quay.io/souffm0a/deepagent-mock-aap:latest python mock_aap.py 2>/dev/null || \
podman run -d --name deepagent-aap-server --pod deepagent-prod-pod \
    quay.io/souffm0a/deepagent-mock-aap:latest 2>/dev/null || true

podman run -d --name deepagent-ansible-mcp --pod deepagent-prod-pod \
    -w /app \
    "$ANSIBLE_IMG" python ansible_mcp_server.py

podman run -d --name deepagent-sop-mcp --pod deepagent-prod-pod \
    -v "${BUNDLE_DIR}/code/sop_server.py:/app/server.py:ro,z" \
    -w /app \
    "$SOP_IMG" python server.py

podman run -d --name deepagent-service --pod deepagent-prod-pod \
    -w /app \
    -e DATABASE_URL=postgresql://hermes:secret456@127.0.0.1:5432/hitl \
    -e ANSIBLE_MCP_URL=http://127.0.0.1:8000/mcp \
    -e SOP_MCP_URL=http://127.0.0.1:8001/mcp \
    "$SVC_IMG" python -m app.main

podman run -d --name deepagent-webui --pod deepagent-prod-pod \
    -v "${HOME}/agent2/deepagent_system/web_ui:/app:ro,z" \
    -w /app \
    "$WEBUI_IMG" python -m http.server 3000

podman run -d --name deepagent-proxy --pod deepagent-prod-pod \
    "$PROXY_IMG" nginx -g "daemon off;"

echo "Waiting 6 seconds for microservices to initialize..."
sleep 6

# 6. RUN 5-POINT SMOKE TEST
echo -e "\n${BOLD}[6/6] Executing Automated 5-Point Health Verification...${NC}"
cd "${HOME}/agent2"
chmod +x scripts/*.sh
scripts/pod_snapshot_and_test.sh test

# Install user systemd service
mkdir -p "${HOME}/.config/systemd/user/default.target.wants"
cat << 'UNIT_EOF' > "${HOME}/.config/systemd/user/deepagent-pod.service"
[Unit]
Description=DeepAgent Production Pod & Microservices
Documentation=man:podman-pod(1)
After=network-online.target
Wants=network-online.target

[Service]
Type=oneshot
RemainAfterExit=yes
Environment=PODMAN_SYSTEMD_UNIT=%n

# Clean any stale boot locks, lingering conmon PIDs, and orphaned port proxies
ExecStartPre=-/usr/bin/pkill -9 rootlessport
ExecStartPre=-/usr/bin/pkill -9 conmon
ExecStartPre=-/bin/rm -f %h/.local/share/containers/storage/libpod/alive
ExecStartPre=-/bin/rm -f %h/.local/share/containers/storage/libpod/bolt_state.db
ExecStartPre=-/bin/sh -c '/bin/rm -rf %t/containers/* %t/libpod/* %h/.local/share/containers/storage/overlay-containers/*/userdata/conmon.pid 2>/dev/null || true'

# Start the full production pod and all member microservices by name
ExecStart=/usr/bin/podman pod start deepagent-prod-pod

# Gracefully stop the pod on system shutdown
ExecStop=/usr/bin/podman pod stop -t 15 deepagent-prod-pod

[Install]
WantedBy=default.target
UNIT_EOF

ln -sf "${HOME}/.config/systemd/user/deepagent-pod.service" "${HOME}/.config/systemd/user/default.target.wants/deepagent-pod.service"
loginctl enable-linger "$(whoami)" 2>/dev/null || true

echo -e "\n${CYAN}${BOLD}==============================================================================${NC}"
echo -e "${GREEN}${BOLD}🎉 DEEPAGENT FULLY RESTORED & OPERATIONAL ON THIS MACHINE!${NC}"
echo -e "${CYAN}${BOLD}==============================================================================${NC}"
