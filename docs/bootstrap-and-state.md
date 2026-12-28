# Bootstrap & Remote State

> **Status:** Not yet applied. `.terraform.lock.hcl` files are already generated and committed; run the steps below locally only after you have an AWS account and CLI credentials.

## The Chicken-and-Egg First Apply

The `bootstrap/` root creates the S3 bucket that stores remote state for `environments/prod/`. Because that bucket does not exist yet on day one, `bootstrap/` uses **local state** for its initial apply:

1. Copy the example variables file (the copy is gitignored):
   ```sh
   cp bootstrap/terraform.tfvars.example bootstrap/terraform.tfvars
   ```
2. Replace the placeholders with your globally unique S3 bucket name and alert email address.
3. Verify `.terraform.lock.hcl` is present in both `bootstrap/` and `environments/prod/` (already generated for `hashicorp/aws` `6.75.0` across 5 platforms).
4. Review and apply locally:
   ```sh
   terraform -chdir=bootstrap init
   terraform -chdir=bootstrap plan
   terraform -chdir=bootstrap apply
   ```
5. Read outputs and configure GitHub Actions repository variables:
   - `TF_STATE_BUCKET` (`target-earth-infra`) ← `state_bucket_name`
   - `AWS_TF_APPLY_ROLE_ARN` (`target-earth-infra`) ← `tf_apply_role_arn`
   - `AWS_TF_PLAN_ROLE_ARN` (`target-earth-infra`) ← `tf_plan_role_arn`
   - `AWS_APP_DEPLOY_ROLE_ARN` (`target-earth`) ← `app_deploy_role_arn`
   - `AWS_BOOTSTRAP_READY` (`target-earth-infra`) ← `"true"` (only **after** bootstrap succeeds)

> Back up `bootstrap/terraform.tfstate` securely or migrate it to remote state later; never commit it to Git.

## S3 Native State Locking (`use_lockfile = true`)

Terraform `>= 1.12` supports native S3 state locking without a DynamoDB lock table:
- `environments/prod/backend.tf` sets `encrypt = true` and `use_lockfile = true`.
- Terraform writes a lock object at `prod/terraform.tfstate.tflock` during operations and deletes it when finished.
- `bucket` is omitted from `backend.tf` and passed at init time via `-backend-config="bucket=..."` so no account-specific bucket name is hardcoded in this public repo.

## Security & Operational Caveats

### `sensitive = true` Still Stores `alert_email` in `.tfstate`
Marking `alert_email` as `sensitive = true` in `bootstrap/variables.tf` only redacts the value from terminal output. Terraform **still stores the plaintext value inside `terraform.tfstate`**. Treat any `.tfstate` file (local or remote) as sensitive data.

### AWS Budget Alarm Caveats
- **Confirm the SNS subscription:** After applying `bootstrap/`, AWS sends a confirmation email to `var.alert_email`. Alerts will **not** be delivered until you click the confirmation link.
- **Refresh latency:** AWS Budgets updates spend metrics up to ~3× per day, not in real time.
- **Forecasted alerts:** AWS needs roughly ~5 weeks of billing history in the account before `FORECASTED` alerts evaluate reliably.

### Scoped Inline Trivy Ignores (`bootstrap/main.tf`)
Two Trivy findings are intentionally waived inline directly above the affected resources (no global `.trivyignore` is used so future resources remain checked):
- **`AWS-0132`** (`aws_s3_bucket_server_side_encryption_configuration.tfstate`): Uses SSE-S3 (`AES256`) instead of a KMS customer-managed key (CMK) to avoid the $1/month fixed CMK fee and stay under the budget target. Revisit if this account ever stores regulated data or requires KMS-level key policy separation.
- **`AWS-0095`** (`aws_sns_topic.cost_alerts`): Intentionally unencrypted because AWS Budgets cannot publish to the AWS-managed `alias/aws/sns` key (its key policy is not editable), and a CMK costs $1/month fixed. Messages contain only spend threshold alerts with no sensitive payloads.

## Cross-OS `.terraform.lock.hcl` Generation

`ci-infra.yml` and `tf-apply.yml` run `terraform init -lockfile=readonly`, so committed `.terraform.lock.hcl` files **must** include checksums for every OS/architecture used by developers and CI (`ubuntu-24.04-arm` uses `linux_arm64`; macOS Apple Silicon uses `darwin_arm64`).

Run these commands locally for both `bootstrap` and `environments/prod`:

```sh
terraform -chdir=bootstrap init -backend=false
terraform -chdir=bootstrap providers lock \
  -platform=darwin_arm64 \
  -platform=darwin_amd64 \
  -platform=linux_arm64 \
  -platform=linux_amd64 \
  -platform=windows_amd64

terraform -chdir=environments/prod init -backend=false
terraform -chdir=environments/prod providers lock \
  -platform=darwin_arm64 \
  -platform=darwin_amd64 \
  -platform=linux_arm64 \
  -platform=linux_amd64 \
  -platform=windows_amd64
```

Then commit both `.terraform.lock.hcl` files to Git before expecting `ci-infra.yml` to pass.

## Local Tooling Note (macOS)
Install Trivy from **`homebrew/core`** (`brew install trivy`), **not** the third-party `aquasecurity/trivy` tap.
