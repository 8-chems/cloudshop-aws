# One private ECR repository per image. Storage is billed per GB-month, so a
# lifecycle policy keeps only the most recent images.

variable "name" {
  type = string
}

variable "repositories" {
  type    = list(string)
  default = ["backend", "frontend", "dashboard"]
}

variable "keep_last_images" {
  type    = number
  default = 5
}

variable "force_delete" {
  description = "Allow `terraform destroy` to delete repositories that still contain images."
  type        = bool
  default     = true
}

resource "aws_ecr_repository" "this" {
  for_each = toset(var.repositories)

  name                 = "${var.name}/${each.value}"
  image_tag_mutability = "MUTABLE"
  force_delete         = var.force_delete

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }
}

resource "aws_ecr_lifecycle_policy" "this" {
  for_each   = aws_ecr_repository.this
  repository = each.value.name

  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep only the last ${var.keep_last_images} images"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = var.keep_last_images
      }
      action = { type = "expire" }
    }]
  })
}

output "repository_urls" {
  value = { for k, r in aws_ecr_repository.this : k => r.repository_url }
}

output "repository_arns" {
  value = [for r in aws_ecr_repository.this : r.arn]
}

output "registry" {
  description = "Registry host, e.g. 123456789012.dkr.ecr.eu-west-3.amazonaws.com"
  value       = split("/", values(aws_ecr_repository.this)[0].repository_url)[0]
}
