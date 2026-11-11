#!/usr/bin/env bash
# ==============================================================================
# Script: deploy_unified_host_reset_update.sh
# Purpose:
#   Deploys Unified Host Power Reset tools, playbooks, mock templates,
#   and syncs agents_fleet.yaml to the running containers.
# ==============================================================================

set -euo pipefail

BOLD='\033[1m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

echo -e "${CYAN}${BOLD}>>> Applying Unified Host Power Reset Code & Playbooks...${NC}"

# 1. Update deepagent-ansible-mcp container code
echo -n "  • Updating deepagent-ansible-mcp container ... "
podman cp deepagent_system/ansible_mcp_server.py deepagent-ansible-mcp:/app/ansible_mcp_server.py
podman restart deepagent-ansible-mcp >/dev/null
echo -e "${GREEN}✓ Done${NC}"

# 2. Update deepagent-aap-server (mock AAP) with new template
if podman ps --format "{{.Names}}" | grep -q "^deepagent-aap-server$"; then
    echo -n "  • Updating deepagent-aap-server container ... "
    podman cp deepagent_system/mock_aap.py deepagent-aap-server:/app/mock_aap.py
    podman restart deepagent-aap-server >/dev/null
    echo -e "${GREEN}✓ Done${NC}"
fi

# 3. Synchronize declarative YAML configuration to PostgreSQL
echo -n "  • Synchronizing agents_fleet.yaml to DB & reloading service ... "
./manage_fleet_config.sh sync config/agents_fleet.yaml >/dev/null
echo -e "${GREEN}✓ Done${NC}"

# 4. Wait 3 seconds for listeners to rebind
sleep 3
echo -e "${GREEN}✓ Unified Host Power Reset update deployed successfully.${NC}"
