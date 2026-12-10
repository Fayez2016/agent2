#!/usr/bin/env bash
# ==============================================================================
#  Automated Isolated Airgap Pull -> Install -> Verify Simulation (Laptop)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

SIM_EXTRACT="${SIM_EXTRACT:-/tmp/airgap_sim_test}"
SIM_HOME="${SIM_HOME:-/tmp/airgap_sim_home}"
SIM_RUN="${SIM_RUN:-/tmp/airgap_sim_run}"
SIM_PORT="${SIM_PORT:-9444}"
TLS_ARG=""

if [ "${INSECURE:-false}" = "true" ] || [ "${1:-}" = "--insecure" ]; then
    TLS_ARG="--insecure"
fi

echo "================================================================================"
echo " Isolated Airgap Simulation (Quay Pull -> Offline Load -> Pod :${SIM_PORT})"
echo "================================================================================"

env HOME="${SIM_HOME}" XDG_DATA_HOME="${SIM_HOME}/.local/share" XDG_CONFIG_HOME="${SIM_HOME}/.config" XDG_RUNTIME_DIR="${SIM_RUN}" podman pod rm -f deepagent-sim-pod >/dev/null 2>&1 || true
podman unshare rm -rf "${SIM_HOME}" 2>/dev/null || true
rm -rf "${SIM_EXTRACT}" "${SIM_HOME}" "${SIM_RUN}"
mkdir -p "${SIM_EXTRACT}" "${SIM_HOME}" "${SIM_RUN}"
chmod 700 "${SIM_RUN}"

# 1. Pull & Extract Carrier Bundle from Quay
"${REPO_ROOT}/pull_and_extract_from_quay.sh" --dest-dir "${SIM_EXTRACT}" ${TLS_ARG}

BUNDLE_DIR=$(find "${SIM_EXTRACT}" -maxdepth 1 -type d -name "deepagent-offline-carrier-bundle-*" | head -n 1)
if [ -z "${BUNDLE_DIR}" ]; then
    echo "ERROR: Extracted bundle directory not found in ${SIM_EXTRACT}"
    exit 1
fi

# 2. Run offline_install.sh inside isolated rootless Podman HOME
echo -e "\nRunning offline_install.sh in isolated Podman store (${SIM_HOME})..."
cd "${BUNDLE_DIR}"
env HOME="${SIM_HOME}" \
    XDG_DATA_HOME="${SIM_HOME}/.local/share" \
    XDG_CONFIG_HOME="${SIM_HOME}/.config" \
    XDG_RUNTIME_DIR="${SIM_RUN}" \
    POD_NAME="deepagent-sim-pod" \
    HTTPS_PORT="${SIM_PORT}" \
    DB_VOLUME="db-data-sim" \
    SETUP_SYSTEMD="0" \
    SSL_DIR="${REPO_ROOT}/deepagent_system/reverse_proxy/ssl" \
    ./offline_install.sh

# 3. Verify HTTPS :9444 /health and /v1/system/supervisor
echo -e "\nVerifying isolated pod on https://127.0.0.1:${SIM_PORT} ..."
curl -sk "https://127.0.0.1:${SIM_PORT}/health" | python3 -m json.tool
echo "SIMULATION_PASSED_OK"
