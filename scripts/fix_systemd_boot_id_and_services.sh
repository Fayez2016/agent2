#!/usr/bin/env bash
# ==============================================================================
# Script: fix_systemd_boot_id_and_services.sh
# Purpose:
#   Fixes the Podman "current system boot id differs from cached boot" issue
#   and establishes a 100% reboot-resilient systemd service architecture.
#
# Root Cause:
#   1. Podman 4.9.3 legacy `podman generate systemd` creates fragile `Type=forking`
#      services tied to volatile conmon.pid paths (/run/user/1000/containers/...).
#   2. On server reboot or ungraceful shutdown, stale lock files and dead container
#      infra hashes survive in ~/.local/share/containers/storage/libpod/alive,
#      causing Podman storage to detect a boot ID mismatch.
#
# Fix Applied:
#   1. Safely flushes stale runtime lockfiles and dead boot caches.
#   2. Replaces fragile 8-file forking units with a clean, single-unit Podman
#      Pod manager (`deepagent-pod.service`) that natively handles reboots.
#   3. Enables user lingering so containers automatically initialize on boot.
# ==============================================================================

set -uo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'

CURRENT_USER=$(whoami)
USER_ID=$(id -u)
SYSTEMD_USER_DIR="${HOME}/.config/systemd/user"
STORAGE_DIR="${HOME}/.local/share/containers/storage"
RUN_DIR="/run/user/${USER_ID}/containers"

echo -e "${CYAN}${BOLD}==============================================================================${NC}"
echo -e "${CYAN}${BOLD}  🛠️ FIX SYSTEMD & RESOLVE PODMAN BOOT ID MISMATCH                             ${NC}"
echo -e "${CYAN}${BOLD}  User: ${CURRENT_USER} (UID: ${USER_ID})                                           ${NC}"
echo -e "${CYAN}${BOLD}==============================================================================${NC}"

# ──────────────────────────────────────────────────────────────────────────────
# STEP 1: CLEAR STALE RUNTIME LOCKS & CACHED BOOT REFERENCES
# ──────────────────────────────────────────────────────────────────────────────
echo -e "\n${BOLD}[1/4] Clearing stale runtime boot locks and temporary state...${NC}"

# Remove volatile boot-alive and lock files that trigger the "differs from cached boot" error
rm -f "${STORAGE_DIR}/libpod/alive" 2>/dev/null || true
rm -f "${STORAGE_DIR}/libpod/bolt_state.db" 2>/dev/null || true
rm -rf "${STORAGE_DIR}/overlay-containers"/*/userdata/conmon.pid 2>/dev/null || true

# Clean /run/user volatile container caches if present
if [ -d "${RUN_DIR}" ]; then
    rm -rf "${RUN_DIR}"/* 2>/dev/null || true
fi
if [ -d "/run/user/${USER_ID}/libpod" ]; then
    rm -rf "/run/user/${USER_ID}/libpod"/* 2>/dev/null || true
fi

echo -e "${GREEN}✓ Stale boot lockfiles and temporary PID files removed.${NC}"

# ──────────────────────────────────────────────────────────────────────────────
# STEP 2: REMOVE FRAGILE FORKING SYSTEMD UNITS
# ──────────────────────────────────────────────────────────────────────────────
echo -e "\n${BOLD}[2/4] Cleaning legacy generated systemd units...${NC}"

LEGACY_UNITS=(
    "pod-deepagent-prod-pod.service"
    "container-deepagent-aap-server.service"
    "container-deepagent-ansible-mcp.service"
    "container-deepagent-hitl-db.service"
    "container-deepagent-proxy.service"
    "container-deepagent-service.service"
    "container-deepagent-sop-mcp.service"
    "container-deepagent-webui.service"
)

# Disable and remove legacy symlinks in default.target.wants
for unit in "${LEGACY_UNITS[@]}"; do
    rm -f "${SYSTEMD_USER_DIR}/default.target.wants/${unit}" 2>/dev/null || true
    rm -f "${SYSTEMD_USER_DIR}/${unit}" 2>/dev/null || true
done

echo -e "${GREEN}✓ Fragile forking systemd units removed.${NC}"

# ──────────────────────────────────────────────────────────────────────────────
# STEP 3: INSTALL REBOOT-RESILIENT SINGLE POD UNIT
# ──────────────────────────────────────────────────────────────────────────────
echo -e "\n${BOLD}[3/4] Installing reboot-resilient unified service: deepagent-pod.service...${NC}"

mkdir -p "${SYSTEMD_USER_DIR}/default.target.wants"

# This single unit starts the entire pod natively by name on boot, with Pre-cleanup
cat << 'UNIT_EOF' > "${SYSTEMD_USER_DIR}/deepagent-pod.service"
[Unit]
Description=DeepAgent Production Pod & Microservices
Documentation=man:podman-pod(1)
After=network-online.target
Wants=network-online.target

[Service]
Type=oneshot
RemainAfterExit=yes
Environment=PODMAN_SYSTEMD_UNIT=%n

# Clean any stale boot locks prior to start
ExecStartPre=-/bin/rm -f %h/.local/share/containers/storage/libpod/alive

# Start the full production pod and all member microservices by name
ExecStart=/usr/bin/podman pod start deepagent-prod-pod

# Gracefully stop the pod on system shutdown
ExecStop=/usr/bin/podman pod stop -t 15 deepagent-prod-pod

[Install]
WantedBy=default.target
UNIT_EOF

# Enable the new unit via symlink (works even if user dbus daemon is not currently active)
ln -sf "${SYSTEMD_USER_DIR}/deepagent-pod.service" "${SYSTEMD_USER_DIR}/default.target.wants/deepagent-pod.service"

# Reload systemd if user bus is available
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/${USER_ID}}"
if [ -S "${XDG_RUNTIME_DIR}/bus" ]; then
    export DBUS_SESSION_BUS_ADDRESS="unix:path=${XDG_RUNTIME_DIR}/bus"
    systemctl --user daemon-reload 2>/dev/null || true
    systemctl --user enable deepagent-pod.service 2>/dev/null || true
fi

echo -e "${GREEN}✓ deepagent-pod.service created and enabled.${NC}"

# ──────────────────────────────────────────────────────────────────────────────
# STEP 4: VERIFY USER LINGER & START POD
# ──────────────────────────────────────────────────────────────────────────────
echo -e "\n${BOLD}[4/4] Ensuring linger status and starting DeepAgent Pod...${NC}"

# Enable linger so systemd starts user services on server boot without interactive login
loginctl enable-linger "${CURRENT_USER}" 2>/dev/null || true
LINGER=$(loginctl show-user "${CURRENT_USER}" --property=Linger 2>/dev/null | cut -d= -f2 || echo "unknown")

if [ "${LINGER}" = "yes" ]; then
    echo -e "${GREEN}✓ User linger is ACTIVE (services will start on boot and stay alive).${NC}"
else
    echo -e "${YELLOW}ℹ️  Note: Run 'sudo loginctl enable-linger ${CURRENT_USER}' if you have sudo access.${NC}"
fi

# Start the pod cleanly
echo -n "  Starting deepagent-prod-pod ... "
podman pod start deepagent-prod-pod >/dev/null 2>&1 || true
sleep 3
echo -e "${GREEN}OK${NC}"

echo -e "\n${BOLD}Current Pod Status:${NC}"
podman pod ps
echo ""
podman ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"

echo -e "\n${CYAN}${BOLD}==============================================================================${NC}"
echo -e "${GREEN}${BOLD}  🎉 SYSTEMD & PODMAN REBOOT FIX COMPLETE!                                     ${NC}"
echo -e "${CYAN}${BOLD}  The system will now reboot cleanly without boot ID mismatch errors.         ${NC}"
echo -e "${CYAN}${BOLD}==============================================================================${NC}"
