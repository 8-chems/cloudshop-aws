# CloudShop: step-by-step deployment runbook

*Companion to the README. Follow it top to bottom. Every step says what you should see and what to do if you do not.*

## Read this first

I reviewed the README's deployment path (chapters 8, 9, 13, 14, 15, 16). I could not see the `.tf`, workflow or script files, so anything marked **verify** depends on them: compare with your own copy. Nothing here has been run against a real AWS account.

**You are on Windows**, so every command below is PowerShell (Windows PowerShell 5.1 or PowerShell 7 in Windows Terminal, not `cmd.exe`). The Linux-only helper scripts are replaced by PowerShell equivalents. Commands typed inside an `aws ssm start-session` shell run on the Linux server and are the same for everyone.

You were right: the path has holes. Here is what was missing or risky, and where this runbook fixes it.

| # | Gap in the README | Why it bites | Fixed in |
| --- | --- | --- | --- |
| 1 | No local smoke test before AWS | The Docker images were never built by the author; the first failure would otherwise happen in CI | Phase 0 |
| 2 | Two S3 buckets, only one explained; `backend.hcl` contents never shown | You do not know which step creates which bucket or what to put in the file | "What creates what", Phases 5-6 |
| 3 | Bootstrap and Terraform rely on `AWS_PROFILE` but nothing says to set it in every terminal | New terminal means wrong account or a credentials error | Phase 2 |
| 4 | An IAM admin cannot open Billing or Budgets until the root user allows it | Step 0 of the README fails silently | Phase 1 |
| 5 | GitHub repo must exist with the exact name **before** `terraform apply`; Git push authentication is not covered | OIDC trust is built from `github_repo`; a typo means a refused deployment | Phase 3 |
| 6 | Windows line endings (CRLF) in `.sh` files | Scripts fail on Linux with `bad interpreter` | Phase 3 |
| 7 | The first push to `main` starts a deployment immediately | Every CI fix becomes a failed deploy attempt | Phase 8 |
| 8 | `web_allowed_cidrs` limited to your IP, but the last CD step calls `APP_URL` from a GitHub runner | The runner is blocked, the workflow ends red although the deployment worked | Phases 6 and 9 |
| 9 | Server readiness (SSM online) never checked before the first deploy | Deploy hangs on Pending | Phase 7 |
| 10 | Your home IP changes | You lock yourself out of your own site | Phase 6 |
| 11 | HTTPS with an IP-restricted firewall | Let's Encrypt cannot validate or renew | Phase 11 |
| 12 | Backups and cron never verified | You find out they do not work on the day you need them | Phase 10 |
| 13 | Free plan limits and six-month clock are mentioned, never checked | The account can close or a service can be unavailable | Phase 1 |

## What creates what

This is the map the README lacks. Nothing is skipped if every row below is done by the phase shown.

| Thing | Created by | Phase |
| --- | --- | --- |
| AWS account, MFA, admin user, access key, manual budget | You, in the console | 1 |
| GitHub repository, repository variables | You, on GitHub | 3, 8 |
| **State bucket** `cloudshop-tfstate-...` (holds Terraform's memory) | `terraform/bootstrap` | 5 |
| GitHub OIDC provider | `terraform/bootstrap` | 5 |
| **Data bucket** (`backups/` and `deploy/` bundles) | `terraform/environments/dev` apply | 7 |
| VPC, subnet, security group, Elastic IP, EC2 | environment apply | 7 |
| 3 ECR repositories, IAM roles, alarms, SNS topic, Budget | environment apply | 7 |
| SNS e-mail confirmation | You, clicking the link | 7 |
| Docker images, deploy bundle | GitHub Actions CD | 9 |
| `/opt/cloudshop/.env` with random passwords | The server, at first boot | 7 |
| DNS A record (HTTPS only) | You, at your domain registrar | 11 |

## Values sheet

Copy this somewhere private and fill it in as you go. You will need these values repeatedly.

| Value | Yours |
| --- | --- |
| AWS account id (12 digits) |  |
| Region (README uses `eu-west-3`, Paris) |  |
| AWS profile name | `cloudshop` |
| GitHub `OWNER/REPO`, exact case |  |
| Alert e-mail |  |
| Your public IP (`/32`) |  |
| State bucket name (Phase 5) |  |
| Instance id (Phase 7) |  |
| Data bucket name (Phase 7) |  |
| Elastic IP / `app_url` (Phase 7) |  |
| Role ARN (Phase 7) |  |

---

## Phase 0: Smoke test on your laptop (30 minutes, costs nothing)

The images have never been built by anyone. Find the problems now, where a mistake is free.

```powershell
Copy-Item .env.example .env
notepad .env      # replace every change-me value, save, keep the name exactly .env
```

Generate each random value with this (run it once per secret and paste the result):

```powershell
$b = New-Object byte[] 24; [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($b); -join ($b | ForEach-Object { $_.ToString('x2') })
```

Start **Docker Desktop** first and wait until it says it is running (it uses WSL 2). Then:

```powershell
docker compose up -d --build
docker compose ps
```

**Expect:** all services `healthy` after a few minutes. Open http://localhost, http://localhost/api/docs and http://localhost/dashboard/. Create one customer in the UI and check it appears in the dashboard.

**If it fails:** `docker compose logs --tail=100 <service>`. Fix it here. Then `docker compose down -v` to clean up.

- [ ] Stack healthy locally
- [ ] Customer created and visible in the dashboard

---

## Phase 1: AWS account (45 minutes)

1. **Create the account** at aws.amazon.com (e-mail, card, phone verification). Choose the plan carefully. Open **Billing, Free Tier** and write down which plan you are on and when it ends. On the newer Free plan the account closes after six months unless you upgrade, and only some services are available: **verify** that EC2, ECR, S3, SSM, SNS, CloudWatch and Budgets work in your account (the console will tell you if one is blocked).
2. **Secure the root user.** Sign in as root, open your account name (top right), then Security credentials, then assign an MFA device (authenticator app).
3. **Let IAM users see Billing.** Still as root: account name, Account, find *IAM user and role access to Billing information*, Edit, Activate. Without this your admin user cannot open Budgets (gap 4).
4. **Create your admin identity.** Simplest route: IAM, Users, Create user `cloudshop-admin`, attach the policy `AdministratorAccess` directly, finish. Open the user, Security credentials, enable MFA, then Create access key, choose *Command Line Interface*, and download the CSV. Keep it private: it is the key to your account. (Better but longer: IAM Identity Center with `aws configure sso`.)
5. **Sign out of root.** Do not use it again.
6. **Create a manual safety budget** (signed in as the admin user): Billing, Budgets, Create budget, template *Monthly cost budget*, 10 USD, your e-mail. Then Billing preferences: turn on *Free Tier usage alerts* and *billing alerts*.
7. **Pick the region** in the top-right selector (Paris is `eu-west-3`) and use the same one everywhere below.

- [ ] Root MFA on, IAM billing access on
- [ ] Admin user with MFA and an access key
- [ ] Manual budget created, plan and end date written down

---

## Phase 2: Tools and credentials (20 minutes)

Open **Windows Terminal** (PowerShell) and install the tools with winget:

```powershell
winget install Git.Git
winget install GitHub.cli
winget install Docker.DockerDesktop     # needs WSL 2: accept the prompts, reboot if asked, start it once
winget install Hashicorp.Terraform
winget install Amazon.AWSCLI
```

The **Session Manager plugin** is a separate Windows installer: download it from the AWS documentation page *Install the Session Manager plugin for the AWS CLI* and run it. **Close and reopen the terminal** afterwards so the new programs are found. Then configure and check:

```powershell
aws configure --profile cloudshop      # access key id, secret, region eu-west-3, output json
$env:AWS_PROFILE = "cloudshop"         # this window only
aws sts get-caller-identity            # the 12-digit Account must be YOURS
terraform version                      # 1.10 or newer
session-manager-plugin                 # prints a short success message
```

**Important (gap 3):** `$env:AWS_PROFILE` lasts only for that window. Either re-run it in every new window, or make it permanent once and open a new terminal:

```powershell
[Environment]::SetEnvironmentVariable("AWS_PROFILE", "cloudshop", "User")
```

If you ever see `NoCredentialProviders` or an unexpected account id, this is the cause.

- [ ] `get-caller-identity` shows the right account
- [ ] Terraform 1.10+, plugin installed

---

## Phase 3: GitHub repository and Git (20 minutes)

Do this **before** Terraform, because Terraform builds the deployment trust from the repository name.

1. On GitHub create an **empty** repository (no README, no license). Private is fine. Write its name as `OWNER/REPO`, exact case, in the values sheet.
2. **Authenticate Git.** Easiest: install GitHub CLI and run `gh auth login`. If you use a personal access token instead, it must be allowed to write **Contents and Workflows** (a token without workflow permission is refused when you push `.github/workflows/`).
3. Set your identity once:

```bash
git config --global user.name "Your Name"
git config --global user.email "you@example.com"
```

4. **Prevent line-ending damage (gap 6).** In the project root create `.gitattributes`:

Create it from PowerShell, in the project root (this form writes it without a byte-order mark):

```powershell
@"
* text=auto
*.sh text eol=lf
*.tf text eol=lf
*.yml text eol=lf
Dockerfile text eol=lf
"@ | Set-Content -Encoding ascii .gitattributes
```

If you extracted the archive on Windows, also run `git add --renormalize .` after the first `git add .` in Phase 8.

- [ ] Empty repo exists, `OWNER/REPO` recorded
- [ ] `gh auth status` (or your token) works
- [ ] `.gitattributes` created

---

## Phase 4: Ask AWS what is free for you (5 minutes)

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass   # this window only
Unblock-File .\scripts\*.ps1
.\scripts\check-free-tier.ps1 -Region eu-west-3 -Profile cloudshop
```

Decide the instance type: `t3.small` (2 GiB, recommended) if listed. If not, pick an eligible type with 2 GiB or more, or `t3.micro` (slow but works), or accept billing with `allow_non_free_tier_instance = true`. Write the choice down.

- [ ] Instance type decided

---

## Phase 5: Bootstrap, creates the state bucket (10 minutes)

This creates the **first** S3 bucket (Terraform's memory) and the GitHub trust. It uses local state on purpose.

```bash
cd terraform/bootstrap
terraform init
terraform plan
terraform apply            # type yes
terraform output           # list ALL outputs, then copy the bucket name
```

The README calls the output `state_bucket`; **verify** the real name in the `terraform output` list. Put the bucket name in the values sheet.

| Problem | Fix |
| --- | --- |
| `EntityAlreadyExists` for the OIDC provider | Your account already has a GitHub provider: `terraform apply -var create_github_oidc_provider=false` |
| Bucket name already taken | S3 names are global. Check the bootstrap variables for a name prefix/suffix and change it |
| Credentials error | Phase 2: `AWS_PROFILE` is not set in this terminal |
| Apply stops halfway | Fix the error and run `terraform apply` again: it is safe to repeat |

**Keep the `terraform/bootstrap` folder's local state file safe** (it is git-ignored). Losing it makes the bootstrap hard to destroy later.

- [ ] State bucket exists and its name is recorded
- [ ] OIDC provider exists (created now or already there)

---

## Phase 6: Describe your environment (15 minutes)

```powershell
cd ..\environments\dev
Copy-Item backend.hcl.example backend.hcl
Copy-Item dev.tfvars.example dev.tfvars
```

**`backend.hcl`** tells Terraform where its memory lives. It should end up like this (keep any lines the example already has, change only the values):

```hcl
bucket  = "cloudshop-tfstate-XXXXXXXX"   # the state bucket from Phase 5
key     = "dev/terraform.tfstate"
region  = "eu-west-3"
profile = "cloudshop"
```

Edit both files in VS Code or Notepad and save as **UTF-8**. Do not create them with `>` redirection in Windows PowerShell 5.1: it writes UTF-16 and Terraform cannot read it.

**`dev.tfvars`**: set at least these, and read the comments in the file.

| Variable | Value |
| --- | --- |
| `github_repo` | `OWNER/REPO`, exact case |
| `alert_email` | an inbox you can open now |
| `aws_profile` | `cloudshop` |
| instance type variable | from Phase 4 |
| `web_allowed_cidrs` | see below |

### Decide `web_allowed_cidrs` now (gaps 8 and 10)

The site has no login, so limiting access to your IP is a good idea: `["203.0.113.7/32"]` (use your own public address). Two consequences you must plan for:

Find your public address with:

```powershell
(Invoke-RestMethod https://checkip.amazonaws.com).Trim()
```

1. **GitHub's runner will be blocked.** The last CD step checks `APP_URL` from the internet. With your IP only, that step fails even though the deployment worked. Choose one:
   - **Option A (recommended):** before the first push, open `.github/workflows/cd.yml`, find the step that calls `APP_URL` (**verify**: look for `curl` and `APP_URL`) and add `continue-on-error: true` to that step. The server's own on-host health check still gates the deployment.
   - **Option B:** deploy the first time with `["0.0.0.0/0"]` (empty database, minutes of exposure), then change it to your IP and run `terraform apply` again. This is an in-place change and does not replace the server.
2. **Your IP will change** (home internet, mobile hotspot). If the site stops answering, check your address, update `dev.tfvars`, run `terraform plan` and `apply`.

Then test the code on your machine **before** it matters:

```bash
terraform init -backend-config=backend.hcl
terraform fmt -recursive ../..
terraform validate         # must print: Success! The configuration is valid.
```

Fix any `validate` error now. Keep what `fmt` changed.

- [ ] `backend.hcl` and `dev.tfvars` filled in
- [ ] `web_allowed_cidrs` decision made (A or B)
- [ ] `terraform validate` says Success

---

## Phase 7: Plan, apply, verify the server (20 minutes, billing starts)

```bash
terraform plan -var-file=dev.tfvars -out=tfplan
```

Read it. Expect roughly 33 resources to add, 0 to change, 0 to destroy. Any `-` or `-/+` on a first run is a red flag: stop and ask. If the cost guard refuses the instance type, go back to Phase 4.

```bash
terraform apply tfplan     # THIS creates billable resources
terraform output           # copy every value into the values sheet
```

This step creates the **second** S3 bucket (the data bucket), the ECR repositories, the server and the IAM roles.

**Confirm the e-mail.** AWS sends *Subscription Confirmation*; click the link, or alarms stay silent. Check spam.

**Wait for the server (gap 9).** First boot installs Docker, creates swap and generates passwords: 2 to 4 minutes. Then:

```powershell
aws ssm describe-instance-information --region eu-west-3 --query "InstanceInformationList[].[InstanceId,PingStatus]" --output text
```

You need your instance id with `Online`. Then look inside the server:

```bash
aws ssm start-session --target INSTANCE_ID --region eu-west-3
sudo tail -n 30 /var/log/cloudshop-bootstrap.log
docker --version
sudo ls -l /opt/cloudshop        # the .env file should exist, owner root
exit
```

Everything typed after `start-session` runs on the Linux server until you type `exit`; your PowerShell prompt returns after that.

| Problem | Fix |
| --- | --- |
| Not listed or `ConnectionLost` | Wait 2 more minutes; check the instance is running; check the bootstrap log |
| `TargetNotConnected` on start-session | Session Manager plugin missing (Phase 2) or instance not yet registered |
| Apply fails on one resource | Read the message, fix, run `terraform plan` again, then apply. Partial applies are normal |

- [ ] Apply complete, outputs saved
- [ ] SNS e-mail confirmed
- [ ] Instance `Online` in SSM, `.env` exists on the server

---

## Phase 8: Put the code on GitHub (15 minutes)

**Set the repository variables first.** On GitHub: Settings, Secrets and variables, Actions, **Variables** tab, New repository variable.

| Variable | Value |
| --- | --- |
| `AWS_REGION` | `eu-west-3` (or yours) |
| `AWS_ROLE_ARN` | `terraform output github_role_arn` |
| `PROJECT_ENV` | `cloudshop-dev` |
| `INSTANCE_ID` | `terraform output instance_id` |
| `DATA_BUCKET` | `terraform output data_bucket` |
| `APP_URL` | `terraform output app_url` |
| `DOCKER_PLATFORM` | only if `instance_architecture` says `arm64`: `linux/arm64` |

The output names come from the README; **verify** them against `terraform output`. Variables are not secrets: no AWS key is stored anywhere.

**Push to a side branch first (gap 7).** CI runs on non-main branches and CD runs only on `main`, so you can fix CI problems without triggering failed deployments.

From the project root:

```powershell
git init -b main
git checkout -b first-ci
git add .
git ls-files | Select-String -Pattern "tfvars|tfstate|backend\.hcl|\.env$"     # must print NOTHING
git commit -m "Initial commit"
git remote add origin https://github.com/OWNER/REPO.git
git push -u origin first-ci
```

If the check prints a file, stop: `git rm --cached <file>` and make sure `.gitignore` covers it, then commit again.

Open the **Actions** tab. Wait for the five CI jobs (backend, dashboard, frontend, Terraform, Docker). Fix any red job from its log, commit, push to `first-ci` again. When all are green, publish to `main`:

```bash
git push origin first-ci:main
```

- [ ] Seven variables set
- [ ] Nothing secret in `git ls-files`
- [ ] CI green on `first-ci`

---

## Phase 9: Watch the deployment (10 minutes)

The push to `main` starts CD: CI again, then OIDC login, three image builds pushed to ECR, a bundle uploaded to the data bucket, one SSM command, the on-server health check (up to about 200 seconds), then the public check.

| Symptom | Cause and fix |
| --- | --- |
| `Not authorized to perform sts:AssumeRoleWithWebIdentity` | `github_repo` differs from the real name (case), push was not on `main`, or `AWS_ROLE_ARN` is wrong. Fix `dev.tfvars`, `terraform apply`, re-run |
| Command stays Pending or `InvalidInstanceId` | Server still booting or not Online in SSM (Phase 7). Wait, then **Re-run all jobs** |
| `docker pull` denied or `exec format error` | ECR host or tag mismatch, or ARM vs x86: set `DOCKER_PLATFORM` |
| On-server health check fails | The workflow prints the server logs. Read them; also `docker compose logs` over SSM |
| Only the final public check is red | Expected with an IP-restricted firewall (Option A in Phase 6). Verify yourself in Phase 10 |
| Terraform `fmt -check` red | Run `terraform fmt -recursive` in `terraform/`, commit, push |

- [ ] Deployment finished (the public check may be the only red step, if you chose Option A without the edit)

---

## Phase 10: Verify everything (20 minutes)

1. Open `app_url` in your browser (from the IP you allowed). Create a customer.
2. Read the generated passwords:

```bash
aws ssm start-session --target INSTANCE_ID --region eu-west-3
sudo grep -E 'DASHBOARD_PASSWORD|ADMIN_API_KEY' /opt/cloudshop/.env
exit
```

3. Open `/dashboard/` and log in.
4. Run the health script from your computer:

```powershell
$base = "http://YOUR_IP_ADDRESS"
foreach ($p in "/healthz","/api/health","/","/dashboard/_stcore/health") {
  try { $r = Invoke-WebRequest -UseBasicParsing -TimeoutSec 15 "$base$p"; "OK    $($r.StatusCode)  $p" }
  catch { "FAIL  $p  $($_.Exception.Message)" }
}
```

(`scripts/healthcheck.sh` does the same but needs Git Bash or WSL.)

Four `OK` lines mean it is healthy.

5. Optional demo data, inside the SSM session:

```bash
cd /opt/cloudshop
sudo docker compose -f docker-compose.yml -f docker-compose.prod.yml exec backend python -m app.seed
```

6. **Test the backup now (gap 12).** Inside the session:

```bash
sudo /opt/cloudshop/scripts/backup.sh
sudo crontab -l; ls /etc/cron.d      # confirm the nightly job exists
```

Then from your computer: `aws s3 ls s3://DATA_BUCKET/backups/` must list a `.sql.gz` file. Practise the restore on this dev environment (README chapter 14) while it holds nothing important.

7. Check **Billing, Bills** and **Cost Explorer** tomorrow.

- [ ] Site and dashboard work
- [ ] Health script: four OK
- [ ] Backup file appears in S3

---

## Phase 11: HTTPS (optional, needs a domain)

Plain HTTP sends the dashboard password in clear text. To enable HTTPS follow README chapter 9, step 9 (DNS A record to the Elastic IP, set `DOMAIN` in `/opt/cloudshop/.env`, start with `docker-compose.https.yml`, change `APP_URL` to `https://...`).

**Know the limit (gap 11):** Let's Encrypt must reach your server on port 80 (or 443) to issue **and to renew** the certificate, roughly every 60 days. A site restricted to your IP therefore cannot keep a certificate for long. Choose: leave 80/443 open to the world and add real authentication first (README chapter 17), or stay on HTTP and reach the site only from your allowed IP. This path has not been run by the author; `docker compose logs caddy` explains certificate problems.

---

## Phase 12: Day two

- **Update the app:** commit and push to `main`; CD redeploys. To redeploy without a change, use *Re-run all jobs* in Actions.
- **Change infrastructure:** edit the `.tf` or `.tfvars`, `terraform plan`, read it, `terraform apply`. The pipeline never does this for you.
- **Stop paying:** a running server bills by the hour. When you finish for the day, or for good, follow README chapter 16 in order: back up what you want to keep (`aws s3 sync s3://DATA_BUCKET/backups ./backups-copy`), `terraform destroy` the environment, verify nothing is left, destroy the bootstrap last. Then delete the admin access key in IAM if you no longer need it.
- **Watch the clock:** if you are on the Free plan, note the date the account closes or the credits end.

---

## Master checklist

- [ ] 0\. Local stack healthy
- [ ] 1\. AWS account, MFA, IAM billing access, admin user, manual budget
- [ ] 2\. CLI profile works, `AWS_PROFILE` set in every terminal
- [ ] 3\. GitHub repo created, Git authenticated, `.gitattributes` added
- [ ] 4\. Free Tier check run, instance type chosen
- [ ] 5\. Bootstrap applied, state bucket name recorded
- [ ] 6\. `backend.hcl`, `dev.tfvars`, `web_allowed_cidrs` decision, `validate` passes
- [ ] 7\. Plan read, apply done, e-mail confirmed, SSM Online
- [ ] 8\. Seven variables set, no secrets in Git, CI green on `first-ci`
- [ ] 9\. CD run finished on `main`
- [ ] 10\. Site, passwords, health script, backup verified
- [ ] 11\. HTTPS decision made
- [ ] 12\. You know how to destroy everything (chapter 16)
