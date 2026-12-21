#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
QA="$ROOT/qa"
API_PORT=8787
WEB_APP_PORT=8788
WEB_PORT=8789
API_URL="http://127.0.0.1:$API_PORT"

only=""
scenario=""
allow_missing=()

usage() {
  echo "usage: qa/run.sh [--only app|web-app|web] [--scenario <regex>] [--allow-missing-tests]"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --only) only="${2:?--only needs a value}"; shift 2 ;;
    --scenario) scenario="${2:?--scenario needs a value}"; shift 2 ;;
    --allow-missing-tests) allow_missing=(--allow-missing-tests); shift ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done

case "$only" in
  ""|app|web-app|web) ;;
  *) usage >&2; exit 2 ;;
esac

targets=(app web-app web)
[[ -n "$only" ]] && targets=("$only")

node "$QA/coverage.mjs" "${allow_missing[@]}"

run_id="$(date -u +%Y%m%d-%H%M%S)"
run_dir="$QA/artifacts/$run_id"
mkdir -p "$run_dir"
ln -sfn "$run_id" "$QA/artifacts/latest"
tmp="$(mktemp -d)"
pids=()

stop_pid() {
  local pid="$1"
  kill "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
}

server_pid=""
stop_server() {
  if [[ -n "$server_pid" ]]; then
    stop_pid "$server_pid"
    server_pid=""
  fi
}

# shellcheck disable=SC2329
cleanup() {
  stop_server
  local pid
  for pid in "${pids[@]}"; do
    stop_pid "$pid"
  done
  rm -rf "$tmp"
}
trap 'exit 130' INT TERM
trap cleanup EXIT

if curl -fsS "$API_URL/api/v1/health" >/dev/null 2>&1; then
  echo "port $API_PORT already serves an API; stop it first" >&2
  exit 1
fi

if [[ ! -d "$QA/node_modules" ]]; then
  pnpm -C "$QA" install --frozen-lockfile
fi

export CARGO_BUILD_JOBS="${CARGO_BUILD_JOBS:-2}"
cargo build --release --manifest-path "$ROOT/server/Cargo.toml"
server_bin="${CARGO_TARGET_DIR:-$ROOT/server/target}/release/sauvbusard-server"

mkdir -p "$ROOT/app/assets/qa"
cp "$QA"/seed/images/*.jpg "$ROOT/app/assets/qa/"

server_env() {
  local dir="$1"
  export DATABASE_URL="sqlite://$dir/busard.db?mode=rwc"
  export BIND_ADDR="127.0.0.1:$API_PORT"
  export JWT_SECRET="qa-only-fake-jwt-secret-0123456789abcdef"
  export PHOTO_STORE=fs
  export PHOTO_DIR="$dir/photos"
  export SNAPSHOT_DIR="$dir/snapshot"
  export SNAPSHOT_SALT="qa-only-fake-salt"
  export ACCESS_TOKEN_TTL_S=5
  export PRIVACY_CONTACT_EMAIL=privacy@example.test
  export CORS_ORIGINS="http://127.0.0.1:$WEB_APP_PORT,http://127.0.0.1:$WEB_PORT"
  export RUST_LOG="${RUST_LOG:-info}"
}

fresh_server() {
  local name="$1"
  stop_server
  local dir="$tmp/db-$name"
  rm -rf "$dir"
  mkdir -p "$dir"
  server_env "$dir"
  "$server_bin" migrate >>"$run_dir/server.log" 2>&1
  "$server_bin" seed "$QA/seed/dataset.json" >>"$run_dir/server.log" 2>&1
  "$server_bin" serve >>"$run_dir/server.log" 2>&1 &
  server_pid=$!
  for _ in $(seq 1 60); do
    if curl -fsS "$API_URL/api/v1/health" >/dev/null 2>&1; then
      return 0
    fi
    if ! kill -0 "$server_pid" 2>/dev/null; then
      echo "server exited, see $run_dir/server.log" >&2
      return 1
    fi
    sleep 0.5
  done
  echo "server did not become healthy" >&2
  return 1
}

serve_static() {
  local dir="$1" port="$2"
  node "$QA/static-server.mjs" "$dir" "$port" >>"$run_dir/static.log" 2>&1 &
  pids+=("$!")
  for _ in $(seq 1 40); do
    if curl -fsS "http://127.0.0.1:$port/" >/dev/null 2>&1; then
      return 0
    fi
    sleep 0.25
  done
  echo "static server on $port did not start" >&2
  return 1
}

dart_defines=(
  --dart-define=BUSARD_FAKE_DEVICE=true
  --dart-define=BUSARD_QA=true
  --dart-define="BUSARD_API_URL=$API_URL"
  --dart-define="QA_ARTIFACTS_DIR=$run_dir"
)

playwright_run() {
  local project="$1"
  local grep_args=()
  [[ -n "$scenario" ]] && grep_args=(--grep "$scenario")
  QA_RUN_DIR="$run_dir" \
    QA_PW_JSON="$run_dir/$project/playwright.json" \
    QA_API_URL="$API_URL" \
    QA_SEED_DIR="$QA/seed" \
    QA_WEB_APP_URL="http://127.0.0.1:$WEB_APP_PORT" \
    QA_WEB_URL="http://127.0.0.1:$WEB_PORT" \
    pnpm -C "$QA" exec playwright test --project="$project" --pass-with-no-tests "${grep_args[@]}"
}

target_app() {
  fresh_server app
  [[ -x "$ROOT/app/tool/gen.sh" ]] && "$ROOT/app/tool/gen.sh"
  local name_args=()
  [[ -n "$scenario" ]] && name_args=(--name "$scenario")
  (
    cd "$ROOT/app"
    QA_ARTIFACTS_DIR="$run_dir" xvfb-run -a flutter test integration_test -d linux "${dart_defines[@]}" "${name_args[@]}"
  )
}

target_web_app() {
  [[ -x "$ROOT/app/tool/gen.sh" ]] && "$ROOT/app/tool/gen.sh"
  (cd "$ROOT/app" && flutter build web "${dart_defines[@]}")
  fresh_server web-app
  serve_static "$ROOT/app/build/web" "$WEB_APP_PORT"
  playwright_run web-app
}

target_web() {
  fresh_server web
  (
    server_env "$tmp/db-web"
    "$server_bin" snapshot --out "$tmp/snapshot"
  ) >>"$run_dir/server.log" 2>&1
  pnpm -C "$ROOT/web" install --frozen-lockfile
  VITE_SNAPSHOT_URL=/snapshot pnpm -C "$ROOT/web" build
  rm -rf "$tmp/web-dist"
  cp -r "$ROOT/web/dist" "$tmp/web-dist"
  cp -r "$tmp/snapshot" "$tmp/web-dist/snapshot"
  serve_static "$tmp/web-dist" "$WEB_PORT"
  playwright_run web
}

ran=()
for target in "${targets[@]}"; do
  mkdir -p "$run_dir/$target"
  echo "== $target =="
  code=0
  case "$target" in
    app) target_app || code=$? ;;
    web-app) target_web_app || code=$? ;;
    web) target_web || code=$? ;;
  esac
  stop_server
  if [[ -n "$scenario" && ! -f "$run_dir/$target/steps.jsonl" && "$code" -eq 0 ]]; then
    echo "no step matched in $target for scenario $scenario"
    continue
  fi
  echo "$code" >"$run_dir/$target/exit_code"
  ran+=("$target")
done

if [[ ${#ran[@]} -eq 0 ]]; then
  echo "nothing ran" >&2
  exit 1
fi

targets_csv="$(IFS=,; echo "${ran[*]}")"
status=0
node "$QA/report.mjs" "$run_dir" "--targets=$targets_csv" || status=$?
echo "report: $run_dir/report.md"
exit "$status"
