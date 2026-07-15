#!/usr/bin/env bash
# Builds the api + frontend images and pushes them to the ECR repos Terraform
# created. Run this after `terraform apply` and before `scripts/deploy.sh`.
set -euo pipefail

: "${AWS_REGION:=us-east-1}"
: "${IMAGE_TAG:=latest}"

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root_dir="$(dirname "$script_dir")"

account_id="$(aws sts get-caller-identity --query Account --output text)"
registry="${account_id}.dkr.ecr.${AWS_REGION}.amazonaws.com"

aws ecr get-login-password --region "$AWS_REGION" \
  | docker login --username AWS --password-stdin "$registry"

for svc in api frontend; do
  repo="k8s-microservices/${svc}"
  image="${registry}/${repo}:${IMAGE_TAG}"
  echo "Building ${image}"
  docker build -t "$image" "${root_dir}/apps/${svc}"
  echo "Pushing ${image}"
  docker push "$image"
done

echo
echo "Images pushed. Pass these to helm install, e.g.:"
echo "  --set image.repository=${registry}/k8s-microservices/api --set image.tag=${IMAGE_TAG}"
