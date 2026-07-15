# Remote state, same pattern as ../../infra-automation/bootstrap: create this
# bucket + DynamoDB lock table once (by hand or with a copy of that bootstrap
# config) before the first `terraform init` here.
terraform {
  backend "s3" {
    bucket         = "k8s-microservices-deployment-tfstate-CHANGEME"
    key            = "eks/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "k8s-microservices-deployment-tf-lock"
    encrypt        = true
  }
}
