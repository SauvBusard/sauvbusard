#!/usr/bin/env bash
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
web="$(cd "$here/.." && pwd)"
root="$(cd "$web/.." && pwd)"
api="${CSP_API_ORIGIN:-https://api.csp.test}"
port="${CSP_PORT:-18080}"
name="csp-caddy-$$"

[[ -d "$root/qa/node_modules/@playwright" ]] || (cd "$root/qa" && pnpm install --frozen-lockfile)
ln -sfn ../../qa/node_modules "$here/node_modules"

cd "$web"
VITE_BASE=/ VITE_API_URL="$api/api/v1" VITE_SNAPSHOT_URL="$api/snapshot/" pnpm build
if [[ -n "${CSP_JPEGLI_DIR:-}" ]]; then
  rm -rf dist/jpegli
  cp -r "$CSP_JPEGLI_DIR" dist/jpegli
fi
[[ -f dist/jpegli/jpegli.wasm ]] || { echo "dist/jpegli/jpegli.wasm missing: set CSP_JPEGLI_DIR to the jpegli build output" >&2; exit 1; }

docker run -d --rm --name "$name" -p "127.0.0.1:$port:8080" \
  -e PUBLIC_API_URL="$api" -e PUBLIC_SNAPSHOT_URL="$api" \
  -v "$root/deploy/web/Caddyfile:/etc/caddy/Caddyfile:ro" -v "$web/dist:/srv:ro" caddy:2-alpine >/dev/null
trap 'docker rm -f "$name" >/dev/null 2>&1 || true' EXIT
until curl -fsS "http://127.0.0.1:$port/healthz" >/dev/null 2>&1; do sleep 0.5; done

cd "$here"
CSP_SITE_URL="http://127.0.0.1:$port" CSP_API_ORIGIN="$api" "$root/qa/node_modules/.bin/playwright" test -c csp.config.ts "$@"
