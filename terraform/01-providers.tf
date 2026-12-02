# STEP 1: Tell Terraform which tools it needs
terraform {
  required_version = ">= 1.11"

  required_providers {
    aws  = { source = "hashicorp/aws", version = "~> 6.59" }
    helm = { source = "hashicorp/helm", version = "~> 3.0" }
    http = { source = "hashicorp/http", version = "~> 3.4" }
  }

  # Terraform's "memory" (state file) is stored in S3
  backend "s3" {
    key          = "formapp/terraform.tfstate"
    region       = "ap-south-1"
    encrypt      = true
    use_lockfile = true # stops two people applying at the same time
  }
}

provider "aws" {
  region = var.region
}

# How Helm logs in to our EKS cluster
provider "helm" {
  kubernetes = {
    host                   = aws_eks_cluster.main.endpoint
    cluster_ca_certificate = base64decode(aws_eks_cluster.main.certificate_authority[0].data)
    exec = {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args        = ["eks", "get-token", "--cluster-name", aws_eks_cluster.main.name, "--region", var.region]
    }
  }
}
