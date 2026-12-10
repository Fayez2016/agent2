#!/usr/bin/env bash
# ==============================================================================
#  Pull Offline Carrier Bundle from Quay & Extract
# ==============================================================================
#  Usage:
#    ./pull_and_extract_from_quay.sh [--dest-dir /target] [--tag latest] [--insecure]
# ==============================================================================

set -euo pipefail

QUAY_USER="${QUAY_USER:-souffm0a}"
TAG="${TAG:-latest}"
DEST_DIR="$(pwd)/offline_extracted"
TLS_FLAG=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --dest-dir) DEST_DIR="$2"; shift 2 ;;
        --tag) TAG="$2"; shift 2 ;;
        --quay-user) QUAY_USER="$2"; shift 2 ;;
        --insecure) TLS_FLAG="--tls-verify=false"; shift ;;
        -h|--help)
            echo "Usage: $0 [--dest-dir <dir>] [--tag <tag>] [--quay-user <user>] [--insecure]"
            exit 0
            ;;
        *) DEST_DIR="$1"; shift ;;
    esac
done

REGISTRY="quay.io/${QUAY_USER}/deepagent-offline-bundle:${TAG}"

echo "================================================================================"
echo " PULLING AIRGAP CARRIER BUNDLE FROM QUAY REGISTRY"
echo " Image Source : ${REGISTRY}"
echo " Target Dir   : ${DEST_DIR}"
echo "================================================================================"

mkdir -p "${DEST_DIR}"

echo -e "\nPulling carrier bundle container from Quay.io ..."
podman pull ${TLS_FLAG} "${REGISTRY}"

echo -e "\nExtracting carrier tarball from OCI image layer ..."
CONTAINER_ID=$(podman create "${REGISTRY}")
podman cp "${CONTAINER_ID}:/bundle/deepagent-offline-carrier-bundle.tar.gz" "${DEST_DIR}/deepagent-offline-carrier-bundle.tar.gz"
podman rm -f "${CONTAINER_ID}" >/dev/null

echo -e "\nUnpacking airgap release package ..."
tar -xzf "${DEST_DIR}/deepagent-offline-carrier-bundle.tar.gz" -C "${DEST_DIR}"

echo "================================================================================"
echo " CARRIER BUNDLE READY FOR AIRGAP PROMOTION!"
echo " Extracted Location: ${DEST_DIR}"
echo " Run Installer     : cd ${DEST_DIR}/deepagent-offline-carrier-bundle-* && ./offline_install.sh"
echo "================================================================================"
