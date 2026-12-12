# ShopOps - AWS foundation adapted for AWS Academy Learner Lab
# (existing LabRole only, no IAM resources created, no NAT Gateway)

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.80"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.4"
    }
  }

  # Values come from backend.hcl, written by scripts/bootstrap.sh
  backend "s3" {}
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project   = "shopops"
      ManagedBy = "terraform"
    }
  }
}

data "aws_caller_identity" "current" {}
data "aws_iam_role" "lab_role" { name = "LabRole" }
