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

# Writes the Authorization header for a key to a file and prints its path. Through a file, not
# curl's command line, so the key is not in the process list.
auth() {
  local f
  f=$(mktemp "$work/auth.XXXXXX")
  printf 'Authorization: Bearer %s\n' "$1" >"$f"
  echo "$f"
}

# Usage: request <tenant> <key or ""> <method> <path> [body]. Prints the status code; the body is in $work/body.
request() {
  local args=(-s -o "$work/body" -w '%{http_code}' -X "$3" "${base}/$1/v1/$4" -H 'Content-Type: application/json')
  [ -n "$2" ] && args+=(-H @"$(auth "$2")")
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
shop_auth=$(auth "$shop")
check 404 "$(curl -s -o "$work/body" -w '%{http_code}' -X POST "http://127.0.0.1:${port}/v1/chat/completions" \
  -H @"$shop_auth" -d "$(chat kade-default 8 false hello)")" "no tenant prefix"

# Every request is traced and attributed: the gateway continues the client's trace, records a span even
# when the client's traceparent asks it not to, and tags the access log and the metrics with the tenant.
traced() {
  local flags=$1 what=$2 id line=""
  id=$(openssl rand -hex 16)
  curl -s -o "$work/body" -X POST "${base}/shop/v1/chat/completions" -H @"$shop_auth" \
    -H 'Content-Type: application/json' -H "traceparent: 00-${id}-$(openssl rand -hex 8)-${flags}" \
    -d "$(chat kade-default 8 false hello)"
  for _ in $(seq 15); do
    line=$(kubectl logs -n kade-gateway -l gateway.networking.k8s.io/gateway-name=kade --since=10m --tail=-1 | grep "$id" | head -1 || true)
    [ -n "$line" ] && break
    sleep 1
  done
  echo "$line" >"$work/body"
  if [ -z "$line" ]; then
    check found missing "shop: ${what}: access log line with the client's trace ID"
    return
  fi
  # The access log has a span ID only when the gateway recorded a span.
  check yes "$(grep -Eq 'span\.id[=:" ]+[0-9a-f]{16}' <<<"$line" && echo yes || echo no)" "shop: ${what}: gateway span in the client's trace"
  check yes "$(grep -Eq 'kade\.tenant\.id[=:" ]+shop' <<<"$line" && echo yes || echo no)" "shop: ${what}: tenant in the access log"
}
traced 01 "sampled traceparent"
traced 00 "traceparent asking not to sample"

pod=$(kubectl get pods -n kade-gateway -l gateway.networking.k8s.io/gateway-name=kade -o jsonpath='{.items[0].metadata.name}')
kubectl get --raw "/api/v1/namespaces/kade-gateway/pods/${pod}:15020/proxy/metrics" >"$work/body"
check yes "$(grep -q 'kade_tenant_id="shop"' "$work/body" && echo yes || echo no)" "gateway metrics labelled with the tenant"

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
  # A curl error makes xargs exit 123; its 000 code is reported below instead.
  seq 8 | xargs -P 8 -I{} curl -s -o /dev/null -w '%{http_code}\n' "${base}/shop/v1/chat/completions" \
    -H @"$shop_auth" -H 'Content-Type: application/json' -d "$body" >"$work/codes" || true
  sent=$((sent + 8))
  if grep -q 429 "$work/codes"; then got=429; break; fi
  if grep -vq 200 "$work/codes"; then got=$(grep -v 200 "$work/codes" | head -1); break; fi
done
check 429 "${got:-200}" "shop: after ${sent} streamed requests of ${per} tokens against ${limit} per minute"
check 200 "$(request sre "$sre" POST chat/completions "$(chat kade-default 8 false hello)")" "sre: still served while shop is limited"

# Network isolation, tested from pods: a tenant reaches only the gateway, and no namespace reaches the
# model servers except through it. The probe reuses Argo CD's image, already pulled and pinned by digest,
# for bash and /dev/tcp.
image=$(kubectl get deployment -n argocd argocd-server -o jsonpath='{.spec.template.spec.containers[0].image}')
model_server=$(kubectl get pods -n kade-inference -l kade.vallejom.github.io/model=kade-default -o jsonpath='{.items[0].status.podIP}'):8000

# Usage: probe <namespace> <target>... Prints "<target> open" or "<target> closed" for each, into $work/probe.
probe() {
  local ns=$1 name="smoke-probe-$RANDOM"
  shift
  sed -e "s|__NAME__|${name}|; s|__NAMESPACE__|${ns}|; s|__IMAGE__|${image}|; s|__TARGETS__|$*|" <<'YAML' | kubectl apply -f - >/dev/null
apiVersion: v1
kind: Pod
metadata:
  name: __NAME__
  namespace: __NAMESPACE__
spec:
  restartPolicy: Never
  securityContext:
    runAsNonRoot: true
    runAsUser: 999
    seccompProfile:
      type: RuntimeDefault
  containers:
    - name: probe
      image: __IMAGE__
      env:
        - name: TARGETS
          value: __TARGETS__
      command:
        - bash
        - -c
        - |
          # A new pod's first packets can be dropped while the network policy agent catches up (seen once in CI).
          sleep 5
          for t in $TARGETS; do
            if timeout 5 bash -c "</dev/tcp/${t%:*}/${t##*:}" 2>/dev/null; then echo "$t open"; else echo "$t closed"; fi
          done
      securityContext:
        allowPrivilegeEscalation: false
        capabilities:
          drop: [ALL]
YAML
  kubectl wait -n "$ns" --for=jsonpath='{.status.phase}'=Succeeded "pod/${name}" --timeout=120s >/dev/null || true
  kubectl logs -n "$ns" "$name" >"$work/probe" 2>&1 || true
  kubectl delete pod -n "$ns" "$name" --wait=false >/dev/null
}

# Usage: reach <want open|closed> <target> <description>
reach() {
  local got
  got=$(sed -n "s|^$2 ||p" "$work/probe")
  cp "$work/probe" "$work/body"
  check "$1" "${got:-no answer}" "$3"
}

gateway_pod=$(kubectl get pods -n kade-gateway -l gateway.networking.k8s.io/gateway-name=kade -o jsonpath='{.items[0].status.podIP}'):80
dns=$(kubectl get service -n kube-system kube-dns -o jsonpath='{.spec.clusterIP}'):53
probe tenant-shop kade.kade-gateway.svc.cluster.local:80 "$gateway_pod" "$dns" "$model_server" kubernetes.default.svc.cluster.local:443 1.1.1.1:443
reach open "$dns" "tenant pod: DNS"
reach open "$gateway_pod" "tenant pod: gateway pod"
reach open kade.kade-gateway.svc.cluster.local:80 "tenant pod: gateway Service"
reach closed "$model_server" "tenant pod: model server"
reach closed kubernetes.default.svc.cluster.local:443 "tenant pod: Kubernetes API"
reach closed 1.1.1.1:443 "tenant pod: internet"

# A namespace with no policies of its own, like any platform or future workload namespace.
kubectl create namespace kade-smoke --dry-run=client -o yaml | kubectl apply -f - >/dev/null
probe kade-smoke kade.kade-gateway.svc.cluster.local:80 "$model_server"
kubectl delete namespace kade-smoke --wait=false >/dev/null
reach open kade.kade-gateway.svc.cluster.local:80 "other namespace: gateway"
reach closed "$model_server" "other namespace: model server, bypassing the gateway"

[ "$failures" -eq 0 ] || { echo "${failures} check(s) failed"; exit 1; }
echo "all checks passed"
