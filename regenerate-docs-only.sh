#!/usr/bin/env bash

set -u

SSH_USER="${SSH_USER:-curso}"
SSH_CONNECT_TIMEOUT="${SSH_CONNECT_TIMEOUT:-5}"
REPO_URL="https://github.com/agile611/curso-n8n.git"
REMOTE_DIR="/home/curso/curso-n8n"
# Host configuration - set via environment variables or edit this section
HOST_PREFIX="${HOST_PREFIX:-130.117.95}"
FIRST_HOST="${FIRST_HOST:-60}"
LAST_HOST="${LAST_HOST:-81}"

usage() {
    cat <<'USAGE'
Regenerate only the MkDocs service on lab machines.

Usage:
  ./regenerate-docs-only.sh          Preview targets; make no connections
  ./regenerate-docs-only.sh --apply  Update docs files and recreate only Compose service "docs"

Configure target hosts via HOST_PREFIX, FIRST_HOST, LAST_HOST environment variables.
USAGE
}

APPLY=false
case "${1:-}" in
    "")
        ;;
    --apply)
        APPLY=true
        ;;
    --help|-h)
        usage
        exit 0
        ;;
    *)
        usage >&2
        exit 2
        ;;
esac

if [[ ! "$SSH_USER" =~ ^[a-z_][a-z0-9_-]*$ ]]; then
    echo "Invalid SSH_USER: use a simple Unix account name." >&2
    exit 2
fi

if ! command -v ssh >/dev/null 2>&1; then
    echo "Required command not found: ssh" >&2
    exit 2
fi

HOSTS=()
host_octet="$FIRST_HOST"
while [ "$host_octet" -le "$LAST_HOST" ]; do
    HOSTS+=("$HOST_PREFIX.$host_octet")
    host_octet=$((host_octet + 1))
done

if [ "$APPLY" != true ]; then
    printf 'Dry run: no SSH connections or remote actions will be made.\n'
    printf 'Would regenerate only the docs service on:\n'
    printf '  %s\n' "${HOSTS[@]}"
    printf '\nRun with --apply to proceed.\n'
    exit 0
fi

printf 'This updates only docs/, mkdocs.yml, requirements.txt, then recreates only Compose service "docs".\n'
printf 'No other Compose service will be started, stopped, or recreated.\n'
printf 'Target: %s.%s-%s as SSH user %s\n' "$HOST_PREFIX" "$FIRST_HOST" "$LAST_HOST" "$SSH_USER"
printf '(Configure via HOST_PREFIX, FIRST_HOST, LAST_HOST env vars)\n'
printf 'Type DOCS ONLY to continue: '
if ! IFS= read -r confirmation || [ "$confirmation" != "DOCS ONLY" ]; then
    echo "Confirmation did not match; exiting without connecting."
    exit 1
fi

SUCCESSES=0
FAILURES=0

for host in "${HOSTS[@]}"; do
    printf '\n=== %s ===\n' "$host"
    if ssh \
        -o BatchMode=yes \
        -o ConnectTimeout="$SSH_CONNECT_TIMEOUT" \
        "$SSH_USER@$host" 'bash -s' <<REMOTE
set -eu

cd "$REMOTE_DIR"

if [ ! -d .git ]; then
    echo "Expected Git checkout not found: $REMOTE_DIR" >&2
    exit 10
fi

actual_remote=\$(git remote get-url origin)
if [ "\$actual_remote" != "$REPO_URL" ]; then
    echo "Unexpected origin URL: \$actual_remote" >&2
    exit 11
fi

git fetch --quiet origin main

if ! git diff --cached --quiet -- docs mkdocs.yml requirements.txt; then
    echo "Staged changes in documentation inputs; refusing to update them." >&2
    exit 12
fi

if [ -n "\$(git ls-files --others --exclude-standard -- docs mkdocs.yml requirements.txt)" ]; then
    echo "Untracked documentation inputs found; refusing to overwrite them." >&2
    exit 12
fi

sync_marker="\$HOME/.curso-n8n-docs-sync-commit"
target_commit=\$(git rev-parse FETCH_HEAD)
if [ -f "\$sync_marker" ]; then
    previous_commit=\$(cat "\$sync_marker")
    case "\$previous_commit" in
        *[!0-9a-f]*|'')
            echo "Invalid documentation sync marker; refusing to continue." >&2
            exit 12
            ;;
    esac
    if ! git cat-file -e "\${previous_commit}^{commit}" 2>/dev/null; then
        echo "Documentation sync marker refers to an unavailable commit." >&2
        exit 12
    fi
    if ! git diff --quiet "\$previous_commit" -- docs mkdocs.yml requirements.txt &&
       ! git diff --quiet "\$target_commit" -- docs mkdocs.yml requirements.txt; then
        echo "Local documentation changes do not match the last sync or origin/main." >&2
        exit 12
    fi
elif ! git diff --quiet -- docs mkdocs.yml requirements.txt &&
     ! git diff --quiet "\$target_commit" -- docs mkdocs.yml requirements.txt; then
    echo "Local documentation changes do not match origin/main." >&2
    exit 12
fi

git restore --source="\$target_commit" --worktree -- docs mkdocs.yml requirements.txt
printf '%s\n' "\$target_commit" > "\$sync_marker"

if [ -f .env.lab ]; then
    docker compose -f docker-compose.lab.yml --env-file .env.lab \
        up -d --no-deps --force-recreate docs
else
    docker compose -f docker-compose.lab.yml \
        up -d --no-deps --force-recreate docs
fi

ready=false
attempt=0
while [ "\$attempt" -lt 60 ]; do
    if curl --fail --silent --show-error --max-time 5 \
        http://127.0.0.1:8001/ >/dev/null 2>&1; then
        ready=true
        break
    fi
    sleep 2
    attempt=\$((attempt + 1))
done

if [ "\$ready" != true ]; then
    echo "Docs service did not respond at http://127.0.0.1:8001/." >&2
    exit 13
fi

echo "Docs regenerated and responding on port 8001."
REMOTE
    then
        SUCCESSES=$((SUCCESSES + 1))
        printf 'Result: SUCCESS\n'
    else
        FAILURES=$((FAILURES + 1))
        printf 'Result: FAILED\n'
    fi
done

printf '\nDocs regeneration summary: %s succeeded, %s failed.\n' "$SUCCESSES" "$FAILURES"
if [ "$FAILURES" -gt 0 ]; then
    exit 1
fi
