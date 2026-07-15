#!/usr/bin/env bash
# Uninstalls all Helm releases (reverse of deploy.sh). Run this before
# `terraform destroy` in terraform/ — deleting the cluster out from under
# the LoadBalancer Service would otherwise leak the AWS ELB Terraform
# doesn't know about.
set -euo pipefail

helm uninstall frontend || true
helm uninstall api || true
helm uninstall database || true
helm uninstall dashboards -n monitoring || true
helm uninstall monitoring -n monitoring || true

echo
echo "Helm releases removed. Now run, in terraform/:"
echo "  terraform destroy"
