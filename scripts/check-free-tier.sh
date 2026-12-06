#!/usr/bin/env bash
# Pre-flight cost check. Read-only: creates nothing, costs nothing.
# Usage: scripts/check-free-tier.sh [region] [profile]
set -euo pipefail
REGION="${1:-eu-west-3}"
PROFILE_ARGS=()
[ -n "${2:-}" ] && PROFILE_ARGS=(--profile "$2")

echo "== Account =="
aws sts get-caller-identity "${PROFILE_ARGS[@]}" --query '[Account,Arn]' --output text

echo
echo "== Free Tier eligible instance types in $REGION (this is what AWS says for YOUR account) =="
aws ec2 describe-instance-types "${PROFILE_ARGS[@]}" --region "$REGION" \
  --filters Name=free-tier-eligible,Values=true \
  --query 'InstanceTypes[*].[InstanceType,MemoryInfo.SizeInMiB,VCpuInfo.DefaultVCpus]' \
  --output text | sort | awk '{printf "  %-16s %6s MiB  %s vCPU\n",$1,$2,$3}'

echo
echo "== Is the default type offered in $REGION? =="
aws ec2 describe-instance-type-offerings "${PROFILE_ARGS[@]}" --region "$REGION" \
  --filters Name=instance-type,Values=t3.small,t3.micro \
  --query 'InstanceTypeOfferings[*].InstanceType' --output text

cat <<'EOF'

Reminders (verify on https://aws.amazon.com/free and the Billing console > Free Tier):
  * Public IPv4 addresses are billed ($0.005/hour each) unless covered by your plan's credits/free hours.
  * EBS gp3 storage, data transfer out, ECR storage above the free amount and CloudWatch beyond the
    free allowances are billed.
  * Run `terraform plan` first: nothing is created until you type `yes` at `terraform apply`.
EOF
