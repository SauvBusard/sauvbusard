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
"$bin" migrate
"$bin" seed "$root/qa/seed/dataset.json"
"$bin" snapshot --out "$tmp/out"
rm -rf "$root/web/public/sample-snapshot"
mkdir -p "$root/web/public/sample-snapshot"
cp "$tmp/out"/* "$root/web/public/sample-snapshot/"
