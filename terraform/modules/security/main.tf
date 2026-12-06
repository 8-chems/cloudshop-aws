# Security group for the single EC2 host.
# Public:  80 (HTTP) and 443 (HTTPS) only.
# Private: 5432 (PostgreSQL), 3000 (Next.js), 8000 (FastAPI), 8501 (Streamlit) are NOT opened.
# SSH (22) is closed unless you list CIDRs in ssh_allowed_cidrs. SSM Session Manager
# needs no inbound port at all and is the default admin path.

variable "name" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "web_allowed_cidrs" {
  description = "CIDR blocks allowed to reach HTTP/HTTPS. Default: the whole internet. Narrow to your own /32 while the app has no authentication."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "ssh_allowed_cidrs" {
  description = "CIDR blocks allowed to SSH (e.g. [\"203.0.113.7/32\"]). Empty list = SSH closed."
  type        = list(string)
  default     = []

  validation {
    condition     = !contains(var.ssh_allowed_cidrs, "0.0.0.0/0")
    error_message = "Refusing to open SSH to the whole internet. Use your own /32 address."
  }
}

resource "aws_security_group" "app" {
  name        = "${var.name}-app"
  description = "CloudShop single-host: HTTP/HTTPS public, SSH optional"
  vpc_id      = var.vpc_id

  tags = { Name = "${var.name}-app" }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_ingress_rule" "http" {
  for_each = toset(var.web_allowed_cidrs)

  security_group_id = aws_security_group.app.id
  description       = "HTTP (Nginx, redirect/ACME)"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = each.value
}

resource "aws_vpc_security_group_ingress_rule" "https" {
  for_each = toset(var.web_allowed_cidrs)

  security_group_id = aws_security_group.app.id
  description       = "HTTPS (Caddy/Nginx with TLS)"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = each.value
}

resource "aws_vpc_security_group_ingress_rule" "ssh" {
  for_each = toset(var.ssh_allowed_cidrs)

  security_group_id = aws_security_group.app.id
  description       = "SSH from an allow-listed address"
  ip_protocol       = "tcp"
  from_port         = 22
  to_port           = 22
  cidr_ipv4         = each.value
}

resource "aws_vpc_security_group_egress_rule" "all" {
  security_group_id = aws_security_group.app.id
  description       = "Outbound (package installs, ECR, S3, SSM)"
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

output "security_group_id" {
  value = aws_security_group.app.id
}
