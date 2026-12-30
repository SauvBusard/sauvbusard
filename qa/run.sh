#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
QA="$ROOT/qa"
free_port() {
  node -e 'const s=require("net").createServer().listen(0,"127.0.0.1",()=>{console.log(s.address().port);s.close()})'
}
API_PORT="${QA_API_PORT:-$(free_port)}"
GEO_PORT="${QA_GEO_PORT:-$(free_port)}"
WEB_PORT="${QA_WEB_PORT:-$(free_port)}"
WEB_APP_PORT="${QA_WEB_APP_PORT:-$(free_port)}"
API_URL="http://127.0.0.1:$API_PORT"
profile="${QA_SERVER_PROFILE:-release}"
export TZ="${QA_TZ:-Europe/Paris}"

only=""
scenario=""
file_filter="${QA_FILE:-}"
shard="${QA_SHARD:-}"
allow_missing=()

usage() {
  echo "usage: qa/run.sh [--only app|web|web-mock|web-app] [--scenario <regex>] [--file <name>] [--shard i/N] [--allow-missing-tests]"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --only) only="${2:?--only needs a value}"; shift 2 ;;
    --scenario) scenario="${2:?--scenario needs a value}"; shift 2 ;;
    --file) file_filter="${2:?--file needs a value}"; shift 2 ;;
    --shard) shard="${2:?--shard needs a value}"; shift 2 ;;
    --allow-missing-tests) allow_missing=(--allow-missing-tests); shift ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done

case "$only" in
  ""|app|web|web-mock|web-app) ;;
  *) usage >&2; exit 2 ;;
esac

targets=(app web)
[[ -n "$only" ]] && targets=("$only")

if [[ -z "${QA_SKIP_COVERAGE:-}" ]]; then
  coverage_scope=()
  [[ "$only" == web || "$only" == web-mock || "$only" == web-app ]] && coverage_scope=(--only web)
  node "$QA/coverage.mjs" "${coverage_scope[@]}" "${allow_missing[@]}"
fi

run_id="${QA_RUN_ID:-$(date -u +%Y%m%d-%H%M%S)}"
run_dir="$QA/artifacts/$run_id"
mkdir -p "$run_dir"
ln -sfn "$run_id" "$QA/artifacts/latest"
tmp="$(mktemp -d)"
pids=()
spec_shard() {
  stat -c '%s %n' "$ROOT"/web/e2e/*.spec.ts | sort -k1,1nr -k2 |
    awk -v n="${shard#*/}" -v want="$1" '{ best = 1; for (i = 2; i <= n; i++) if (load[i] < load[best]) best = i; load[best] += $1; if ($2 == want) { print best; exit } }'
}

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
if [[ -n "${QA_SERVER_BIN:-}" ]]; then
  server_bin="$QA_SERVER_BIN"
else
  profile_flag=()
  [[ "$profile" == "release" ]] && profile_flag=(--release)
  cargo build "${profile_flag[@]}" --manifest-path "$ROOT/server/Cargo.toml"
  server_bin="${CARGO_TARGET_DIR:-$ROOT/server/target}/$profile/sauvbusard-server"
fi

seed_dir="$tmp/seed"
node "$QA/seed/build.mjs" --now "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --out "$seed_dir" >/dev/null
cp "$QA/seed/expected.json" "$seed_dir/"
ln -s "$QA/seed/images" "$seed_dir/images"
ln -s "$QA/fixtures" "$tmp/fixtures"

mkdir -p "$ROOT/app/assets/qa"
cp "$QA"/seed/images/*.jpg "$ROOT/app/assets/qa/"

server_env() {
  local dir="$1"
  export DATABASE_URL="sqlite://$dir/busard.db?mode=rwc"
  export BIND_ADDR="127.0.0.1:$API_PORT"
  export JWT_SECRET="qa-only-fake-jwt-secret-0123456789abcdef"
  export PHOTO_STORE=fs
  export PHOTO_DIR="$dir/photos"
  export MEDIA_UPLOAD_DIR="$dir/uploads"
  export SNAPSHOT_DIR="$dir/snapshot"
  export SNAPSHOT_SALT="qa-only-fake-salt"
  export ACCOUNT_SECRETS_KEY="cWEtb25seS1mYWtlLWFjY291bnQta2V5LTAxMjM0NTY="
  export ACCESS_TOKEN_TTL_S=5
  export AUTH_RATE_LIMIT_PER_MIN=1000
  export PRIVACY_CONTACT_EMAIL=privacy@example.test
  export SUPPORT_CONTACT=support@example.test
  export CORS_ORIGINS="http://127.0.0.1:$WEB_PORT,http://127.0.0.1:$WEB_APP_PORT"
  export GEO_API_URL="http://127.0.0.1:$GEO_PORT"
  export RUST_LOG="${RUST_LOG:-info,tower_http::trace::on_response=debug}"
}

fresh_server() {
  local name="$1"
  stop_server
  local dir="$tmp/db-$name"
  rm -rf "$dir"
  mkdir -p "$dir"
  server_env "$dir"
  "$server_bin" migrate >>"$run_dir/server.log" 2>&1
  "$server_bin" seed "$seed_dir/dataset.json" >>"$run_dir/server.log" 2>&1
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
  shift 2
  node "$QA/static-server.mjs" "$dir" "$port" "$@" >>"$run_dir/static.log" 2>&1 &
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

merge_playwright_json() {
  local part="$1" merged="$2"
  node -e '
    const fs = require("fs");
    const [part, merged] = process.argv.slice(1);
    if (!fs.existsSync(part)) process.exit(0);
    const p = JSON.parse(fs.readFileSync(part, "utf8"));
    const m = fs.existsSync(merged) ? JSON.parse(fs.readFileSync(merged, "utf8")) : { suites: [] };
    m.suites.push(...(p.suites ?? []));
    fs.writeFileSync(merged, JSON.stringify(m));
    fs.rmSync(part);
  ' "$part" "$merged"
}

playwright_run() {
  local project="$1" tag="$2" status=0
  local out="${project%-*}"
  [[ "$project" == web-app ]] && out=web-app
  mkdir -p "$run_dir/$out"
  local grep_args=()
  [[ -n "$scenario" ]] && grep_args=(--grep "$scenario")
  local spec name part
  for spec in "$ROOT"/web/e2e/*.spec.ts; do
    grep -qE "$tag" "$spec" || continue
    if [[ -n "$scenario" ]] && ! grep -qE "$scenario" "$spec"; then continue; fi
    if [[ -n "$shard" && "$(spec_shard "$spec")" != "${shard%/*}" ]]; then continue; fi
    name="$(basename "$spec" .spec.ts)"
    part="$run_dir/$out/part-$project-$name.json"
    QA_RUN_DIR="$run_dir" \
      QA_PW_JSON="$part" \
      QA_API_URL="$API_URL" \
      QA_SEED_DIR="$seed_dir" \
      QA_PHOTO_DIR="${PHOTO_DIR:-}" \
      QA_WEB_URL="http://127.0.0.1:$WEB_PORT" \
      QA_WEB_APP_URL="http://127.0.0.1:$WEB_APP_PORT" \
      pnpm -C "$QA" exec playwright test "$spec" --project="$project" --pass-with-no-tests "${grep_args[@]}" || status=$?
    merge_playwright_json "$part" "$run_dir/$out/playwright.json"
  done
  return "$status"
}

app_shard() {
  local name="$1"
  local port dir home shard_dir pid_server="" pid_x="" status=0
  port="$(free_port)"
  dir="$tmp/db-app-$name"
  home="$tmp/home-$name"
  shard_dir="$run_dir/shards/$name"
  rm -rf "$dir" "$home"
  mkdir -p "$dir" "$home/data" "$home/config" "$home/cache" "$home/tmp" "$shard_dir/app"
  # shellcheck disable=SC2064
  trap "kill \$pid_server \$pid_x 2>/dev/null || true" RETURN
  (
    API_PORT="$port"
    server_env "$dir"
    case "$name" in
      p25_video_quota*) export VIDEO_QUOTA_BYTES_PER_USER=6000000 ;;
    esac
    "$server_bin" migrate >>"$shard_dir/server.log" 2>&1
    "$server_bin" seed "$seed_dir/dataset.json" >>"$shard_dir/server.log" 2>&1
    exec "$server_bin" serve >>"$shard_dir/server.log" 2>&1
  ) &
  pid_server=$!
  local ready=""
  for _ in $(seq 1 80); do
    if curl -fsS "http://127.0.0.1:$port/api/v1/health" >/dev/null 2>&1; then ready=1; break; fi
    kill -0 "$pid_server" 2>/dev/null || break
    sleep 0.5
  done
  if [[ -z "$ready" ]]; then
    echo "[$name] server did not start, see $shard_dir/server.log" >&2
    echo 1 >"$tmp/status-$name"
    return 0
  fi
  local display_file="$tmp/display-$name"
  : >"$display_file"
  # Two Xvfb started together can pick the same display number: the loser exits, so retry.
  local attempt
  for attempt in 1 2 3 4 5; do
    : >"$display_file"
    Xvfb -displayfd 3 -screen 0 1280x1024x24 -nolisten tcp 3>"$display_file" >/dev/null 2>&1 &
    pid_x=$!
    for _ in $(seq 1 40); do
      [[ -s "$display_file" ]] && break
      kill -0 "$pid_x" 2>/dev/null || break
      sleep 0.25
    done
    [[ -s "$display_file" ]] && break
    kill "$pid_x" 2>/dev/null || true
  done
  if [[ ! -s "$display_file" ]]; then
    echo "[$name] Xvfb did not start" >&2
    echo 1 >"$tmp/status-$name"
    return 0
  fi
  cd "$ROOT/app"
  DISPLAY=":$(tr -d '[:space:]' <"$display_file")" \
    HOME="$home" XDG_DATA_HOME="$home/data" XDG_CONFIG_HOME="$home/config" XDG_CACHE_HOME="$home/cache" \
    TMPDIR="$home/tmp" \
    QA_SCENARIO_FILE="$name" \
    QA_API_URL="http://127.0.0.1:$port" \
    QA_ARTIFACTS_DIR="$shard_dir" \
    QA_DONE_FILE="$shard_dir/done.json" \
    timeout "${QA_SHARD_TIMEOUT:-900}" "$bundle/sauvbusard" >"$shard_dir/app.log" 2>&1 || status=$?
  if [[ ! -f "$shard_dir/done.json" && "$status" -eq 0 ]]; then status=1; fi
  echo "$status" >"$tmp/status-$name"
  echo "[$name] exit $status"
}

target_app() {
  [[ -x "$ROOT/app/tool/gen.sh" ]] && { [[ -n "${QA_SKIP_GEN:-}" ]] || "$ROOT/app/tool/gen.sh"; }
  "$QA/media/generate.sh" "$ROOT/app/assets/qa" "$QA/media/generated"
  local mesa=/usr/share/glvnd/egl_vendor.d/50_mesa.json
  if [[ -z "${__EGL_VENDOR_LIBRARY_FILENAMES:-}" && -f "$mesa" ]]; then
    export __EGL_VENDOR_LIBRARY_FILENAMES="$mesa"
  fi
  local files=() file
  for file in "$ROOT"/app/integration_test/p*_test.dart; do
    if [[ -n "$scenario" ]] && ! grep -qE "$scenario" "$file"; then continue; fi
    if [[ -n "$file_filter" && ! "$(basename "$file")" =~ ^($file_filter) ]]; then continue; fi
    files+=("$(basename "$file" _test.dart)")
  done
  [[ ${#files[@]} -gt 0 ]] || return 0
  bundle="$ROOT/app/build/linux/x64/debug/bundle"
  if [[ -z "${QA_SKIP_BUILD:-}" ]]; then
    (
      cd "$ROOT/app"
      flutter build linux --debug --target integration_test/all_test.dart \
        --dart-define=BUSARD_FAKE_DEVICE=true --dart-define=BUSARD_QA=true
    )
  fi
  [[ -z "${QA_BUILD_ONLY:-}" ]] || exit 0
  local jobs="${QA_JOBS:-4}"
  [[ ${#files[@]} -lt "$jobs" ]] && jobs=${#files[@]}
  export ROOT QA tmp run_dir seed_dir server_bin bundle WEB_PORT RUST_LOG
  export -f app_shard server_env free_port
  mkdir -p "$run_dir/shards" "$run_dir/app"
  local name
  for name in "${files[@]}"; do
    while (( $(jobs -rp | wc -l) >= jobs )); do wait -n || true; done
    app_shard "$name" &
  done
  wait
  local status=0
  for name in "${files[@]}"; do
    [[ "$(cat "$tmp/status-$name" 2>/dev/null || echo 1)" -eq 0 ]] || status=1
    cat "$run_dir/shards/$name/app/steps.jsonl" >>"$run_dir/app/steps.jsonl" 2>/dev/null || true
    cp -n "$run_dir/shards/$name/app/"*.png "$run_dir/app/" 2>/dev/null || true
    cat "$run_dir/shards/$name/server.log" >>"$run_dir/server.log" 2>/dev/null || true
  done
  return "$status"
}

build_web() {
  local snapshot="$1" api_url="$2"
  if [[ -n "${QA_WEB_DIST:-}" ]]; then
    rm -rf "$tmp/web-dist"
    cp -r "$QA_WEB_DIST" "$tmp/web-dist"
    return 0
  fi
  pnpm -C "$ROOT/web" install --frozen-lockfile
  if [[ ! -f "$ROOT/web/public/jpegli/jpegli.wasm" ]]; then
    "$ROOT/web/wasm/jpegli/docker-build.sh"
  fi
  VITE_QA=true VITE_API_URL="$api_url" VITE_SNAPSHOT_URL="$snapshot" pnpm -C "$ROOT/web" build
  rm -rf "$tmp/web-dist"
  cp -r "$ROOT/web/dist" "$tmp/web-dist"
}

chrome_available() {
  [[ -x /opt/google/chrome/chrome ]] || command -v google-chrome >/dev/null 2>&1
}

docker_available() {
  command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1
}

csp_stage() {
  [[ -z "$scenario" ]] || return 0
  [[ -z "$shard" || "$shard" == 1/* ]] || return 0
  if [[ "${QA_SKIP_CSP:-0}" == 1 ]]; then
    echo "QA_SKIP_CSP=1 : vérification CSP ignorée" >&2
    return 0
  fi
  if ! docker_available; then
    echo "Docker absent ou arrêté : vérification CSP ignorée (web/scripts/csp-check.sh)" >&2
    return 0
  fi
  echo "== csp =="
  local jpegli="$ROOT/web/public/jpegli"
  [[ -d "$jpegli" || ! -d "${QA_WEB_DIST:-}/jpegli" ]] || jpegli="$QA_WEB_DIST/jpegli"
  CSP_JPEGLI_DIR="$jpegli" "$ROOT/web/scripts/csp-check.sh" 2>&1 | tee "$run_dir/web/csp.log"
  return "${PIPESTATUS[0]}"
}

start_fake_geo() {
  node "$QA/fake-geo.mjs" "$GEO_PORT" >>"$run_dir/geo.log" 2>&1 &
  pids+=("$!")
  for _ in $(seq 1 40); do
    if curl -fsS "http://127.0.0.1:$GEO_PORT/communes?nom=nancy" >/dev/null 2>&1; then
      return 0
    fi
    sleep 0.25
  done
  echo "fake geo service on $GEO_PORT did not start" >&2
  return 1
}

target_web() {
  start_fake_geo
  fresh_server web
  mkdir -p "$tmp/db-web/snapshot"
  if [[ -n "${QA_SNAPSHOT_DIR:-}" ]]; then
    cp -r "$QA_SNAPSHOT_DIR"/. "$tmp/db-web/snapshot/"
  else
    (
      server_env "$tmp/db-web"
      "$server_bin" snapshot --out "$tmp/db-web/snapshot"
    ) >>"$run_dir/server.log" 2>&1
  fi
  build_web "$API_URL/snapshot/" "$API_URL/api/v1"
  serve_static "$tmp/web-dist" "$WEB_PORT"
  local status=0
  playwright_run web '@web([^-]|$)' || status=$?
  playwright_run web-mock '@web-mock' || status=$?
  csp_stage || status=$?
  if chrome_available; then
    playwright_run web-chrome '@web-chrome' || status=$?
  else
    echo "Google Chrome absent : projet web-chrome ignoré (P41 étapes 6 à 8)" >&2
  fi
  return "$status"
}

target_web_mock() {
  build_web /snapshot/ /api/v1
  serve_static "$tmp/web-dist" "$WEB_PORT"
  playwright_run web-mock '@web-mock'
}

build_web_app() {
  if [[ -n "${QA_WEB_APP_DIST:-}" ]]; then
    rm -rf "$tmp/web-app-dist"
    cp -r "$QA_WEB_APP_DIST" "$tmp/web-app-dist"
    return 0
  fi
  (
    cd "$ROOT/app"
    tool/build_web.sh --base-href / --dart-define=BUSARD_QA=true --dart-define="BUSARD_API_URL=$API_URL"
  )
  rm -rf "$tmp/web-app-dist"
  cp -r "$ROOT/app/build/web" "$tmp/web-app-dist"
}

target_web_app() {
  start_fake_geo
  fresh_server web-app
  build_web_app
  PUBLIC_API_URL="$API_URL" serve_static "$tmp/web-app-dist" "$WEB_APP_PORT" --headers-from "$ROOT/deploy/app/Caddyfile"
  playwright_run web-app '@web-app'
}

ran=()
for target in "${targets[@]}"; do
  report_target="${target%-mock}"
  mkdir -p "$run_dir/$report_target"
  echo "== $target =="
  code=0
  case "$target" in
    app) target_app || code=$? ;;
    web) target_web || code=$? ;;
    web-mock) target_web_mock || code=$? ;;
    web-app) target_web_app || code=$? ;;
  esac
  stop_server
  if [[ ( -n "$scenario" || -n "$shard" ) && ! -f "$run_dir/$report_target/steps.jsonl" && "$code" -eq 0 ]]; then
    echo "no step matched in $target for scenario $scenario"
    continue
  fi
  echo "$code" >"$run_dir/$report_target/exit_code"
  ran+=("$report_target")
done

if [[ ${#ran[@]} -eq 0 ]]; then
  echo "nothing ran" >&2
  [[ -n "$shard" ]] && exit 0
  exit 1
fi

targets_csv="$(IFS=,; echo "${ran[*]}")"
status=0
node "$QA/report.mjs" "$run_dir" "--targets=$targets_csv" || status=$?
echo "report: $run_dir/report.md"
exit "$status"
