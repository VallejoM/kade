#!/usr/bin/env bash
# Smoke test of the tenant routes through the gateway. Run by `just smoke` after `just up`.
set -euo pipefail

port="${KADE_SMOKE_PORT:-18080}"
base="http://127.0.0.1:${port}/tenants"
work=$(mktemp -d)
failures=0

kubectl port-forward -n kade-gateway svc/kade "${port}:80" >"$work/port-forward.log" 2>&1 &
pf=$!
trap 'kill "$pf" 2>/dev/null || true; rm -rf "$work"' EXIT
for _ in $(seq 30); do
  curl -s -o /dev/null "http://127.0.0.1:${port}/" && break
  sleep 1
done

key() {
  sed -n "s/^KADE_TENANT_KEY_$(tr 'a-z-' 'A-Z_' <<<"$1")=//p" .env | tail -1
}

# Usage: request <tenant> <key or ""> <method> <path> [body]. Prints the status code; the body is in $work/body.
request() {
  local args=(-s -o "$work/body" -w '%{http_code}' -X "$3" "${base}/$1/v1/$4" -H 'Content-Type: application/json')
  [ -n "$2" ] && args+=(-H "Authorization: Bearer $2")
  [ -n "${5:-}" ] && args+=(-d "$5")
  curl "${args[@]}"
}

check() {
  local want=$1 got=$2 what=$3
  if [ "$got" = "$want" ]; then
    echo "ok   ${got} ${what}"
  else
    echo "FAIL ${got} ${what} (want ${want}): $(head -c 300 "$work/body")"
    failures=$((failures + 1))
  fi
}

chat() {
  printf '{"model":"%s","max_tokens":%s,"stream":%s,"messages":[{"role":"user","content":"%s"}]}' "$1" "$2" "$3" "$4"
}

tenants=$(sed -n 's/^  name: //p' tenants/*.yaml)
shop=$(key shop)
sre=$(key sre)

for t in $tenants; do
  check 200 "$(request "$t" "$(key "$t")" POST chat/completions "$(chat kade-default 8 false hello)")" "$t: chat completion"
done
# The placeholder workloads of load and sre call the gateway with their own keys every 30 seconds. The key
# reaches their pods through a Secret volume up to about a minute after `just tenant-keys`.
for t in load sre; do
  got=""
  for _ in $(seq 24); do
    got=$(kubectl logs -n "tenant-${t}" deployment/placeholder --since=2m 2>/dev/null | sed -n 's/.*status=//p' | tail -1)
    [ "$got" = 200 ] && break
    sleep 5
  done
  echo "${got:-no request}" >"$work/body"
  check 200 "${got:-none}" "${t}: placeholder workload through the gateway with its own key"
done
check 200 "$(request shop "$shop" GET models)" "shop: list models"
check 401 "$(request shop "" POST chat/completions "$(chat kade-default 8 false hello)")" "shop: no key"
check 401 "$(request shop "$sre" POST chat/completions "$(chat kade-default 8 false hello)")" "shop: sre's key"
check 403 "$(request shop "$shop" POST chat/completions "$(chat kade-judge 8 false hello)")" "shop: model not allowed"
check 404 "$(request shop "$shop" PUT chat/completions "$(chat kade-default 8 false hello)")" "shop: wrong method"
check 404 "$(curl -s -o "$work/body" -w '%{http_code}' -X POST "http://127.0.0.1:${port}/v1/chat/completions" \
  -H "Authorization: Bearer $shop" -d "$(chat kade-default 8 false hello)")" "no tenant prefix"

# The client does not ask for usage. The simulator sends it only when asked, so a usage chunk
# proves the gateway added stream_options.include_usage, which the token limit depends on.
check 200 "$(request shop "$shop" POST chat/completions "$(chat kade-default 8 true hello)")" "shop: streaming"
if grep -q '"prompt_tokens"' "$work/body"; then
  echo "ok   usage in the stream although the client did not ask for it"
else
  echo "FAIL no usage chunk in the stream: the token limit cannot count streamed requests"
  failures=$((failures + 1))
fi

# Exhaust shop's budget with streamed requests only. The request that crosses the limit completes,
# later ones get 429. The prompt stays below the simulator's context of 1024 tokens.
limit=$(sed -n 's/^    tokensPerMinute: //p' tenants/shop.yaml)
body=$(chat kade-default 8 true "$(printf 'word %.0s' $(seq 600))")
request shop "$shop" POST chat/completions "${body/\"stream\":true/\"stream\":false}" >/dev/null
per=$(sed -n 's/.*"total_tokens":\([0-9]*\).*/\1/p' "$work/body")
[ -n "$per" ] || { echo "FAIL no usage in a non-streamed response: $(head -c 300 "$work/body")"; exit 1; }
# Three times the limit, in case the bucket refills during the run.
max=$((3 * limit / per + 8))
sent=0 got=""
while [ "$sent" -lt "$max" ]; do
  seq 8 | xargs -P 8 -I{} curl -s -o /dev/null -w '%{http_code}\n' "${base}/shop/v1/chat/completions" \
    -H "Authorization: Bearer $shop" -H 'Content-Type: application/json' -d "$body" >"$work/codes"
  sent=$((sent + 8))
  if grep -q 429 "$work/codes"; then got=429; break; fi
  if grep -vq 200 "$work/codes"; then got=$(grep -v 200 "$work/codes" | head -1); break; fi
done
check 429 "${got:-200}" "shop: after ${sent} streamed requests of ${per} tokens against ${limit} per minute"
check 200 "$(request sre "$sre" POST chat/completions "$(chat kade-default 8 false hello)")" "sre: still served while shop is limited"

[ "$failures" -eq 0 ] || { echo "${failures} check(s) failed"; exit 1; }
echo "all checks passed"
