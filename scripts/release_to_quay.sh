#!/usr/bin/env bash
# ==============================================================================
#  Unified Laptop -> Quay.io Release Pipeline (Build -> Test -> Scan -> Push)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
SYSTEM_DIR="${REPO_ROOT}/deepagent_system"

QUAY_USER="${QUAY_USER:-souffm0a}"
QUAY_REGISTRY="quay.io/${QUAY_USER}"
VERSION_TAG="v1.3.0-$(date +%Y%m%d)"
WITH_CARRIER=false
SKIP_PUSH=false
PUSH_ONLY=false
REQUIRE_TRIVY=false

while [[ $# -gt 0 ]]; do
    case "$1" in
        --version) VERSION_TAG="$2"; shift 2 ;;
        --with-carrier) WITH_CARRIER=true; shift ;;
        --skip-push) SKIP_PUSH=true; shift ;;
        --push-only) PUSH_ONLY=true; shift ;;
        --require-trivy) REQUIRE_TRIVY=true; shift ;;
        -h|--help)
            echo "Usage: $0 [--version <tag>] [--with-carrier] [--skip-push] [--push-only] [--require-trivy]"
            exit 0
            ;;
        *) echo "Unknown argument: $1"; exit 1 ;;
    esac
done

echo "================================================================================"
echo " DeepAgent Unified Quay Release: ${QUAY_REGISTRY} (${VERSION_TAG})"
echo "================================================================================"

# 1. Stage-Gate: Code & Preflight Tests
python3 "${SCRIPT_DIR}/run_release_gates.py" --stage code

# 2. Build all 7 Microservice Images (--pull --no-cache) unless --push-only
if [ "${PUSH_ONLY}" = false ]; then
    echo -e "\n[1/4] Building all 7 hardened microservice images..."
    podman build --pull --no-cache -t "localhost/deepagent-core:${VERSION_TAG}" -f "${SYSTEM_DIR}/deepagent.Dockerfile" "${SYSTEM_DIR}"
    podman build --pull --no-cache -t "localhost/deepagent-ansible-mcp:${VERSION_TAG}" -f "${SYSTEM_DIR}/ansible_mcp.Dockerfile" "${SYSTEM_DIR}"
    podman build --pull --no-cache -t "localhost/deepagent-sop-mcp:${VERSION_TAG}" -f "${SYSTEM_DIR}/sop_mcp_server/Dockerfile" "${SYSTEM_DIR}/sop_mcp_server"
    podman build --pull --no-cache -t "localhost/deepagent-hitl-db:${VERSION_TAG}" -f "${REPO_ROOT}/db/Dockerfile" "${REPO_ROOT}/db"
    podman build --pull --no-cache -t "localhost/deepagent-mock-aap:${VERSION_TAG}" -f "${SYSTEM_DIR}/mock_aap/mock_aap.Dockerfile" "${SYSTEM_DIR}/mock_aap"
    podman build --pull --no-cache -t "localhost/deepagent-hitl-web:${VERSION_TAG}" -f "${SYSTEM_DIR}/web_ui.Dockerfile" "${SYSTEM_DIR}"
    podman build --pull --no-cache -t "localhost/deepagent-proxy:${VERSION_TAG}" -f "${SYSTEM_DIR}/reverse_proxy/Containerfile" "${SYSTEM_DIR}/reverse_proxy"
else
    echo -e "\n[1/4] --push-only set: reusing existing localhost/deepagent-*:${VERSION_TAG} images."
fi

IMAGES=(
    "deepagent-core"
    "deepagent-ansible-mcp"
    "deepagent-sop-mcp"
    "deepagent-hitl-db"
    "deepagent-mock-aap"
    "deepagent-hitl-web"
    "deepagent-proxy"
)

# 3. Pre-Push Vulnerability Gate (Trivy)
echo -e "\n[2/4] Running Pre-Push Vulnerability Scan..."
if command -v trivy >/dev/null 2>&1; then
    for img in "${IMAGES[@]}"; do
        echo "  Scanning localhost/${img}:${VERSION_TAG} ..."
        trivy image --severity HIGH,CRITICAL --exit-code 1 "localhost/${img}:${VERSION_TAG}"
    done
elif [ "${REQUIRE_TRIVY}" = true ]; then
    echo "ERROR: trivy not installed and --require-trivy set. Aborting."
    exit 1
else
    echo "  WARNING: trivy not found; skipping CVE scan gate (pass --require-trivy to enforce)."
fi

if [ "${SKIP_PUSH}" = true ]; then
    echo -e "\n--skip-push set: Local build and verification complete."
    exit 0
fi

# 4. Authenticate & Push to Quay.io (never hardcode QUAY_TOKEN)
echo -e "\n[3/4] Authenticating & Pushing 7 Images to ${QUAY_REGISTRY}..."
if [ -n "${QUAY_TOKEN:-}" ]; then
    echo "${QUAY_TOKEN}" | podman login -u "${QUAY_USER}" --password-stdin quay.io
else
    podman login --get-login quay.io >/dev/null 2>&1 || {
        echo "ERROR: Not logged into quay.io and QUAY_TOKEN is unset."
        exit 1
    }
fi

for img in "${IMAGES[@]}"; do
    src="localhost/${img}:${VERSION_TAG}"
    podman tag "${src}" "${QUAY_REGISTRY}/${img}:${VERSION_TAG}"
    podman tag "${src}" "${QUAY_REGISTRY}/${img}:latest"
    podman push "${QUAY_REGISTRY}/${img}:${VERSION_TAG}"
    podman push "${QUAY_REGISTRY}/${img}:latest"
    echo "  Pushed ${QUAY_REGISTRY}/${img}:{${VERSION_TAG},latest}"
done

# 5. Optional Carrier Bundle for Airgap Transfer (matches pull_and_extract_from_quay.sh)
if [ "${WITH_CARRIER}" = true ]; then
    echo -e "\n[4/4] Building & Pushing Airgap Carrier Bundle (${QUAY_REGISTRY}/deepagent-offline-bundle)..."
    WORK_DIR="$(mktemp -d)"
    trap 'rm -rf "${WORK_DIR}"' EXIT
    PKG_DIR="${WORK_DIR}/deepagent-offline-carrier-bundle-${VERSION_TAG}"
    mkdir -p "${PKG_DIR}"

    podman save -m \
        "${QUAY_REGISTRY}/deepagent-core:latest" \
        "${QUAY_REGISTRY}/deepagent-ansible-mcp:latest" \
        "${QUAY_REGISTRY}/deepagent-sop-mcp:latest" \
        "${QUAY_REGISTRY}/deepagent-hitl-db:latest" \
        "${QUAY_REGISTRY}/deepagent-mock-aap:latest" \
        "${QUAY_REGISTRY}/deepagent-hitl-web:latest" \
        "${QUAY_REGISTRY}/deepagent-proxy:latest" \
        | gzip -c > "${PKG_DIR}/deepagent_images.tar.gz"

    cp "${REPO_ROOT}/offline_install.sh" "${PKG_DIR}/"
    cp "${REPO_ROOT}/setup_deepagent_systemd.sh" "${PKG_DIR}/"
    cp "${REPO_ROOT}/setup_deepagent_backup_timer.sh" "${PKG_DIR}/"
    cp "${REPO_ROOT}/backup_deepagent_all.sh" "${PKG_DIR}/"
    cp "${REPO_ROOT}/manage_fleet_config.sh" "${PKG_DIR}/"
    mkdir -p "${PKG_DIR}/scripts"
    cp "${SCRIPT_DIR}/sync_agents.py" "${SCRIPT_DIR}/run_release_gates.py" "${SCRIPT_DIR}/dump_release_diagnostics.sh" "${PKG_DIR}/scripts/"
    cp "${SYSTEM_DIR}/docker-compose.production.yml" "${PKG_DIR}/"
    cp -r "${REPO_ROOT}/config" "${PKG_DIR}/"
    cp -r "${SYSTEM_DIR}/skills" "${PKG_DIR}/"

    tar -czf "${WORK_DIR}/deepagent-offline-carrier-bundle.tar.gz" -C "${WORK_DIR}" "deepagent-offline-carrier-bundle-${VERSION_TAG}"
    cat << 'EOF' > "${WORK_DIR}/Containerfile"
FROM docker.io/alpine:latest
RUN mkdir -p /bundle
COPY deepagent-offline-carrier-bundle.tar.gz /bundle/deepagent-offline-carrier-bundle.tar.gz
EOF
    podman build -t "${QUAY_REGISTRY}/deepagent-offline-bundle:${VERSION_TAG}" -f "${WORK_DIR}/Containerfile" "${WORK_DIR}"
    podman tag "${QUAY_REGISTRY}/deepagent-offline-bundle:${VERSION_TAG}" "${QUAY_REGISTRY}/deepagent-offline-bundle:latest"
    podman push "${QUAY_REGISTRY}/deepagent-offline-bundle:${VERSION_TAG}"
    podman push "${QUAY_REGISTRY}/deepagent-offline-bundle:latest"
    echo "  Carrier bundle pushed: ${QUAY_REGISTRY}/deepagent-offline-bundle:{${VERSION_TAG},latest}"
fi

echo "================================================================================"
echo " Release Complete: ${VERSION_TAG}"
echo "================================================================================"
