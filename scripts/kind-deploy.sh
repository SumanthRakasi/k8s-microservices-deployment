#!/usr/bin/env bash
# Free, local stand-in for scripts/deploy.sh: builds the api/frontend images,
# spins up a kind (Kubernetes-in-Docker) cluster, and installs the same
# monitoring stack + 3 app charts onto it. No AWS account, no cost — this is
# how the Helm charts, HPA, probes, and Grafana dashboard were actually
# verified end-to-end for this project.
#
# Requires: docker, kind (https://kind.sigs.k8s.io), helm >= 3.10, kubectl.
set -euo pipefail

: "${CLUSTER_NAME:=microservices-demo}"
: "${DB_PASSWORD:=localpass}"

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root_dir="$(dirname "$script_dir")"

echo "==> Building images"
docker build -t k8s-microservices/api:local "${root_dir}/apps/api"
docker build -t k8s-microservices/frontend:local "${root_dir}/apps/frontend"

echo "==> Creating kind cluster '${CLUSTER_NAME}' (skips if it already exists)"
if ! kind get clusters | grep -qx "$CLUSTER_NAME"; then
  kind create cluster --name "$CLUSTER_NAME" --config "${root_dir}/kind-config.yaml"
fi

echo "==> Loading images into the cluster (no registry/push needed)"
kind load docker-image k8s-microservices/api:local --name "$CLUSTER_NAME"
kind load docker-image k8s-microservices/frontend:local --name "$CLUSTER_NAME"

echo "==> Installing metrics-server (kind's kubelet needs --kubelet-insecure-tls)"
helm repo add metrics-server https://kubernetes-sigs.github.io/metrics-server/ >/dev/null
helm upgrade --install metrics-server metrics-server/metrics-server -n kube-system \
  --set args="{--kubelet-insecure-tls}"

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

echo "==> Installing api (using the locally-loaded image, not ECR)"
helm upgrade --install api "${root_dir}/helm/api" \
  --set image.repository=k8s-microservices/api \
  --set image.tag=local \
  --set db.password="$DB_PASSWORD" \
  --wait --timeout 5m

echo "==> Installing frontend (using the locally-loaded image, not ECR)"
helm upgrade --install frontend "${root_dir}/helm/frontend" \
  --set image.repository=k8s-microservices/frontend \
  --set image.tag=local \
  --wait --timeout 5m

echo
echo "==> Done. Useful next commands:"
echo "  kubectl get pods,hpa"
echo "  kubectl port-forward svc/frontend 8090:80          # then open http://localhost:8090"
echo "  kubectl port-forward -n monitoring svc/monitoring-grafana 3001:80"
echo "  # open http://localhost:3001 (user: admin, password: grafana.adminPassword in"
echo "  # monitoring/values/kube-prometheus-stack-values.yaml, default 'changeme')"
echo "  ./scripts/kind-destroy.sh                            # tear it all down"
