#!/usr/bin/env bash
# =============================================================================
# deploy.sh — SHWAG Full-Stack + Monitoring on Minikube
# Usage: bash deploy.sh [--rebuild] [--no-monitoring] [--teardown]
# =============================================================================
set -euo pipefail

# ── Colors ────────────────────────────────────────────────────────────────────
GREEN='\033[0;32m'; YELLOW='\033[1;33m'; RED='\033[0;31m'; NC='\033[0m'
info()    { echo -e "${GREEN}[INFO]${NC}  $*"; }
warn()    { echo -e "${YELLOW}[WARN]${NC}  $*"; }
error()   { echo -e "${RED}[ERROR]${NC} $*"; exit 1; }

# ── Flags ─────────────────────────────────────────────────────────────────────
REBUILD=false
MONITORING=true
TEARDOWN=false

for arg in "$@"; do
  case $arg in
    --rebuild)      REBUILD=true ;;
    --no-monitoring) MONITORING=false ;;
    --teardown)     TEARDOWN=true ;;
  esac
done

# ── Teardown ──────────────────────────────────────────────────────────────────
if $TEARDOWN; then
  warn "Tearing down SHWAG deployment..."
  helm uninstall shwag --namespace shwag 2>/dev/null || true
  kubectl delete namespace shwag monitoring 2>/dev/null || true
  info "Teardown complete."
  exit 0
fi

# ── Prerequisites check ───────────────────────────────────────────────────────
for cmd in minikube kubectl helm docker; do
  command -v "$cmd" &>/dev/null || error "$cmd is not installed. Please install it first."
done
info "All prerequisites found."

# ── Start Minikube ────────────────────────────────────────────────────────────
if ! minikube status &>/dev/null; then
  info "Starting Minikube..."
  minikube start --driver=docker --cpus=4 --memory=6144 --disk-size=30g
else
  info "Minikube is already running."
fi

# Enable required addons
info "Enabling Minikube addons..."
minikube addons enable ingress
minikube addons enable metrics-server
minikube addons enable storage-provisioner

# ── Point Docker to Minikube ──────────────────────────────────────────────────
info "Configuring Docker to use Minikube's daemon..."
eval "$(minikube docker-env)"

# ── Build Images ──────────────────────────────────────────────────────────────
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

build_image() {
  local name="$1"
  local context="$2"
  if $REBUILD || [[ -z "$(docker images -q "$name:latest" 2>/dev/null)" ]]; then
    info "Building Docker image: $name ..."
    docker build -t "$name:latest" "$context"
  else
    info "Image $name:latest already exists. Use --rebuild to force rebuild."
  fi
}

build_image "shwag-frontend" "$SCRIPT_DIR/frontend"
build_image "shwag-backend"  "$SCRIPT_DIR/backend"

# ── Deploy with Helm ──────────────────────────────────────────────────────────
info "Deploying SHWAG with Helm..."

HELM_ARGS=(
  "shwag"
  "$SCRIPT_DIR/helm/shwag"
  --namespace shwag
  --create-namespace
  --wait
  --timeout 10m
)

# Pass real secrets via environment variables if set
[[ -n "${MONGO_URI:-}" ]]        && HELM_ARGS+=(--set "backend.env.MONGO_URI=$MONGO_URI")
[[ -n "${JWT_SECRET:-}" ]]       && HELM_ARGS+=(--set "backend.env.JWT_SECRET=$JWT_SECRET")
[[ -n "${EMAIL_USER:-}" ]]       && HELM_ARGS+=(--set "backend.env.EMAIL_USER=$EMAIL_USER")
[[ -n "${EMAIL_PASS:-}" ]]       && HELM_ARGS+=(--set "backend.env.EMAIL_PASS=$EMAIL_PASS")
[[ -n "${GOOGLE_CLIENT_ID:-}" ]] && HELM_ARGS+=(--set "backend.env.GOOGLE_CLIENT_ID=$GOOGLE_CLIENT_ID")

$MONITORING || HELM_ARGS+=(--set "monitoring.prometheus.enabled=false" --set "monitoring.grafana.enabled=false" --set "monitoring.blackbox.enabled=false" --set "monitoring.alertmanager.enabled=false")

helm upgrade --install "${HELM_ARGS[@]}"

# ── Display Access URLs ───────────────────────────────────────────────────────
MINIKUBE_IP=$(minikube ip)

echo ""
echo -e "${GREEN}═══════════════════════════════════════════════════════${NC}"
echo -e "${GREEN}   ✅  SHWAG Deployment Complete!${NC}"
echo -e "${GREEN}═══════════════════════════════════════════════════════${NC}"
echo ""
echo -e "  🌐  Frontend:   http://$MINIKUBE_IP:30080"
echo -e "  🔌  Backend:    http://$MINIKUBE_IP:30080/api"
if $MONITORING; then
  echo -e "  📊  Prometheus: http://$MINIKUBE_IP:30090"
  echo -e "  📈  Grafana:    http://$MINIKUBE_IP:30300  (admin / admin123)"
fi
echo ""
echo -e "  Or use Ingress (add to /etc/hosts):  $MINIKUBE_IP  shwag.local"
echo -e "${GREEN}═══════════════════════════════════════════════════════${NC}"
