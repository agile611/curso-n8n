#!/bin/bash
# Deploy lab environment to multiple machines
# Usage: ./deploy-all-machines.sh

set -euo pipefail

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log_info() { echo -e "${BLUE}[INFO]${NC} $*"; }
log_success() { echo -e "${GREEN}[SUCCESS]${NC} $*"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $*"; }
log_error() { echo -e "${RED}[ERROR]${NC} $*"; }

# Configuration - Set via environment variables or config file
# PASSWORD=""  # Set via SSH key or environment variable
USER="${DEPLOY_USER:-curso}"
REPO_URL="https://github.com/agile611/curso-n8n.git"
REPO_DIR="/home/curso/curso-n8n"

# Machine IPs with hostnames - Set via environment variable or config file
# Example: MACHINES=("192.168.1.10 n8n00" "192.168.1.11 n8n01")
MACHINES=(
    # Add your machine IPs and hostnames here
    # "<IP> <hostname>"
)

# Function to run commands on a remote machine
run_on_machine() {
    local ip=$1
    local cmd=$2
    
    # Use SSH key authentication (recommended) or set DEPLOY_PASSWORD env var
    if [[ -n "${DEPLOY_PASSWORD:-}" ]]; then
        sshpass -p "$DEPLOY_PASSWORD" ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
            -o ConnectTimeout=10 "$USER@$ip" "$cmd"
    else
        ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
            -o ConnectTimeout=10 "$USER@$ip" "$cmd"
    fi
}

# Function to check if endpoints are already responding
check_endpoints() {
    local ip=$1
    
    # Check all 4 endpoints
    local n8n_ok=false
    local dify_ok=false
    local docs_ok=false
    local nginx_ok=false
    
    if curl -sf -o /dev/null --max-time 10 "http://$ip:5678/healthz" 2>/dev/null; then
        n8n_ok=true
    fi
    
    if curl -sf -o /dev/null --max-time 10 "http://$ip:8080/" 2>/dev/null; then
        dify_ok=true
    fi
    
    if curl -sf -o /dev/null --max-time 10 "http://$ip/docs/" 2>/dev/null; then
        docs_ok=true
    fi
    
    if curl -sf -o /dev/null --max-time 10 "http://$ip/health" 2>/dev/null; then
        nginx_ok=true
    fi
    
    if [ "$n8n_ok" = true ] && [ "$dify_ok" = true ] && [ "$docs_ok" = true ] && [ "$nginx_ok" = true ]; then
        return 0  # All endpoints responding
    else
        return 1  # Some endpoints not responding
    fi
}

# Function to deploy to a single machine
deploy_machine() {
    local machine=$1
    local ip=$(echo $machine | awk '{print $1}')
    local hostname=$(echo $machine | awk '{print $2}')
    
    log_info "=== Checking $ip ($hostname) ==="
    
    # Check if endpoints are already responding
    if check_endpoints "$ip"; then
        log_success "All endpoints already responding on $ip ($hostname). Skipping deployment."
        log_info "Access points:"
        log_info "  - n8n:       http://$ip:5678/ (admin / <N8N_BASIC_AUTH_PASSWORD>)"
        log_info "  - Dify:      http://$ip:8080/ (direct, IP-independent)"
        log_info "  - Docs:      http://$ip/docs/"
        log_info "  - Nginx:     http://$ip/health"
        return 0
    fi
    
    log_info "=== Deploying to $ip ($hostname) ==="
    log_info "Access points after deployment:"
    log_info "  - n8n:       http://$ip:5678/ (admin / <N8N_BASIC_AUTH_PASSWORD>)"
    log_info "  - Dify:      http://$ip:8080/ (direct, IP-independent)"
    log_info "  - Docs:      http://$ip/docs/"
    log_info "  - Nginx:     http://$ip/health"
    echo ""
    
    # Check if repo exists, clone if not
    run_on_machine "$ip" "
        if [ ! -d $REPO_DIR ]; then
            echo 'Cloning repository...'
            git clone $REPO_URL $REPO_DIR
        else
            echo 'Repository exists, updating...'
        fi
        cd $REPO_DIR
        git fetch origin
        git reset --hard origin/main
        git clean -fd
    " || {
        log_error "Failed to setup repository on $ip"
        return 1
    }
    
    # Check docker and docker compose
    run_on_machine "$ip" "
        if ! command -v docker &>/dev/null || ! docker compose version &>/dev/null; then
            echo 'Docker or Docker Compose not found, installing...'
            cd $REPO_DIR
            chmod +x install-docker.sh
            ./install-docker.sh
        else
            echo 'Docker and Docker Compose are available'
        fi
    " || {
        log_error "Failed to check/install docker on $ip"
        return 1
    }
    
    # Run regeneration
    run_on_machine "$ip" "
        cd $REPO_DIR
        chmod +x regenerate_lab_remote.sh
        bash regenerate_lab_remote.sh
    " || {
        log_error "Failed to regenerate lab on $ip"
        return 1
    }
    
    log_success "Deployment completed on $ip ($hostname)"
    return 0
}

# Main execution
log_info "Starting deployment to ${#MACHINES[@]} machines..."

# Track results using simple variables (bash 3.2 compatible)
results=""

for machine in "${MACHINES[@]}"; do
    ip=$(echo $machine | awk '{print $1}')
    if deploy_machine "$machine"; then
        results="${results}${ip}=SUCCESS;"
    else
        results="${results}${ip}=FAILED;"
    fi
done

# Summary
echo ""
log_info "=== DEPLOYMENT SUMMARY ==="
for machine in "${MACHINES[@]}"; do
    ip=$(echo $machine | awk '{print $1}')
    hostname=$(echo $machine | awk '{print $2}')
    # Extract result for this IP
    if echo "$results" | grep -q "${ip}=SUCCESS"; then
        log_success "$ip ($hostname): SUCCESS"
    else
        log_error "$ip ($hostname): FAILED"
    fi
done