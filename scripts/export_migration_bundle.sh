#!/usr/bin/env bash
# ==============================================================================
# Script: export_migration_bundle.sh
# Purpose: Full disaster-recovery export of DeepAgent:
#          1. PostgreSQL DB dump ('hitl')
#          2. Container image commits of all 7 microservices
#          3. Codebase, configs, prompts & .env
# ==============================================================================
set -euo pipefail

BOLD='\033[1m'
GREEN='\033[0;32m'
CYAN='\033[0;36m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

BUNDLE_DIR="${HOME}/migration_bundle"
mkdir -p "${BUNDLE_DIR}/images" "${BUNDLE_DIR}/db" "${BUNDLE_DIR}/code"

echo -e "${CYAN}${BOLD}==============================================================================${NC}"
echo -e "${CYAN}${BOLD} 🚀 DEEPAGENT LIVE MIGRATION BUNDLE EXPORTER                                  ${NC}"
echo -e "${CYAN}${BOLD} Destination: ${BUNDLE_DIR}                                                   ${NC}"
echo -e "${CYAN}${BOLD}==============================================================================${NC}"

# 1. DATABASE DUMP
echo -e "\n${BOLD}[1/3] Dumping PostgreSQL Database ('hitl')...${NC}"
podman exec -e PGPASSWORD=secret456 deepagent-hitl-db pg_dump -h 127.0.0.1 -p 5432 -U hermes -d hitl | gzip > "${BUNDLE_DIR}/db/hitl_dump.sql.gz"
echo -e "${GREEN}✓ Database dump saved:${NC} $(du -h "${BUNDLE_DIR}/db/hitl_dump.sql.gz" | cut -f1)"

# 2. COMMIT & EXPORT RUNNING CONTAINERS
echo -e "\n${BOLD}[2/3] Exporting 7 Microservice Container Images...${NC}"
podman save -o "${BUNDLE_DIR}/images/deepagent_images.tar" \
    quay.io/souffm0a/deepagent-hitl-db:latest \
    quay.io/souffm0a/deepagent-mock-aap:latest \
    localhost/deepagent-service:backup-pre_update_20261013_141842 \
    localhost/deepagent-proxy:backup-pre_update_20261013_141842 \
    localhost/deepagent-webui:backup-pre_update_20261013_141842 \
    localhost/deepagent-ansible-mcp:backup-pre_update_20261013_141842 \
    localhost/deepagent-sop-mcp:backup-pre_update_20261013_141842
echo -e "${GREEN}✓ Container images archive created:${NC} $(du -h "${BUNDLE_DIR}/images/deepagent_images.tar" | cut -f1)"

# 3. CODEBASE ARCHIVE
echo -e "\n${BOLD}[3/3] Archiving Codebase & Configurations...${NC}"
tar --exclude='.git/objects' \
    --exclude='.hermes' \
    --exclude='backups' \
    --exclude='*.tar' \
    --exclude='*.tar.gz' \
    --exclude='__pycache__' \
    -czf "${BUNDLE_DIR}/code/agent2_codebase.tar.gz" -C "${HOME}" agent2
echo -e "${GREEN}✓ Codebase archive created:${NC} $(du -h "${BUNDLE_DIR}/code/agent2_codebase.tar.gz" | cut -f1)"

echo -e "\n${CYAN}${BOLD}==============================================================================${NC}"
echo -e "${GREEN}${BOLD}🎉 MIGRATION BUNDLE CREATED SUCCESSFULLY!${NC}"
echo -e "${CYAN}${BOLD}==============================================================================${NC}"
ls -lh "${BUNDLE_DIR}/db" "${BUNDLE_DIR}/images" "${BUNDLE_DIR}/code"
