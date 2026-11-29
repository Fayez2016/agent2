#!/usr/bin/env bash
# ==============================================================================
# Fix: Remove Escaped Quote Bug in manage_fleet_config.sh (customize action)
# ==============================================================================
# Fixes rf"\g<1>\"{target_provider}\"" -> rf"\g<1>{target_provider}" so
# `./manage_fleet_config.sh customize` writes clean YAML values without literal
# backslashes. Safe, idempotent, with automatic backup & syntax verification.
# ==============================================================================
set -euo pipefail

TARGET="${1:-./manage_fleet_config.sh}"

if [ ! -f "${TARGET}" ]; then
    echo "ERROR: ${TARGET} not found. Run this script from your DeepAgent directory or pass its path."
    exit 1
fi

if ! grep -qE '\\\\\\"{target_(provider|model)}\\\\\\"' "${TARGET}"; then
    echo "OK: ${TARGET} is already patched (no escaped-quote bug found)."
    grep -n "re.sub.*model_" "${TARGET}" || true
    exit 0
fi

BACKUP="${TARGET}.bak.$(date +%Y%m%d_%H%M%S)"
cp -p "${TARGET}" "${BACKUP}"
echo "[1/3] Backup saved: ${BACKUP}"

sed -i 's/\\\\\\"{target_provider}\\\\\\"/{target_provider}/g; s/\\\\\\"{target_model}\\\\\\"/{target_model}/g' "${TARGET}"
echo "[2/3] Patched ${TARGET}"

if ! bash -n "${TARGET}"; then
    echo "ERROR: Syntax check failed! Restoring ${BACKUP}..."
    cp -p "${BACKUP}" "${TARGET}"
    exit 1
fi

if grep -qE '\\\\\\"{target_(provider|model)}\\\\\\"' "${TARGET}"; then
    echo "ERROR: Pattern still present! Restoring ${BACKUP}..."
    cp -p "${BACKUP}" "${TARGET}"
    exit 1
fi

echo "[3/3] Verified cleanly:"
grep -n "re.sub.*model_" "${TARGET}"
echo "DONE: manage_fleet_config.sh fixed safely (no container restart required)."
