#!/usr/bin/env bash
# ==============================================================================
# Script: setup_ssh_key_on_target.sh
# Purpose: Authorizes the migration SSH key on the target WSL Ubuntu machine
# Run this script on the TARGET / TEMPORARY machine (172.31.86.70)
# ==============================================================================

set -euo pipefail

TARGET_USER=$(whoami)
SSH_DIR="${HOME}/.ssh"
AUTH_KEYS="${SSH_DIR}/authorized_keys"

# Public key generated from the source migration laptop
MIGRATION_PUB_KEY="ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIeLyVmHJ5IUtLbXXGw80cl6B2Cc8SNkjKIp4bb6mVaL deepagent-migration@DESKTOP-HQ6321V"

echo "=== Authorizing Migration SSH Key on ${TARGET_USER}@$(hostname) ==="

mkdir -p "${SSH_DIR}"
chmod 700 "${SSH_DIR}"
touch "${AUTH_KEYS}"
chmod 600 "${AUTH_KEYS}"

# Append public key if not already present
if grep -q "deepagent-migration" "${AUTH_KEYS}" 2>/dev/null; then
    echo "✓ Key is already authorized in ${AUTH_KEYS}."
else
    echo "${MIGRATION_PUB_KEY}" >> "${AUTH_KEYS}"
    echo "✓ Public key successfully added to ${AUTH_KEYS}."
fi

# Ensure OpenSSH server service is running
echo "Checking OpenSSH server..."
sudo service ssh restart 2>/dev/null || sudo systemctl restart ssh 2>/dev/null || true
echo "✓ SSH service restarted. Target is ready for connection!"
