#!/usr/bin/env bash
# Installs the monitoring stack and the 3 app Helm charts onto a cluster
# Terraform already provisioned. Order matters: monitoring first (so the
# api chart's ServiceMonitor CRD exists), then database (api depends on it
# being reachable, though not necessarily fully initialized), then api,
# then frontend.
set -euo pipefail

: "${AWS_REGION:=us-east-1}"
: "${CLUSTER_NAME:?Set CLUSTER_NAME to the terraform output 'cluster_name'}"
: "${DB_PASSWORD:=changeme}"
: "${IMAGE_TAG:=latest}"

if [ "$DB_PASSWORD" = "changeme" ]; then
  echo "Warning: using the default DB_PASSWORD. Set DB_PASSWORD to something real for anything beyond a local demo." >&2
fi

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root_dir="$(dirname "$script_dir")"

account_id="$(aws sts get-caller-identity --query Account --output text)"
registry="${account_id}.dkr.ecr.${AWS_REGION}.amazonaws.com"

echo "==> Pointing kubectl/helm at ${CLUSTER_NAME}"
aws eks update-kubeconfig --region "$AWS_REGION" --name "$CLUSTER_NAME"

echo "==> Installing kube-prometheus-stack (Prometheus + Grafana)"
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts >/dev/null
helm repo update >/dev/null
helm upgrade --install monitoring prometheus-community/kube-prometheus-stack \
  -n monitoring --create-namespace \
  -f "${root_dir}/monitoring/values/kube-prometheus-stack-values.yaml" \
  --wait --timeout 10m

echo "==> Installing custom Grafana dashboard"
helm upgrade --install dashboards "${root_dir}/helm/monitoring-dashboards" -n monitoring

echo "==> Installing database"
helm upgrade --install database "${root_dir}/helm/database" \
  --set db.password="$DB_PASSWORD" \
  --wait --timeout 5m

echo "==> Installing api"
helm upgrade --install api "${root_dir}/helm/api" \
  --set image.repository="${registry}/k8s-microservices/api" \
  --set image.tag="$IMAGE_TAG" \
  --set db.password="$DB_PASSWORD" \
  --wait --timeout 5m

echo "==> Installing frontend"
helm upgrade --install frontend "${root_dir}/helm/frontend" \
  --set image.repository="${registry}/k8s-microservices/frontend" \
  --set image.tag="$IMAGE_TAG" \
  --wait --timeout 5m

echo
echo "==> Done. Useful next commands:"
echo "  kubectl get svc frontend             # LoadBalancer external IP/hostname"
echo "  kubectl port-forward -n monitoring svc/monitoring-grafana 3000:80"
echo "  kubectl get hpa"
