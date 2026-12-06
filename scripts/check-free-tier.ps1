# Pre-flight cost check for Windows PowerShell. Read-only: creates nothing.
# Usage: .\scripts\check-free-tier.ps1 -Region eu-west-3 -Profile cloudshop
param(
    [string]$Region = "eu-west-3",
    [string]$Profile = ""
)

$profileArgs = @()
if ($Profile -ne "") { $profileArgs = @("--profile", $Profile) }

Write-Host "== Account =="
aws sts get-caller-identity @profileArgs --query "[Account,Arn]" --output text

Write-Host "`n== Free Tier eligible instance types in $Region =="
aws ec2 describe-instance-types @profileArgs --region $Region `
    --filters "Name=free-tier-eligible,Values=true" `
    --query "InstanceTypes[*].[InstanceType,MemoryInfo.SizeInMiB,VCpuInfo.DefaultVCpus]" `
    --output text

Write-Host "`n== Are t3.micro / t3.small offered in $Region? =="
aws ec2 describe-instance-type-offerings @profileArgs --region $Region `
    --filters "Name=instance-type,Values=t3.small,t3.micro" `
    --query "InstanceTypeOfferings[*].InstanceType" --output text

Write-Host "`nReminders: public IPv4 is billed per hour, EBS/data transfer/ECR/CloudWatch have limits."
Write-Host "Verify at https://aws.amazon.com/free and Billing console > Free Tier."
