#!/bin/bash
# Lab Environment Regeneration Script for Curso n8n
# Run on the lab server (130.117.95.60) as the 'curso' user
# Usage: bash regenerate_lab_remote.sh

set -euo pipefail

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

log_info() { echo -e "${BLUE}[INFO]${NC} $*"; }
log_success() { echo -e "${GREEN}[SUCCESS]${NC} $*"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $*"; }
log_error() { echo -e "${RED}[ERROR]${NC} $*"; }

# Configuration - runs from current directory (/home/curso/curso-n8n)
REPO_URL="https://github.com/agile611/curso-n8n.git"
REMOTE_DIR="$(pwd)"
COMPOSE_FILE="docker-compose.lab.yml"
ENV_FILE=".env.lab"

log_info "=== Starting Lab Environment Regeneration ==="
log_info "Target directory: $REMOTE_DIR"
log_info "Running as user: $(whoami)"

# Verify Docker is available (should be pre-installed on lab server)
if ! command -v docker &>/dev/null; then
    log_error "Docker not found. Please install Docker first."
    exit 1
fi
if ! docker compose version &>/dev/null; then
    log_error "Docker Compose not found. Please install Docker Compose plugin."
    exit 1
fi
log_success "Docker and Docker Compose are available"

# Check if lab is already deployed (docker compose up has been run)
log_info "Checking existing deployment..."
if docker compose -f "$COMPOSE_FILE" ps 2>/dev/null | grep -q "Up"; then
    log_info "Existing deployment found. Running full regeneration..."
    # Stop and clean existing deployment
    docker compose -f "$COMPOSE_FILE" down -v --remove-orphans 2>/dev/null || true
    docker volume ls -q --filter "label=com.docker.compose.project=curso-n8n" | xargs -r docker volume rm 2>/dev/null || true
fi

# Verify user is in docker group
if ! groups | grep -q docker; then
    log_warn "User '$(whoami)' is not in 'docker' group. Docker commands may fail."
    log_warn "Run: sudo usermod -aG docker $(whoami) && newgrp docker"
fi

# Prefer the server address used by the current SSH connection so generated URLs
# match the host address the operator connected to.
LOCAL_IP=""
if [[ -n "${SSH_CONNECTION:-}" ]]; then
    read -r _ _ SSH_SERVER_IP _ <<< "$SSH_CONNECTION"
    if [[ "$SSH_SERVER_IP" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]]; then
        LOCAL_IP="$SSH_SERVER_IP"
    fi
fi
if [[ -z "$LOCAL_IP" && -n "${LAB_HOST:-}" ]]; then
    LOCAL_IP="$LAB_HOST"
fi
if [[ -z "$LOCAL_IP" ]]; then
    LOCAL_IP=$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{for (i=1; i<=NF; i++) if ($i=="src") {print $(i+1); exit}}')
fi
if [[ -z "$LOCAL_IP" ]]; then
    LOCAL_IP=$(hostname -I 2>/dev/null | awk '{print $1}')
fi
if [[ -z "$LOCAL_IP" ]]; then
    log_error "Could not detect the host IP. Set LAB_HOST before running this script."
    exit 1
fi
DIFY_HOST="${DIFY_HOST:-$LOCAL_IP}"
log_info "Detected lab IP: $LOCAL_IP"
log_info "Dify browser/API host: $DIFY_HOST"

# Step 1: Clean up existing deployment (based on docker-compose.lab.yml)
log_info "Step 1: Cleaning up existing deployment..."
cd "$REMOTE_DIR"

# Stop and remove containers, networks, and volumes defined in docker-compose.lab.yml
if [[ -f "$COMPOSE_FILE" ]]; then
    log_info "Running: docker compose -f $COMPOSE_FILE down -v --remove-orphans"
    docker compose -f "$COMPOSE_FILE" down -v --remove-orphans 2>/dev/null || true
fi

# Clean up any remaining project volumes (in case project name differs)
log_info "Removing any remaining project volumes..."
docker volume ls -q --filter "label=com.docker.compose.project=curso-n8n" | xargs -r docker volume rm 2>/dev/null || true

log_success "Cleanup completed"

# Step 2: Clone or update repository
log_info "Step 2: Setting up repository..."
if [[ -d "$REMOTE_DIR/.git" ]]; then
    log_info "Repository exists, updating..."
    cd "$REMOTE_DIR"
    git fetch origin
    git reset --hard origin/main
    git clean -fd || true  # Ignore permission errors on untracked dirs
else
    log_info "Cloning repository..."
    git clone "$REPO_URL" .
fi

log_success "Repository ready at $REMOTE_DIR"

# Step 3: Create .env.lab file with detected IP
log_info "Step 3: Creating environment file..."
cat > "$REMOTE_DIR/$ENV_FILE" << ENV_EOF
LAB_HOST=$LOCAL_IP
DIFY_HOST=$DIFY_HOST
POSTGRES_PASSWORD=n8n_lab_2026
REDIS_PASSWORD=redis_lab_2026
N8N_BASIC_AUTH_PASSWORD=n8n_lab_2026
N8N_ENCRYPTION_KEY=clave_secreta_32_chars_minimo!!
DIFY_SECRET_KEY=dify_secret_key_32_chars_minimo!!
ENV_EOF

chmod 600 "$REMOTE_DIR/$ENV_FILE"
log_success "Environment file created with LAB_HOST=$LOCAL_IP"

# Step 4: Ensure init-multiple-dbs.sh is executable
log_info "Step 4: Setting up database initialization script..."
chmod +x "$REMOTE_DIR/init-multiple-dbs.sh"
log_success "Database init script ready"

# Step 5: Pull latest Docker images
log_info "Step 5: Pulling latest Docker images..."
cd "$REMOTE_DIR"
docker compose -f "$COMPOSE_FILE" --env-file "$ENV_FILE" pull
log_success "Images pulled"

# Step 6: Start core services (postgres, redis) first and wait for health
log_info "Step 6: Starting core services (postgres, redis)..."
cd "$REMOTE_DIR"
docker compose -f "$COMPOSE_FILE" --env-file "$ENV_FILE" up -d postgres redis

# Wait for postgres and redis to be healthy
log_info "Waiting for postgres and redis to be healthy..."
for i in {1..60}; do
    if docker compose -f "$COMPOSE_FILE" --env-file "$ENV_FILE" ps postgres | grep -q "healthy" && \
       docker compose -f "$COMPOSE_FILE" --env-file "$ENV_FILE" ps redis | grep -q "healthy"; then
        log_success "Postgres and Redis are healthy"
        break
    fi
    if [[ $i -eq 60 ]]; then
        log_error "Postgres or Redis failed to become healthy within timeout"
        exit 1
    fi
    sleep 2
done

# Step 7: Start remaining services individually to avoid postgres restart
log_info "Step 7: Starting remaining services individually..."
for service in n8n dify-plugin-daemon weaviate dify-api dify-worker dify-web docs nginx; do
    log_info "Starting $service..."
    docker compose -f "$COMPOSE_FILE" --env-file "$ENV_FILE" up -d "$service"
    sleep 3
done

# Step 8: Run Dify database migrations
log_info "Step 8: Running Dify database migrations..."
sleep 15  # Wait for PostgreSQL to be fully ready

# The reset above creates a fresh Dify database; workspace keys are generated during setup.
# Do not reset the key pair here, since that invalidates saved model credentials.
# Dify requires --entrypoint="" to override the default gunicorn entrypoint
log_info "Running: docker compose run --rm --entrypoint=\"\" dify-api python -m flask db upgrade"
if ! docker compose -f "$COMPOSE_FILE" --env-file "$ENV_FILE" run --rm --entrypoint="" dify-api python -m flask db upgrade; then
    log_error "Dify database migration failed"
    exit 1
fi

# Step 9: Wait for services to be healthy
log_info "Step 9: Waiting for services to become healthy..."
sleep 10

# Check service health (services from docker-compose.lab.yml)
SERVICES=("postgres" "redis" "n8n" "dify-plugin-daemon" "weaviate" "dify-api" "dify-web" "dify-worker" "docs" "nginx")
for service in "${SERVICES[@]}"; do
    log_info "Checking $service..."
    for i in {1..60}; do
        if docker compose -f "$COMPOSE_FILE" --env-file "$ENV_FILE" ps "$service" | grep -q "healthy\|Up"; then
            log_success "$service is running"
            break
        fi
        if [[ $i -eq 60 ]]; then
            log_warn "$service may not be fully healthy yet"
        fi
        sleep 2
    done
done

# Step 10: Wait for Dify to be fully initialized (setup completion)
log_info "Step 10: Waiting for Dify initialization..."
log_info "Dify setup may take 60-120 seconds. Please be patient..."

for i in {1..60}; do
    # Dify is served directly on port 8080; the API is direct on port 5001.
    if curl -sf -o /dev/null --max-time 5 "http://$DIFY_HOST:5001/health" 2>/dev/null && \
        curl -sf -o /dev/null --max-time 5 "http://$DIFY_HOST:8080/signin" 2>/dev/null; then
        log_success "Dify is fully initialized!"
        break
    fi
    if [[ $i -eq 60 ]]; then
        log_warn "Dify setup still in progress - but services are running. Access may work in background."
    fi
    sleep 3
done

# Step 12: Verify deployment
log_info "Step 12: Verifying deployment..."
cd "$REMOTE_DIR"

echo ""
log_info "=== Service Status ==="
docker compose -f "$COMPOSE_FILE" --env-file "$ENV_FILE" ps

echo ""
log_info "=== Service Logs (last 20 lines each) ==="
for service in "${SERVICES[@]}"; do
    echo "--- $service ---"
    docker compose -f "$COMPOSE_FILE" --env-file "$ENV_FILE" logs --tail=20 "$service" 2>/dev/null || true
done

# Step 13: Test endpoints
log_info "Step 13: Testing endpoints..."
sleep 10  # Give services more time to fully start

# Use array of "url|name" to avoid colon parsing issues with http://
# n8n and docs via nginx proxy on port 80, Dify direct on port 8080
ENDPOINTS=(
    "http://$LOCAL_IP/health|Nginx Health"
    "http://$LOCAL_IP/n8n/healthz|n8n Health"
    "http://$DIFY_HOST:8080/signin|Dify Web (direct port 8080)"
    "http://$DIFY_HOST:5001/health|Dify API (direct port 5001)"
    "http://$LOCAL_IP/docs/|Documentation"
)

for endpoint in "${ENDPOINTS[@]}"; do
    url="${endpoint%%|*}"
    name="${endpoint##*|}"
    if curl -sf -o /dev/null --max-time 15 "$url" 2>/dev/null; then
        log_success "$name: OK ($url)"
    else
        log_warn "$name: Not responding yet ($url)"
    fi
done

echo ""
log_success "=== Lab Environment Regeneration Complete ==="
log_info "Access points (detected IP: $LOCAL_IP):"
log_info "  - n8n:       http://$LOCAL_IP/n8n/ (admin / n8n_lab_2026)"
log_info "  - Dify:      http://$DIFY_HOST:8080/ (direct, no Nginx proxy)"
log_info "  - Dify API:  http://$DIFY_HOST:5001/ (direct)"
log_info "  - Docs:      http://$LOCAL_IP/docs/"
log_info "  - Nginx:     http://$LOCAL_IP/health"
echo ""
log_info "To view logs: cd $REMOTE_DIR && docker compose -f $COMPOSE_FILE logs -f [service]"
log_info "To stop:      cd $REMOTE_DIR && docker compose -f $COMPOSE_FILE down"