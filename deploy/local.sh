#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
env_file=deploy/.env.local
if [[ ! -f "$env_file" ]]; then
  {
    echo "PRIVACY_CONTACT_EMAIL=privacy@example.test"
    echo "SERVICE_HEX_64_GARAGERPC=$(openssl rand -hex 32)"
    echo "SERVICE_PASSWORD_S3KEY=$(openssl rand -hex 16)"
    echo "SERVICE_PASSWORD_64_S3SECRET=$(openssl rand -hex 32)"
    echo "SERVICE_PASSWORD_64_JWT=$(openssl rand -hex 32)"
    echo "SERVICE_REALBASE64_32_ACCOUNTSECRETS=$(openssl rand -base64 32)"
    echo "SERVICE_PASSWORD_64_SNAPSHOTSALT=$(openssl rand -hex 32)"
  } > "$env_file"
fi
exec docker compose -p "${COMPOSE_PROJECT_NAME:-sauvbusard-local}" --env-file "$env_file" -f docker-compose.yml -f deploy/compose.local.yml "$@"
