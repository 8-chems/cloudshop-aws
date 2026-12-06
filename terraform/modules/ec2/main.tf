# The single application host: EC2 + Docker + Docker Compose.

variable "name" {
  type = string
}

variable "project" {
  type = string
}

variable "region" {
  type = string
}

variable "subnet_id" {
  type = string
}

variable "security_group_id" {
  type = string
}

variable "instance_profile_name" {
  type = string
}

variable "instance_type" {
  description = "Check eligibility with scripts/check-free-tier.sh before choosing."
  type        = string
  default     = "t3.small"
}

variable "allow_non_free_tier_instance" {
  description = "Cost guard. false = plan fails if the instance type is NOT Free Tier eligible for this account."
  type        = bool
  default     = false
}

variable "root_volume_gb" {
  type    = number
  default = 20
}

variable "swap_gb" {
  description = "Swap file size; protects small instances from out-of-memory kills."
  type        = number
  default     = 2
}

variable "ssh_public_key" {
  description = "Optional SSH public key. Empty = no key pair (use SSM Session Manager)."
  type        = string
  default     = ""
}

variable "use_elastic_ip" {
  description = "Attach an Elastic IP so the address survives stop/start. Billed like any public IPv4."
  type        = bool
  default     = true
}

variable "backups_bucket" {
  type = string
}

variable "compose_version" {
  type    = string
  default = "v2.32.4"
}

data "aws_ec2_instance_type" "this" {
  instance_type = var.instance_type
}

locals {
  is_arm        = contains(data.aws_ec2_instance_type.this.supported_architectures, "arm64")
  ami_parameter = local.is_arm ? "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64" : "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

data "aws_ssm_parameter" "ami" {
  name = local.ami_parameter
}

resource "aws_key_pair" "this" {
  count      = var.ssh_public_key != "" ? 1 : 0
  key_name   = "${var.name}-key"
  public_key = var.ssh_public_key
}

resource "aws_instance" "app" {
  ami                    = data.aws_ssm_parameter.ami.value
  instance_type          = var.instance_type
  subnet_id              = var.subnet_id
  vpc_security_group_ids = [var.security_group_id]
  iam_instance_profile   = var.instance_profile_name
  key_name               = var.ssh_public_key != "" ? aws_key_pair.this[0].key_name : null
  monitoring             = false # basic 5-minute metrics are free; detailed monitoring is billed

  user_data = templatefile("${path.module}/user_data.sh.tftpl", {
    region          = var.region
    bucket          = var.backups_bucket
    compose_version = var.compose_version
    swap_gb         = var.swap_gb
  })

  # Never replace the instance (and lose the database volume) just because a
  # newer AMI was published or the bootstrap script changed.
  user_data_replace_on_change = false

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required" # IMDSv2 only
    http_put_response_hop_limit = 2          # containers may reach IMDS (ECR login)
  }

  root_block_device {
    volume_type           = "gp3"
    volume_size           = var.root_volume_gb
    encrypted             = true
    delete_on_termination = true
  }

  tags = {
    Name    = "${var.name}-app"
    Project = var.project
  }

  lifecycle {
    ignore_changes = [ami, user_data]

    precondition {
      condition     = data.aws_ec2_instance_type.this.free_tier_eligible || var.allow_non_free_tier_instance
      error_message = "Instance type ${var.instance_type} is NOT Free Tier eligible and will be billed. Pick an eligible type (see scripts/check-free-tier.sh) or set allow_non_free_tier_instance = true to accept the cost."
    }
  }
}

resource "aws_eip" "app" {
  count    = var.use_elastic_ip ? 1 : 0
  instance = aws_instance.app.id
  domain   = "vpc"

  tags = { Name = "${var.name}-eip" }
}

output "instance_id" {
  value = aws_instance.app.id
}

output "public_ip" {
  value = var.use_elastic_ip ? aws_eip.app[0].public_ip : aws_instance.app.public_ip
}

output "public_dns" {
  value = aws_instance.app.public_dns
}

output "architecture" {
  value = local.is_arm ? "arm64" : "x86_64"
}

output "instance_arn" {
  value = aws_instance.app.arn
}
