#!/usr/bin/env bash
# ==============================================================================
#  Diagnostic Dump Script for Joint Analysis (Sanitized)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
OUT_DIR="${REPO_ROOT}/diagnostics"
TS="$(date +%Y%m%d_%H%M%S)"
DUMP_FILE="${OUT_DIR}/release_diag_${TS}.txt"

mkdir -p "${OUT_DIR}"

{
    echo "=== DeepAgent Release Diagnostic Dump (${TS}) ==="
    echo ""
    echo "--- 1. Stage-Gate Preflight/Code/Containers Check ---"
    python3 "${SCRIPT_DIR}/run_release_gates.py" --stage preflight || true
    python3 "${SCRIPT_DIR}/run_release_gates.py" --stage code || true
    python3 "${SCRIPT_DIR}/run_release_gates.py" --stage containers || true

    echo ""
    echo "--- 2. Podman Containers & Images ---"
    podman ps -a 2>&1 || true
    podman images 2>&1 || true

    echo ""
    echo "--- 3. Listening Ports & Firewall ---"
    ss -tulpn 2>&1 | grep -E '8080|8443|9443|8642|8000|8001|5432' || echo "No matching ports listening."
    if command -v firewall-cmd >/dev/null 2>&1; then
        firewall-cmd --list-all 2>&1 || true
    fi

    echo ""
    echo "--- 4. Recent TOOL_TRACE & Error Logs (deepagent-service) ---"
    podman logs --tail 100 deepagent-service 2>&1 | grep -E 'TOOL_TRACE|ERROR|WARNING' || true

    echo ""
    echo "--- 5. DB Registry State (Sanitized) ---"
    podman exec deepagent-hitl-db psql -U "${POSTGRES_USER:-hermes}" -d "${POSTGRES_DB:-hitl}" \
        -c "SELECT key_name, domain_category, model_provider, model_name FROM domain_agents;" 2>&1 || true
    podman exec deepagent-hitl-db psql -U "${POSTGRES_USER:-hermes}" -d "${POSTGRES_DB:-hitl}" \
        -c "SELECT name, domain_scope, url, is_active FROM mcp_servers;" 2>&1 || true
} > "${DUMP_FILE}"

echo "Diagnostic dump saved to: ${DUMP_FILE}"
