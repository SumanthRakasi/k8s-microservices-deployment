# Official registry module rather than hand-rolled EKS (see README) — the
# control-plane IAM role, node IAM role/instance profile, cluster security
# group rules, and OIDC provider are all boilerplate that this module gets
# right so we don't have to re-derive it.
module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 20.31"

  cluster_name    = local.cluster_name
  cluster_version = var.cluster_version

  vpc_id                   = module.vpc.vpc_id
  subnet_ids               = module.vpc.private_subnets
  control_plane_subnet_ids = module.vpc.private_subnets

  # Demo convenience: public endpoint reachable from anywhere. For a real
  # production cluster, restrict `cluster_endpoint_public_access_cidrs` to
  # known office/VPN CIDRs or set this false and connect via a bastion/VPN
  # (see README "Hardening ideas").
  cluster_endpoint_public_access = true

  # EKS API authentication mode (access entries) rather than the legacy
  # aws-auth ConfigMap — current best practice, avoids a second interface
  # for granting cluster access.
  authentication_mode                      = "API"
  enable_cluster_creator_admin_permissions = true

  access_entries = {
    for arn in var.admin_principal_arns : arn => {
      principal_arn = arn
      policy_associations = {
        admin = {
          policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
          access_scope = {
            type = "cluster"
          }
        }
      }
    }
  }

  cluster_addons = {
    coredns    = {}
    kube-proxy = {}
    vpc-cni    = {}
    # HPA (kubectl HorizontalPodAutoscaler) needs metrics-server for CPU/memory
    # metrics; AWS ships it as a managed addon so we don't Helm-install it.
    metrics-server = {}
    aws-ebs-csi-driver = {
      service_account_role_arn = module.ebs_csi_irsa.iam_role_arn
    }
  }

  eks_managed_node_groups = {
    default = {
      instance_types = var.node_instance_types
      min_size       = var.node_group_min_size
      max_size       = var.node_group_max_size
      desired_size   = var.node_group_desired_size
      capacity_type  = "ON_DEMAND"
    }
  }
}

# IRSA role for the EBS CSI driver addon — Postgres's PVC needs dynamic EBS
# volume provisioning, which requires the driver to assume an IAM role scoped
# to EC2 volume actions (not the node's own IAM role).
module "ebs_csi_irsa" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts-eks"
  version = "~> 5.44"

  role_name             = "${var.project_name}-ebs-csi-irsa"
  attach_ebs_csi_policy = true

  oidc_providers = {
    main = {
      provider_arn               = module.eks.oidc_provider_arn
      namespace_service_accounts = ["kube-system:ebs-csi-controller-sa"]
    }
  }
}
