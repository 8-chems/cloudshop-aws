# Bootstrap: resources that must exist BEFORE the dev/prod environments.
#   1. An S3 bucket for Terraform remote state (versioned, encrypted, private).
#   2. The account-wide GitHub Actions OIDC identity provider.
#
# This stack uses LOCAL state on purpose (chicken-and-egg problem: the state
# bucket cannot store its own state before it exists). Keep terraform.tfstate
# of this folder private; it contains no secrets.

terraform {
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.80, < 7.0"
    }
  }
}

provider "aws" {
  region  = var.region
  profile = var.aws_profile != "" ? var.aws_profile : null

  default_tags {
    tags = {
      Project   = var.project
      ManagedBy = "terraform"
      Stack     = "bootstrap"
    }
  }
}

variable "region" {
  description = "AWS region for the state bucket."
  type        = string
  default     = "eu-north-1"
}

variable "aws_profile" {
  description = "Named AWS CLI profile (leave empty to use the default credential chain)."
  type        = string
  default     = ""
}

variable "project" {
  description = "Project name, used as a prefix."
  type        = string
  default     = "cloudshop"
}

variable "create_github_oidc_provider" {
  description = "Create the GitHub OIDC provider. Set to false if your account already has one (only one per account is allowed)."
  type        = bool
  default     = true
}

data "aws_caller_identity" "current" {}

locals {
  state_bucket = "${var.project}-tfstate-${data.aws_caller_identity.current.account_id}"
}

resource "aws_s3_bucket" "tfstate" {
  bucket = local.state_bucket

  # Protects the state of every environment from an accidental `terraform destroy`.
  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_versioning" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "tfstate" {
  bucket                  = aws_s3_bucket.tfstate.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  rule {
    id     = "expire-old-state-versions"
    status = "Enabled"
    filter {}

    noncurrent_version_expiration {
      noncurrent_days = 90
    }
  }
}

resource "aws_iam_openid_connect_provider" "github" {
  count = var.create_github_oidc_provider ? 1 : 0

  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

output "state_bucket" {
  description = "Name of the Terraform state bucket (use it in environments/*/backend.hcl)."
  value       = aws_s3_bucket.tfstate.id
}

output "region" {
  value = var.region
}

output "github_oidc_provider_created" {
  value = var.create_github_oidc_provider
}
