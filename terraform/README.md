# Terraform quick reference

The full explanation lives in the main README (chapters 7–9 and 15–16). This file is the
command cheat sheet.

```text
terraform/
├── bootstrap/            # run ONCE: state bucket + GitHub OIDC provider (local state)
├── modules/              # reusable building blocks
│   ├── networking/       # VPC, public subnet, internet gateway (no NAT)
│   ├── security/         # security group: 80/443 public, SSH optional
│   ├── iam/              # EC2 instance role + GitHub OIDC deploy role
│   ├── ecr/              # 3 private repositories + lifecycle policy
│   ├── backups/          # private S3 bucket (backups/, deploy/)
│   ├── ec2/              # the instance, EBS, Elastic IP, first-boot script
│   └── monitoring/       # CloudWatch alarms, SNS, AWS Budget
└── environments/
    ├── dev/              # root module: wires the modules together
    └── prod/
```

## Order of operations

| # | Where | Command | Creates |
|---|-------|---------|---------|
| 1 | `bootstrap/` | `terraform init && terraform apply` | state bucket, OIDC provider |
| 2 | `environments/dev/` | `terraform init -backend-config=backend.hcl` | connects to remote state |
| 3 | `environments/dev/` | `terraform plan -var-file=dev.tfvars -out=tfplan` | nothing (preview) |
| 4 | `environments/dev/` | `terraform apply tfplan` | the infrastructure (**billable**) |

## Linux / macOS

```bash
export AWS_PROFILE=cloudshop
cd terraform/bootstrap && terraform init && terraform plan && terraform apply
cd ../environments/dev
cp backend.hcl.example backend.hcl      # put the bucket name from the bootstrap output
cp dev.tfvars.example dev.tfvars        # edit values
terraform init -backend-config=backend.hcl
terraform plan -var-file=dev.tfvars -out=tfplan
terraform apply tfplan
terraform output
```

## Windows PowerShell

```powershell
$env:AWS_PROFILE = "cloudshop"
cd terraform\bootstrap; terraform init; terraform plan; terraform apply
cd ..\environments\dev
Copy-Item backend.hcl.example backend.hcl      # put the bucket name from the bootstrap output
Copy-Item dev.tfvars.example dev.tfvars        # edit values
terraform init -backend-config=backend.hcl
terraform plan -var-file=dev.tfvars -out=tfplan
terraform apply tfplan
terraform output
```

## Destroy (stops all charges for the environment)

```bash
cd terraform/environments/dev && terraform destroy -var-file=dev.tfvars
# only when you are done with the whole project:
cd ../../bootstrap && terraform destroy    # state bucket has prevent_destroy: see README chapter 16
```
