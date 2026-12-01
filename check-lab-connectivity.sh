#!/usr/bin/env bash

set -u

SSH_USER="${SSH_USER:-curso}"
SSH_CONNECT_TIMEOUT="${SSH_CONNECT_TIMEOUT:-5}"
CURL_CONNECT_TIMEOUT="${CURL_CONNECT_TIMEOUT:-3}"
CURL_MAX_TIME="${CURL_MAX_TIME:-8}"
FAILURES=0

HOSTS=(
    130.117.95.60 130.117.95.61 130.117.95.62 130.117.95.63
    130.117.95.64 130.117.95.65 130.117.95.66 130.117.95.67
    130.117.95.68 130.117.95.69 130.117.95.70 130.117.95.71
    130.117.95.72 130.117.95.73 130.117.95.74 130.117.95.75
    130.117.95.76 130.117.95.77 130.117.95.78 130.117.95.79
    130.117.95.80 130.117.95.81
)

if ! command -v curl >/dev/null 2>&1 ||
   ! command -v ssh >/dev/null 2>&1 ||
   ! command -v nc >/dev/null 2>&1; then
    echo "Required commands: curl, ssh, nc" >&2
    exit 2
fi

record_result() {
    local scope="$1"
    local check="$2"
    local result="$3"

    if [ "$result" = "OK" ]; then
        printf '  %-7s %-24s %s\n' "$scope" "$check" "$result"
    else
        printf '  %-7s %-24s %s\n' "$scope" "$check" "$result"
        FAILURES=$((FAILURES + 1))
    fi
}

check_http() {
    local scope="$1"
    local name="$2"
    local url="$3"
    local code

    if code=$(curl --silent --show-error --location \
        --connect-timeout "$CURL_CONNECT_TIMEOUT" \
        --max-time "$CURL_MAX_TIME" \
        --output /dev/null --write-out '%{http_code}' "$url" 2>/dev/null); then
        :
    else
        code=000
    fi

    case "$code" in
        2[0-9][0-9]) record_result "$scope" "$name HTTP $code" "OK" ;;
        *) record_result "$scope" "$name HTTP $code" "FAIL" ;;
    esac
}

check_tcp() {
    local scope="$1"
    local name="$2"
    local address="$3"
    local port="$4"

    if nc -z -w "$CURL_CONNECT_TIMEOUT" "$address" "$port" >/dev/null 2>&1; then
        record_result "$scope" "$name TCP $port" "OK"
    else
        record_result "$scope" "$name TCP $port" "FAIL"
    fi
}

check_server() {
    local host="$1"
    if ssh -o BatchMode=yes \
        -o ConnectTimeout="$SSH_CONNECT_TIMEOUT" \
        "$SSH_USER@$host" 'bash -s' <<'REMOTE'
set -u
cd /home/curso/curso-n8n || exit 10
failures=0

report() {
    local name="$1"
    local result="$2"
    printf '  server  %-24s %s\n' "$name" "$result"
    if [ "$result" != "OK" ]; then
        failures=$((failures + 1))
    fi
}

probe_local_http() {
    local name="$1"
    local url="$2"
    local code

    if code=$(curl --silent --show-error --location \
        --connect-timeout 3 --max-time 8 \
        --output /dev/null --write-out '%{http_code}' "$url" 2>/dev/null); then
        :
    else
        code=000
    fi
    case "$code" in
        2[0-9][0-9]) report "$name HTTP $code" OK ;;
        *) report "$name HTTP $code" FAIL ;;
    esac
}

probe_local_http dify_api http://127.0.0.1:5001/health
probe_local_http dify_web http://127.0.0.1:8080/
probe_local_http n8n_direct http://127.0.0.1:5678/healthz
probe_local_http n8n_proxy http://127.0.0.1/n8n/healthz
probe_local_http docs_direct http://127.0.0.1:8001/
probe_local_http docs_proxy http://127.0.0.1/docs/
probe_local_http nginx_health http://127.0.0.1/health

if compose_status=$(docker compose -f docker-compose.lab.yml --env-file .env.lab \
    ps --all --format '{{.Service}}={{.State}}' 2>/dev/null); then
    :
else
    report "docker compose ps" FAIL
    compose_status=
fi
for service in postgres redis n8n n8n-worker dify-api dify-web dify-worker \
    dify-plugin-daemon weaviate docs nginx; do
    if printf '%s\n' "$compose_status" | grep -Fqx "${service}=running"; then
        report "service $service running" OK
    else
        report "service $service not-running" FAIL
    fi
done

if docker inspect --format '{{range .Config.Env}}{{println .}}{{end}}' \
    curso-n8n-dify-worker-1 2>/dev/null | grep -Fqx 'MODE=worker'; then
    report "Dify worker MODE=worker" OK
else
    report "Dify worker MODE incorrect" FAIL
fi

n8n_worker_cmd=$(docker inspect --format '{{json .Config.Cmd}}' \
    curso-n8n-n8n-worker-1 2>/dev/null || true)
case "$n8n_worker_cmd" in
    *worker*) report "n8n worker command" OK ;;
    *) report "n8n worker command incorrect" FAIL ;;
esac
exit "$((failures > 0))"
REMOTE
    then
        record_result server "SSH + server checks" OK
    else
        record_result server "SSH + server checks" FAIL
    fi
}

for host in "${HOSTS[@]}"; do
    printf '\n=== %s ===\n' "$host"

    check_http client dify-api "http://$host:5001/health"
    check_http client dify-web "http://$host:8080/"
    check_http client n8n-direct "http://$host:5678/healthz"
    check_http client n8n-proxy "http://$host/n8n/healthz"
    check_http client docs-direct "http://$host:8001/"
    check_http client docs-proxy "http://$host/docs/"
    check_http client nginx-health "http://$host/health"
    check_tcp client dify-plugin-installer "$host" 5003

    check_server "$host"
done

printf '\nConnectivity failures: %s\n' "$FAILURES"
if [ "$FAILURES" -gt 0 ]; then
    exit 1
fi
