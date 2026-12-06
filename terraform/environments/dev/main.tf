terraform {
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.80, < 7.0"
    }
  }

  # Partial configuration: bucket/key/region are supplied at `terraform init`
  # through backend.hcl (see backend.hcl.example). use_lockfile = true gives
  # state locking with S3 alone (Terraform >= 1.10), so no DynamoDB table is needed.
  backend "s3" {}
}

provider "aws" {
  region  = var.region
  profile = var.aws_profile != "" ? var.aws_profile : null

  default_tags {
    tags = {
      Project     = var.project
      Environment = var.environment
      ManagedBy   = "terraform"
    }
  }
}

locals {
  name = "${var.project}-${var.environment}"
}

module "networking" {
  source = "../../modules/networking"
  name   = local.name
}

module "security" {
  source            = "../../modules/security"
  name              = local.name
  vpc_id            = module.networking.vpc_id
  web_allowed_cidrs = var.web_allowed_cidrs
  ssh_allowed_cidrs = var.ssh_allowed_cidrs
}

module "ecr" {
  source = "../../modules/ecr"
  name   = local.name
}

module "backups" {
  source = "../../modules/backups"
  name   = local.name
}

module "iam" {
  source              = "../../modules/iam"
  name                = local.name
  project             = var.project
  ecr_repository_arns = module.ecr.repository_arns
  bucket_arn          = module.backups.bucket_arn
  github_repo         = var.github_repo
  github_branches     = var.github_branches
}

module "ec2" {
  source = "../../modules/ec2"

  name                         = local.name
  project                      = var.project
  region                       = var.region
  subnet_id                    = module.networking.public_subnet_id
  security_group_id            = module.security.security_group_id
  instance_profile_name        = module.iam.instance_profile_name
  instance_type                = var.instance_type
  allow_non_free_tier_instance = var.allow_non_free_tier_instance
  root_volume_gb               = var.root_volume_gb
  ssh_public_key               = var.ssh_public_key
  use_elastic_ip               = var.use_elastic_ip
  backups_bucket               = module.backups.bucket_name
}

module "monitoring" {
  source             = "../../modules/monitoring"
  name               = local.name
  instance_id        = module.ec2.instance_id
  alert_email        = var.alert_email
  monthly_budget_usd = var.monthly_budget_usd
}
