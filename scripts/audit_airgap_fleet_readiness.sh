#!/usr/bin/env bash
# ==============================================================================
# Script: audit_airgap_fleet_readiness.sh
# Purpose:
#   Self-contained airgap readiness diagnostic and automated sync tool.
#   1. Tests whether FastMCP exposes ansible_launch_fleet_patch & ansible_evaluate_job_run.
#   2. Inspects PostgreSQL domain_subagents for fleet_patcher and rhel_diagnostician tool bindings.
#   3. Validates whether the active container files match the latest repository versions.
#   4. Checks email multi-line formatting readiness.
#   5. Offers automated 1-click remediation if any gap is found.
# ==============================================================================

set -uo pipefail

BOLD='\033[1m'
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

AUTO_FIX=false
if [ "${1:-}" == "--fix" ]; then
    AUTO_FIX=true
fi

echo -e "${CYAN}${BOLD}==============================================================================${NC}"
echo -e "${CYAN}${BOLD}   🔍 AIRGAP FLEET READINESS & SUITE DIAGNOSTIC AUDIT                         ${NC}"
echo -e "${CYAN}${BOLD}==============================================================================${NC}"

GAPS_FOUND=0

# ------------------------------------------------------------------------------
# Gate 1: Check FastMCP Live Tools via Local Studio HTTPS API (Port 8443)
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[1/4] Checking FastMCP Live Exposed Tools on Port 8000/8443...${NC}"

MCP_AUDIT_OUTPUT=$(python3 - << 'PYEOF' 2>/dev/null
import urllib.request, json, ssl, sys

ctx = ssl.create_default_context()
ctx.check_hostname = False
ctx.verify_mode = ssl.CERT_NONE

req = urllib.request.Request("https://127.0.0.1:8443/v1/studio/mcp_servers/ansible/ping", method="POST")
try:
    with urllib.request.urlopen(req, context=ctx, timeout=5) as res:
        data = json.loads(res.read().decode())
        tools = set(data.get("tools", []))
        has_launch = "ansible_launch_fleet_patch" in tools
        has_eval = "ansible_evaluate_job_run" in tools
        has_email = "ansible_send_email" in tools
        print(f"STATUS:SUCCESS|COUNT:{len(tools)}|LAUNCH:{has_launch}|EVAL:{has_eval}|EMAIL:{has_email}")
except Exception as e:
    print(f"STATUS:ERROR|MSG:{e}")
PYEOF
)

if [[ "$MCP_AUDIT_OUTPUT" =~ STATUS:SUCCESS ]]; then
    TOTAL_TOOLS=$(echo "$MCP_AUDIT_OUTPUT" | sed -n 's/.*COUNT:\([0-9]*\).*/\1/p')
    HAS_LAUNCH=$(echo "$MCP_AUDIT_OUTPUT" | sed -n 's/.*LAUNCH:\([A-Za-z]*\).*/\1/p')
    HAS_EVAL=$(echo "$MCP_AUDIT_OUTPUT" | sed -n 's/.*EVAL:\([A-Za-z]*\).*/\1/p')
    
    echo -e "  • Total Tools Discovered: ${BOLD}${TOTAL_TOOLS}${NC}"
    if [ "$HAS_LAUNCH" == "True" ] && [ "$HAS_EVAL" == "True" ]; then
        echo -e "  • ${GREEN}✓ FastMCP live toolset contains 'ansible_launch_fleet_patch' & 'ansible_evaluate_job_run'${NC}"
    else
        echo -e "  • ${RED}❌ FastMCP is missing 'ansible_launch_fleet_patch' or 'ansible_evaluate_job_run'!${NC}"
        echo -e "    ${YELLOW}Cause: Container deepagent-ansible-mcp is running older code.${NC}"
        GAPS_FOUND=$((GAPS_FOUND + 1))
    fi
else
    echo -e "  • ${RED}❌ Could not connect to FastMCP endpoint via API: ${MCP_AUDIT_OUTPUT}${NC}"
    GAPS_FOUND=$((GAPS_FOUND + 1))
fi

# ------------------------------------------------------------------------------
# Gate 2: Check PostgreSQL domain_subagents tool_bindings
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[2/4] Checking PostgreSQL domain_subagents Tool Bindings...${NC}"

DB_AUDIT_OUTPUT=$(python3 - << 'PYEOF' 2>/dev/null
import urllib.request, json, ssl

ctx = ssl.create_default_context()
ctx.check_hostname = False
ctx.verify_mode = ssl.CERT_NONE

req = urllib.request.Request("https://127.0.0.1:8443/v1/studio/agents", method="GET")
try:
    with urllib.request.urlopen(req, context=ctx, timeout=5) as res:
        data = json.loads(res.read().decode())
        agents = data.get("agents", [])
        if not agents:
            print("STATUS:NO_AGENTS")
            sys.exit(0)
        root = agents[0]
        subagents = {s["name"]: s.get("tool_bindings", []) for s in root.get("subagents", [])}
        fp_tools = subagents.get("fleet_patcher", [])
        has_fp_launch = "ansible_launch_fleet_patch" in fp_tools
        has_fp_eval = "ansible_evaluate_job_run" in fp_tools
        print(f"STATUS:SUCCESS|FP_LAUNCH:{has_fp_launch}|FP_EVAL:{has_fp_eval}|FP_COUNT:{len(fp_tools)}")
except Exception as e:
    print(f"STATUS:ERROR|MSG:{e}")
PYEOF
)

if [[ "$DB_AUDIT_OUTPUT" =~ STATUS:SUCCESS ]]; then
    FP_LAUNCH=$(echo "$DB_AUDIT_OUTPUT" | sed -n 's/.*FP_LAUNCH:\([A-Za-z]*\).*/\1/p')
    FP_EVAL=$(echo "$DB_AUDIT_OUTPUT" | sed -n 's/.*FP_EVAL:\([A-Za-z]*\).*/\1/p')
    FP_COUNT=$(echo "$DB_AUDIT_OUTPUT" | sed -n 's/.*FP_COUNT:\([0-9]*\).*/\1/p')
    
    echo -e "  • fleet_patcher bound tools: ${BOLD}${FP_COUNT}${NC}"
    if [ "$FP_LAUNCH" == "True" ] && [ "$FP_EVAL" == "True" ]; then
        echo -e "  • ${GREEN}✓ PostgreSQL domain_subagents correctly binds 'ansible_launch_fleet_patch' to fleet_patcher${NC}"
    else
        echo -e "  • ${RED}❌ fleet_patcher in PostgreSQL is missing unified patching bindings!${NC}"
        echo -e "    ${YELLOW}Cause: Database has not been synced with config/agents_fleet.yaml.${NC}"
        GAPS_FOUND=$((GAPS_FOUND + 1))
    fi
else
    echo -e "  • ${RED}❌ Could not query agent definitions from PostgreSQL: ${DB_AUDIT_OUTPUT}${NC}"
    GAPS_FOUND=$((GAPS_FOUND + 1))
fi

# ------------------------------------------------------------------------------
# Gate 3: Container Source Code Synchronization (ansible_mcp_server.py)
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[3/4] Verifying File Checksums inside Containers...${NC}"

if podman ps --format "{{.Names}}" | grep -q "deepagent-ansible-mcp"; then
    HOST_MD5=$(md5sum deepagent_system/ansible_mcp_server.py 2>/dev/null | awk '{print $1}')
    CONTAINER_MD5=$(podman exec deepagent-ansible-mcp md5sum /app/ansible_mcp_server.py 2>/dev/null | awk '{print $1}')
    
    if [ "$HOST_MD5" == "$CONTAINER_MD5" ] && [ -n "$HOST_MD5" ]; then
        echo -e "  • ${GREEN}✓ deepagent-ansible-mcp code is synchronized (MD5: ${HOST_MD5:0:8}...)${NC}"
    else
        echo -e "  • ${RED}❌ deepagent-ansible-mcp is OUT OF SYNC!${NC}"
        echo -e "    Host MD5     : ${HOST_MD5}"
        echo -e "    Container MD5: ${CONTAINER_MD5}"
        GAPS_FOUND=$((GAPS_FOUND + 1))
    fi
else
    echo -e "  • ${YELLOW}⚠️ Container deepagent-ansible-mcp is not running.${NC}"
    GAPS_FOUND=$((GAPS_FOUND + 1))
fi

# ------------------------------------------------------------------------------
# Gate 4: Email Multi-Line Preservation
# ------------------------------------------------------------------------------
echo -e "\n${BOLD}[4/4] Checking Email Multi-Line Preservation...${NC}"
if grep -q "DOUBLE-NEWLINE" config/agents_fleet.yaml || grep -q "\\\\n\\\\n" config/agents_fleet.yaml; then
    echo -e "  • ${GREEN}✓ agents_fleet.yaml enforces explicit \\n\\n double newline separation.${NC}"
else
    echo -e "  • ${YELLOW}⚠️ agents_fleet.yaml may lack strict \\n\\n double newline spacing directives.${NC}"
fi

# ------------------------------------------------------------------------------
# Summary & Automated Remediation
# ------------------------------------------------------------------------------
echo -e "\n${CYAN}${BOLD}==============================================================================${NC}"
if [ "$GAPS_FOUND" -eq 0 ]; then
    echo -e "${GREEN}${BOLD}  ✅ ALL AUDIT GATES PASSED! Environment is 100% ready for fleet patching.${NC}"
    echo -e "${CYAN}${BOLD}==============================================================================${NC}"
    exit 0
else
    echo -e "${RED}${BOLD}  ⚠️ GAPS DETECTED: ${GAPS_FOUND} issue(s) require synchronization.${NC}"
    echo -e "${CYAN}${BOLD}==============================================================================${NC}"

    if [ "$AUTO_FIX" = true ]; then
        echo -e "\n${BOLD}>>> Executing Automatic Synchronization and Container Reload...${NC}"
        
        # 1. Hot-patch ansible_mcp_server.py into container
        if [ -f "deepagent_system/ansible_mcp_server.py" ]; then
            echo -n "  • Updating deepagent-ansible-mcp container ... "
            podman cp deepagent_system/ansible_mcp_server.py deepagent-ansible-mcp:/app/ansible_mcp_server.py
            podman restart deepagent-ansible-mcp >/dev/null 2>&1
            echo -e "${GREEN}DONE${NC}"
        fi
        
        # 2. Sync database via manage_fleet_config.sh
        if [ -f "./manage_fleet_config.sh" ]; then
            echo -n "  • Syncing PostgreSQL agent definitions ... "
            ./manage_fleet_config.sh sync config/agents_fleet.yaml >/dev/null 2>&1 || true
            echo -e "${GREEN}DONE${NC}"
        fi

        # 3. Restart core service
        echo -n "  • Reloading deepagent-service ... "
        podman restart deepagent-service >/dev/null 2>&1
        echo -e "${GREEN}DONE${NC}"

        echo -e "\n${GREEN}✓ Synchronization complete. Re-run this audit to verify.${NC}"
    else
        echo -e "\n${YELLOW}To automatically fix these gaps, execute:${NC}"
        echo -e "  ${BOLD}bash scripts/audit_airgap_fleet_readiness.sh --fix${NC}"
        echo -e "Or deploy the full bundle via:"
        echo -e "  ${BOLD}bash scripts/deploy_fleet_patching_airgap.sh${NC}"
    fi
    exit 1
fi
