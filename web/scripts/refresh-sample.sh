#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
(cd "$root/server" && SQLX_OFFLINE=true CARGO_BUILD_JOBS=2 cargo build)
bin="$root/server/target/debug/sauvbusard-server"
export DATABASE_URL="sqlite://$tmp/db.sqlite?mode=rwc"
export JWT_SECRET="sample-snapshot-jwt-secret-0123456789"
export SNAPSHOT_SALT="sample-snapshot-salt"
export PHOTO_DIR="$tmp/photos"
export MEDIA_UPLOAD_DIR="$tmp/uploads"
export ACCOUNT_SECRETS_KEY="cWEtb25seS1mYWtlLWFjY291bnQta2V5LTAxMjM0NTY="
"$bin" migrate
"$bin" seed "$root/qa/seed/dataset.json"
"$bin" snapshot --out "$tmp/out"
rm -rf "$root/web/fixtures/sample-snapshot"
mkdir -p "$root/web/fixtures/sample-snapshot"
cp "$tmp/out"/* "$root/web/fixtures/sample-snapshot/"
