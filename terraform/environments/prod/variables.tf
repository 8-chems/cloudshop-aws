variable "region" {
  description = "AWS region. Pick one close to your users; prices differ slightly per region."
  type        = string
  default     = "eu-west-3"
}

variable "aws_profile" {
  description = "Named AWS CLI profile (empty = default credential chain)."
  type        = string
  default     = ""
}

variable "project" {
  type    = string
  default = "cloudshop"
}

variable "environment" {
  type    = string
  default = "prod"
}

variable "instance_type" {
  description = "EC2 type. 5 containers need ~2 GiB RAM, hence t3.small. Verify eligibility: scripts/check-free-tier.sh"
  type        = string
  default     = "t3.small"
}

variable "allow_non_free_tier_instance" {
  description = "Set to true ONLY if you accept being billed for a non-Free-Tier instance type."
  type        = bool
  default     = false
}

variable "root_volume_gb" {
  type    = number
  default = 30
}

variable "use_elastic_ip" {
  type    = bool
  default = true
}

variable "web_allowed_cidrs" {
  description = "Who may reach HTTP/HTTPS. The app has NO login, so restrict this to your own IP, e.g. [\"203.0.113.7/32\"], until you add authentication."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "ssh_allowed_cidrs" {
  description = "Your public IP as a /32 to enable SSH, e.g. [\"203.0.113.7/32\"]. Empty keeps port 22 closed."
  type        = list(string)
  default     = []
}

variable "ssh_public_key" {
  description = "Contents of your .pub key (optional; only needed for SSH)."
  type        = string
  default     = ""
}

variable "github_repo" {
  description = "owner/repo allowed to deploy through OIDC. Empty = no GitHub role."
  type        = string
  default     = ""
}

variable "github_branches" {
  type    = list(string)
  default = ["main"]
}

variable "alert_email" {
  description = "Receives CloudWatch alarms and budget alerts. Empty = skip monitoring resources."
  type        = string
  default     = ""
}

variable "monthly_budget_usd" {
  type    = number
  default = 20
}
