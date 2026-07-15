variable "aws_region" {
  description = "AWS region to deploy into"
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Short name used to prefix/tag all resources"
  type        = string
  default     = "k8s-microservices"
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "cluster_version" {
  description = "EKS control plane (Kubernetes) version"
  type        = string
  default     = "1.29"
}

variable "node_instance_types" {
  description = "Instance types for the managed node group"
  type        = list(string)
  default     = ["t3.medium"]
}

variable "node_group_desired_size" {
  type    = number
  default = 2
}

variable "node_group_min_size" {
  type    = number
  default = 2
}

variable "node_group_max_size" {
  description = "Upper bound nodes can scale to; must be high enough that the cluster autoscaler / HPA-driven pod growth can actually get new nodes"
  type        = number
  default     = 4
}

variable "admin_principal_arns" {
  description = "IAM user/role ARNs granted cluster-admin EKS access entries, in addition to the caller running Terraform"
  type        = list(string)
  default     = []
}
