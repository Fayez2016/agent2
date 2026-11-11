import base64

def b64(path):
    with open(path, 'rb') as f:
        return base64.b64encode(f.read()).decode('utf-8')

mcp_b64 = b64('deepagent_system/ansible_mcp_server.py')
sop_b64 = b64('deepagent_system/sop_mcp_server/server.py')
pb_main_b64 = b64('deepagent_system/ansible_playbooks/unified_host_power_reset.yml')
pb_inner_b64 = b64('deepagent_system/ansible_playbooks/inner_unified_reset.yml')
yaml_b64 = b64('config/agents_fleet.yaml')

script_content = """#!/usr/bin/env bash
# ==============================================================================
# 🚀 1-CLICK AIRGAP SYNC & DEPLOYMENT: UNIFIED HOST POWER RESET
# ==============================================================================
# Includes:
#   1. Automatic container safety snapshot (backup before update)
#   2. Playbooks for AAP: unified_host_power_reset.yml & inner_unified_reset.yml
#   3. FastMCP code update: ansible_mcp_server.py & sop_mcp_server/server.py
#   4. Declarative agent fleet configuration: config/agents_fleet.yaml
#   5. In-container sync and restart of deepagent-ansible-mcp & deepagent-sop-mcp
#   6. 5-point verification smoke test
# ==============================================================================

set -euo pipefail

BOLD='\\033[1m'
GREEN='\\033[0;32m'
RED='\\033[0;31m'
YELLOW='\\033[1;33m'
CYAN='\\033[0;36m'
NC='\\033[0m'

SNAPSHOT_TAG="pre_unified_reset_$(date +%Y%m%d_%H%M%S)"

echo -e "${CYAN}${BOLD}==============================================================================${NC}"
echo -e "${CYAN}${BOLD}   🚀 1-CLICK AIRGAP SYNC: UNIFIED HOST POWER RESET (FAST-MCP & AGENTS)       ${NC}"
echo -e "${CYAN}${BOLD}==============================================================================${NC}"

# Step 1: Pre-update snapshot
echo -e "\\n${BOLD}[1/5] Capturing Container Safety Snapshot...${NC}"
if [ -f "scripts/pod_snapshot_and_test.sh" ]; then
    bash scripts/pod_snapshot_and_test.sh snapshot "${SNAPSHOT_TAG}" || echo -e "${YELLOW}Warning: Snapshot returned non-zero, continuing...${NC}"
fi

# Step 2: Unpack Playbooks and Config on Host
echo -e "\\n${BOLD}[2/5] Unpacking Playbooks, MCP Code, and Declarative Config on Host...${NC}"
mkdir -p deepagent_system/ansible_playbooks deepagent_system/sop_mcp_server config

base64 -d <<'EOF_MCP' > deepagent_system/ansible_mcp_server.py
""" + mcp_b64 + """
EOF_MCP

base64 -d <<'EOF_SOP' > deepagent_system/sop_mcp_server/server.py
""" + sop_b64 + """
EOF_SOP

base64 -d <<'EOF_PB_MAIN' > deepagent_system/ansible_playbooks/unified_host_power_reset.yml
""" + pb_main_b64 + """
EOF_PB_MAIN

base64 -d <<'EOF_PB_INNER' > deepagent_system/ansible_playbooks/inner_unified_reset.yml
""" + pb_inner_b64 + """
EOF_PB_INNER

base64 -d <<'EOF_YAML' > config/agents_fleet.yaml
""" + yaml_b64 + """
EOF_YAML

echo -e "${GREEN}✓ Files written to disk successfully.${NC}"

# Step 3: Copy to containers & restart MCP microservices
echo -e "\\n${BOLD}[3/5] Syncing Files into Running Podman Containers...${NC}"
podman cp deepagent_system/ansible_mcp_server.py deepagent-ansible-mcp:/app/ansible_mcp_server.py
podman restart deepagent-ansible-mcp >/dev/null
echo -e "  • deepagent-ansible-mcp updated and restarted: ${GREEN}✓${NC}"

podman cp deepagent_system/sop_mcp_server/server.py deepagent-sop-mcp:/app/server.py
podman restart deepagent-sop-mcp >/dev/null
echo -e "  • deepagent-sop-mcp updated and restarted: ${GREEN}✓${NC}"

# Step 4: Sync Agents Config into PostgreSQL DB
echo -e "\\n${BOLD}[4/5] Synchronizing Declarative Fleet Agents Config to PostgreSQL...${NC}"
./manage_fleet_config.sh sync config/agents_fleet.yaml >/dev/null
echo -e "  • agents_fleet.yaml synced and deepagent-service reloaded: ${GREEN}✓${NC}"

# Step 5: Verification Smoke Test
echo -e "\\n${BOLD}[5/5] Running Post-Update Verification Smoke Test...${NC}"
sleep 3
if [ -f "scripts/pod_snapshot_and_test.sh" ]; then
    bash scripts/pod_snapshot_and_test.sh test
fi

echo -e "\\n${GREEN}${BOLD}==============================================================================${NC}"
echo -e "${GREEN}${BOLD}   🎉 AIRGAP SYNC & DEPLOYMENT COMPLETED SUCCESSFULLY!                        ${NC}"
echo -e "${GREEN}${BOLD}==============================================================================${NC}"
echo -e "  • Playbooks ready for AAP Git Repo:"
echo -e "      - deepagent_system/ansible_playbooks/unified_host_power_reset.yml"
echo -e "      - deepagent_system/ansible_playbooks/inner_unified_reset.yml"
echo -e "  • AAP Job Template Name: 'Unified Host Power Reset'"
echo -e "  • FastMCP Tool Active  : 'ansible_unified_host_reset'"
echo -e "  • HITL Action Name     : 'Unified Host Power Reset'\\n"
"""

with open('scripts/deploy_unified_host_reset_airgap.sh', 'w') as f:
    f.write(script_content)

print("Generated scripts/deploy_unified_host_reset_airgap.sh successfully!")
