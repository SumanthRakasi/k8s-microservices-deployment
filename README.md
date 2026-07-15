# Kubernetes Microservices Deployment

Provisions a production-like AWS EKS cluster with Terraform and deploys a
3-service microservices app (frontend, API, database) onto it with Helm,
with HPA-driven autoscaling, liveness/readiness probes, and a Prometheus +
Grafana monitoring stack with a custom dashboard.

**Everything here can be exercised for free.** [`scripts/kind-deploy.sh`](scripts/kind-deploy.sh)
stands up the same Helm charts, HPA, probes, and monitoring stack on a local
`kind` cluster (Kubernetes-in-Docker) — no AWS account, no cost. This is how
the Kubernetes side of this project was actually verified end-to-end; see
[Free local verification](#free-local-verification-kind-no-aws-account-needed)
below. Only `terraform apply` (a real EKS control plane) costs money, and it's
entirely optional if the goal is to see the app and cluster mechanics working.

## Architecture

```
                              Internet
                                 |
                          LoadBalancer (NLB)
                                 |
                        +--------+--------+
                        |    frontend     |  nginx, static HTML/JS
                        |  (2-6 pods,HPA) |  proxies /api/* -> api Service
                        +--------+--------+
                                 |
                                 v
                        +-----------------+
                        |       api       |  Node/Express
                        |  (2-6 pods,HPA) |  /health /ready /api/items /metrics
                        +--------+--------+
                                 |
                                 v
                        +-----------------+
                        |    database     |  Postgres, StatefulSet + PVC
                        |   (1 replica)   |
                        +-----------------+

  Prometheus (kube-prometheus-stack) scrapes pod/node metrics + api's
  /metrics via a ServiceMonitor. Grafana renders a custom dashboard
  (CPU, memory, pod health, request latency) auto-loaded from a ConfigMap.

  All of the above runs inside an EKS cluster: private subnets across 3 AZs,
  a managed node group, 1 NAT gateway for egress, ECR repos for the app
  images.
```

- **VPC + EKS via the official `terraform-aws-modules` registry modules**,
  not hand-rolled — unlike [infra-automation](../infra-automation), which
  deliberately hand-rolls its simpler EC2/RDS 3-tier VPC as a learning
  exercise. EKS's IAM/OIDC/security-group wiring is enough boilerplate that
  real-world Terraform for EKS essentially never hand-rolls it; using the
  maintained modules **is** the production-like practice here.
- **Terraform provisions infra only** (VPC, EKS control plane + managed node
  group, ECR repos, EKS addons). **Helm installs everything that runs inside
  the cluster** (monitoring stack, the 3 app charts) via
  [`scripts/deploy.sh`](scripts/deploy.sh) — the same
  Terraform-provisions/Ansible-configures split infra-automation uses, and it
  avoids Terraform's Kubernetes/Helm-provider auth headaches.
- **Database is Postgres on a StatefulSet + PVC**, not RDS — this project is
  about deploying a stateful service *with Kubernetes*, and infra-automation
  already covers the RDS story.
- **Monitoring is the real `kube-prometheus-stack` Helm chart**
  (prometheus-community), configured with a values file, not a hand-rolled
  Prometheus/Grafana deployment. The custom dashboard is a hand-written
  Grafana JSON model shipped as a labeled ConfigMap that Grafana's sidecar
  auto-loads — no manual "import dashboard" step.

## Repository structure

```
terraform/                          # infra only
  vpc.tf, eks.tf, ecr.tf             # terraform-aws-modules/{vpc,eks}/aws + ECR repos
  variables.tf, outputs.tf, backend.tf, terraform.tfvars.example
apps/
  api/                               # Node/Express: /health /ready /api/items /metrics
  frontend/                          # static HTML/JS + nginx, proxies /api -> api
helm/
  database/                          # Postgres StatefulSet + PVC + init SQL
  api/                                # Deployment + Service + HPA + ServiceMonitor
  frontend/                            # Deployment + Service (LoadBalancer) + HPA
  monitoring-dashboards/                # ConfigMap wrapping the custom Grafana dashboard
monitoring/values/                        # kube-prometheus-stack values file
docker-compose.yml                          # local smoke test, no AWS/K8s needed
kind-config.yaml                              # free local cluster (2 nodes)
scripts/
  build_and_push.sh                          # build + push images to ECR (AWS path)
  deploy.sh                                    # helm install everything onto EKS (AWS path)
  destroy.sh                                     # helm uninstall everything (AWS path)
  kind-deploy.sh                                  # build, load, and helm-install everything onto kind (free path)
  kind-destroy.sh                                   # delete the kind cluster (free path)
```

## Prerequisites

**Free local path** (recommended first): Docker, `kind`, `helm` >= 3.10,
`kubectl`. No AWS account needed.

**Real AWS path**: all of the above, plus an AWS account, the AWS CLI
configured (`aws configure`), enough IAM permissions to create VPCs, EKS
clusters, EC2 instances/ASGs, IAM roles, and ECR repos, and Terraform >= 1.7.

## Local smoke test (application code only, no Kubernetes)

The fastest check — just the 3 containers via docker-compose, no cluster at all:
```bash
docker compose up --build
curl http://localhost:3000/health
curl http://localhost:3000/api/items
# open http://localhost:8081 in a browser
```

## Free local verification (kind, no AWS account needed)

The full Kubernetes path — same Helm charts, HPA, probes, and monitoring
stack as real EKS, running on a local `kind` cluster instead:
```bash
./scripts/kind-deploy.sh
kubectl get pods,hpa
kubectl port-forward svc/frontend 8090:80          # then open http://localhost:8090
kubectl port-forward -n monitoring svc/monitoring-grafana 3001:80
# open http://localhost:3001 (admin / changeme, or whatever DB_PASSWORD/
# grafana.adminPassword you set) — "Microservices Overview" dashboard is
# pre-loaded and showing real CPU/memory/latency data
```

This installs `metrics-server`, the real `kube-prometheus-stack` chart, the
custom dashboard, and all 3 app charts onto a 2-node `kind` cluster, using
locally-built images (`kind load docker-image`, no registry/push involved).
Tear down with:
```bash
./scripts/kind-destroy.sh
```

## Setup (real AWS EKS — costs money, see Cost notes below)

1. **Bootstrap remote state** (once) — create an S3 bucket + DynamoDB table
   and update `terraform/backend.tf` to point at them (same approach as
   [infra-automation's bootstrap](../infra-automation/README.md#setup)).

2. **Provision the cluster**:
   ```bash
   cd terraform
   cp terraform.tfvars.example terraform.tfvars   # edit as needed
   terraform init
   terraform apply
   ```
   Expect 10-15 minutes — EKS control planes are slow to create. Note the
   `cluster_name` and `ecr_repository_urls` outputs.

3. **Build and push the app images**:
   ```bash
   cd ..
   AWS_REGION=us-east-1 ./scripts/build_and_push.sh
   ```

4. **Deploy monitoring + the 3 app charts**:
   ```bash
   CLUSTER_NAME=$(terraform -chdir=terraform output -raw cluster_name) \
   DB_PASSWORD='something-strong' \
   ./scripts/deploy.sh
   ```

5. **Verify**:
   ```bash
   kubectl get pods
   kubectl get svc frontend        # wait for an external IP/hostname
   curl http://<frontend-external-ip>/
   kubectl get hpa
   kubectl port-forward -n monitoring svc/monitoring-grafana 3000:80
   # open http://localhost:3000 (user: admin, password: whatever you set),
   # dashboard "Microservices Overview" is pre-loaded
   ```

## Teardown

```bash
./scripts/destroy.sh
cd terraform
terraform destroy
```
Uninstall the Helm releases *before* destroying the cluster — the frontend's
`LoadBalancer` Service provisions a real AWS ELB that Terraform doesn't know
about, and deleting the cluster out from under it leaks the ELB.

## Cost notes

Unlike infra-automation, **the real-EKS path has no free-tier option**: the
EKS control plane is billed at a flat ~$0.10/hr regardless of usage, and
t3.medium nodes plus the NAT gateway add further per-hour cost. Expect
roughly $3-5/day while the cluster is up. Destroy it when not actively
demoing — or just use the `kind` path above, which is free and exercises the
same Helm charts, HPA, probes, and monitoring stack.

## Hardening ideas (not implemented here, but worth knowing)

- **Cluster Autoscaler or Karpenter**: HPA scales pod *replicas* against
  existing node capacity; it doesn't add nodes. Without a node autoscaler,
  the node group's `max_size` is a hard ceiling on how far HPA can actually
  scale before pods go `Pending`.
- **AWS Load Balancer Controller + Ingress**: currently each of frontend's
  replicas sits behind a single `LoadBalancer` Service (one NLB). A real
  deployment would use an ALB Ingress with host/path routing, TLS via ACM,
  and WAF in front.
- **Private API endpoint**: `cluster_endpoint_public_access = true` is a demo
  convenience; production clusters typically restrict this to a VPN/bastion
  CIDR or disable it entirely in favor of a private endpoint.
- **Network policies**: nothing currently stops any pod from reaching any
  other pod. A `NetworkPolicy` restricting frontend -> api -> database traffic
  (and denying database -> anything) would be the next step.
- **Secrets management**: DB credentials go in via `--set db.password=...` /
  Helm-created Secrets today; a real deployment would use External Secrets
  Operator or Sealed Secrets against AWS Secrets Manager/SSM instead.
