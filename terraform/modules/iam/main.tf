# IAM, least privilege:
#  * EC2 instance role: SSM Session Manager/Run Command, pull from the project's ECR
#    repositories, read deploy bundles and write backups in ONE S3 bucket.
#  * GitHub Actions role (OIDC, no long-lived keys): push images to those ECR
#    repositories, upload the deploy bundle, and run an SSM command on instances
#    tagged with this project.

variable "name" {
  type = string
}

variable "project" {
  description = "Value of the Project tag used to scope SSM SendCommand."
  type        = string
}

variable "ecr_repository_arns" {
  type = list(string)
}

variable "bucket_arn" {
  type = string
}

variable "github_repo" {
  description = "GitHub repository allowed to deploy, as \"owner/repo\". Empty = do not create the GitHub role."
  type        = string
  default     = ""
}

variable "github_branches" {
  description = "Branches whose workflows may assume the deploy role."
  type        = list(string)
  default     = ["main"]
}

variable "create_github_role" {
  type    = bool
  default = true
}

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

# ---------------- EC2 instance role ----------------
data "aws_iam_policy_document" "ec2_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "instance" {
  name               = "${var.name}-instance"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

resource "aws_iam_role_policy_attachment" "ssm_core" {
  role       = aws_iam_role.instance.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

data "aws_iam_policy_document" "instance_inline" {
  statement {
    sid       = "EcrLogin"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  statement {
    sid = "EcrPull"
    actions = [
      "ecr:BatchGetImage",
      "ecr:GetDownloadUrlForLayer",
      "ecr:BatchCheckLayerAvailability",
    ]
    resources = var.ecr_repository_arns
  }

  statement {
    sid       = "ReadDeployBundles"
    actions   = ["s3:GetObject"]
    resources = ["${var.bucket_arn}/deploy/*"]
  }

  statement {
    sid       = "WriteBackups"
    actions   = ["s3:PutObject", "s3:GetObject"]
    resources = ["${var.bucket_arn}/backups/*"]
  }

  statement {
    sid       = "ListBackups"
    actions   = ["s3:ListBucket"]
    resources = [var.bucket_arn]
  }
}

resource "aws_iam_role_policy" "instance" {
  name   = "${var.name}-instance-inline"
  role   = aws_iam_role.instance.id
  policy = data.aws_iam_policy_document.instance_inline.json
}

resource "aws_iam_instance_profile" "instance" {
  name = "${var.name}-instance"
  role = aws_iam_role.instance.name
}

# ---------------- GitHub Actions role (OIDC) ----------------
data "aws_iam_openid_connect_provider" "github" {
  count = var.create_github_role && var.github_repo != "" ? 1 : 0
  url   = "https://token.actions.githubusercontent.com"
}

data "aws_iam_policy_document" "github_assume" {
  count = var.create_github_role && var.github_repo != "" ? 1 : 0

  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [data.aws_iam_openid_connect_provider.github[0].arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = [for b in var.github_branches : "repo:${var.github_repo}:ref:refs/heads/${b}"]
    }
  }
}

resource "aws_iam_role" "github" {
  count = var.create_github_role && var.github_repo != "" ? 1 : 0

  name                 = "${var.name}-github-deploy"
  assume_role_policy   = data.aws_iam_policy_document.github_assume[0].json
  max_session_duration = 3600
}

data "aws_iam_policy_document" "github_permissions" {
  count = var.create_github_role && var.github_repo != "" ? 1 : 0

  statement {
    sid       = "EcrLogin"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  statement {
    sid = "EcrPush"
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:BatchGetImage",
      "ecr:CompleteLayerUpload",
      "ecr:GetDownloadUrlForLayer",
      "ecr:InitiateLayerUpload",
      "ecr:PutImage",
      "ecr:UploadLayerPart",
    ]
    resources = var.ecr_repository_arns
  }

  statement {
    sid       = "UploadDeployBundle"
    actions   = ["s3:PutObject"]
    resources = ["${var.bucket_arn}/deploy/*"]
  }

   # The command document is AWS-owned and has no tags, so it needs its own statement.
  statement {
    sid       = "RunDeployCommandDocument"
    actions   = ["ssm:SendCommand"]
    resources = ["arn:aws:ssm:${data.aws_region.current.name}::document/AWS-RunShellScript"]
  }

  statement {
    sid       = "RunDeployCommandInstance"
    actions   = ["ssm:SendCommand"]
    resources = ["arn:aws:ec2:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:instance/*"]
    condition {
      test     = "StringEquals"
      variable = "ssm:resourceTag/Project"
      values   = [var.project]
    }
  }
  
  statement {
    sid       = "ReadCommandResult"
    actions   = ["ssm:GetCommandInvocation", "ssm:ListCommandInvocations"]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "github" {
  count = var.create_github_role && var.github_repo != "" ? 1 : 0

  name   = "${var.name}-github-deploy"
  role   = aws_iam_role.github[0].id
  policy = data.aws_iam_policy_document.github_permissions[0].json
}

output "instance_profile_name" {
  value = aws_iam_instance_profile.instance.name
}

output "github_role_arn" {
  description = "Put this in the AWS_ROLE_ARN GitHub repository variable."
  value       = try(aws_iam_role.github[0].arn, "")
}
