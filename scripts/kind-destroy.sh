#!/usr/bin/env bash
# Tears down the local kind cluster created by scripts/kind-deploy.sh.
# Deleting the cluster removes every Helm release with it — no separate
# `helm uninstall` step needed (unlike the real-EKS destroy.sh).
set -euo pipefail

: "${CLUSTER_NAME:=microservices-demo}"

kind delete cluster --name "$CLUSTER_NAME"
