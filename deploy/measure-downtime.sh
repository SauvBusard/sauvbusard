#!/usr/bin/env bash
set -u
duration="${1:-300}"
site="${SITE_URL:-https://bird.bb-bbb.com/healthz}"
api="${API_URL:-https://api-bird.bb-bbb.com/api/v1/health}"

probe() {
  curl -s -o /dev/null --max-time 3 -w '%{http_code}' "$1" 2>/dev/null || true
}

declare -A state since down_total
for name in site api; do state[$name]=up; since[$name]=$SECONDS; down_total[$name]=0; done
printf '%-20s %-6s %-6s\n' time site api
end=$((SECONDS + duration))
while [ "$SECONDS" -lt "$end" ]; do
  tick=$SECONDS
  for name in site api; do
    url=$site; [ "$name" = api ] && url=$api
    code=$(probe "$url")
    case "$code" in 200) now=up ;; *) now=down; [ -n "$code" ] || code=000 ;; esac
    eval "code_$name=$code"
    if [ "$now" != "${state[$name]}" ]; then
      [ "$now" = up ] && down_total[$name]=$((down_total[$name] + SECONDS - since[$name]))
      state[$name]=$now; since[$name]=$SECONDS
    fi
  done
  printf '%-20s %-6s %-6s\n' "$(date -u +%H:%M:%S)" "$code_site" "$code_api"
  elapsed=$((SECONDS - tick))
  [ "$elapsed" -ge 1 ] || sleep $((1 - elapsed))
done
for name in site api; do
  [ "${state[$name]}" = down ] && down_total[$name]=$((down_total[$name] + SECONDS - since[$name]))
  printf 'outage %s: about %ss\n' "$name" "${down_total[$name]}"
done
