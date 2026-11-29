#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

echo ">>> [1/3] Updating ansible_mcp_server.py inside deepagent-ansible-mcp container..."
podman cp "${REPO_ROOT}/deepagent_system/ansible_mcp_server.py" deepagent-ansible-mcp:/app/ansible_mcp_server.py

echo ">>> [2/3] Restarting deepagent-ansible-mcp..."
podman restart deepagent-ansible-mcp >/dev/null
sleep 3

echo ">>> [3/3] Syncing declarative YAML config (config/agents_fleet.yaml) to PostgreSQL..."
cd "${REPO_ROOT}"
./manage_fleet_config.sh sync
