# Lightweight monitoring and cost guard rails.
#  * CloudWatch alarms on EC2 basic metrics (the first 10 alarms are free).
#  * SNS email notifications (first 1,000 emails/month are free).
#  * An AWS Budget with e-mail alerts (the first 2 budgets are free).
# Detailed monitoring, custom metrics and CloudWatch Logs ingestion are NOT used
# because they are billed per metric / per GB.

variable "name" {
  type = string
}

variable "instance_id" {
  type = string
}

variable "alert_email" {
  description = "Address that receives alarm and budget notifications. Empty = monitoring resources are skipped."
  type        = string
  default     = ""
}

variable "monthly_budget_usd" {
  type    = number
  default = 10
}

data "aws_region" "current" {}

locals {
  enabled = var.alert_email != ""
}

resource "aws_sns_topic" "alerts" {
  count = local.enabled ? 1 : 0
  name  = "${var.name}-alerts"
}

resource "aws_sns_topic_subscription" "email" {
  count     = local.enabled ? 1 : 0
  topic_arn = aws_sns_topic.alerts[0].arn
  protocol  = "email"
  endpoint  = var.alert_email
}

# Auto-recover the instance when the underlying AWS hardware fails.
resource "aws_cloudwatch_metric_alarm" "system_status" {
  count = local.enabled ? 1 : 0

  alarm_name          = "${var.name}-system-status-check"
  alarm_description   = "EC2 system status check failed: recover the instance."
  namespace           = "AWS/EC2"
  metric_name         = "StatusCheckFailed_System"
  statistic           = "Maximum"
  comparison_operator = "GreaterThanThreshold"
  threshold           = 0
  period              = 60
  evaluation_periods  = 2
  dimensions          = { InstanceId = var.instance_id }
  alarm_actions = [
    aws_sns_topic.alerts[0].arn,
    "arn:aws:automate:${data.aws_region.current.name}:ec2:recover",
  ]
}

resource "aws_cloudwatch_metric_alarm" "instance_status" {
  count = local.enabled ? 1 : 0

  alarm_name          = "${var.name}-instance-status-check"
  alarm_description   = "EC2 instance status check failed (OS-level problem)."
  namespace           = "AWS/EC2"
  metric_name         = "StatusCheckFailed_Instance"
  statistic           = "Maximum"
  comparison_operator = "GreaterThanThreshold"
  threshold           = 0
  period              = 60
  evaluation_periods  = 3
  dimensions          = { InstanceId = var.instance_id }
  alarm_actions       = [aws_sns_topic.alerts[0].arn]
}

resource "aws_cloudwatch_metric_alarm" "cpu_high" {
  count = local.enabled ? 1 : 0

  alarm_name          = "${var.name}-cpu-high"
  alarm_description   = "CPU above 80% for 15 minutes."
  namespace           = "AWS/EC2"
  metric_name         = "CPUUtilization"
  statistic           = "Average"
  comparison_operator = "GreaterThanThreshold"
  threshold           = 80
  period              = 300
  evaluation_periods  = 3
  dimensions          = { InstanceId = var.instance_id }
  alarm_actions       = [aws_sns_topic.alerts[0].arn]
}

resource "aws_budgets_budget" "monthly" {
  count = local.enabled ? 1 : 0

  name         = "${var.name}-monthly"
  budget_type  = "COST"
  limit_amount = tostring(var.monthly_budget_usd)
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 50
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = [var.alert_email]
  }

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 80
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = [var.alert_email]
  }

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 100
    threshold_type             = "PERCENTAGE"
    notification_type          = "FORECASTED"
    subscriber_email_addresses = [var.alert_email]
  }
}

output "sns_topic_arn" {
  value = try(aws_sns_topic.alerts[0].arn, "")
}
