# Architecture (Infrastructure Side)

> **Status:** Scaffold ready. `bootstrap/` has not been applied to AWS yet, and `modules/*` contain `.gitkeep` placeholders only.

## Two-Repository Separation of Duties

| Repository | Responsibility | AWS Trust Scope |
| :--- | :--- | :--- |
| [`viniciusramos11/target-earth`](https://github.com/viniciusramos11/target-earth) | Python geospatial worker, container image build, backfill script, static frontend | `target-earth-app-deploy` role (`main` branch only; policies added in M2/M4) |
| **`viniciusramos11/target-earth-infra`** | Terraform modules, remote state bucket, GitHub OIDC IAM roles, prod root, drift checks | `target-earth-tf-plan` (PRs, read-only state) and `target-earth-tf-apply` (`main`, state RW + lockfile) |

## OIDC Trust Matrix

Zero static AWS access keys are stored in GitHub Secrets. All GitHub Actions workflows authenticate via short-lived OIDC tokens issued by `https://token.actions.githubusercontent.com` (`aud: sts.amazonaws.com`).

> `thumbprint_list` is intentionally omitted from `aws_iam_openid_connect_provider.github` because AWS now trusts GitHub's root CA chain natively for this issuer.

| IAM Role | Trusted `sub` Claim | Current Permissions | Planned Additions |
| :--- | :--- | :--- | :--- |
| `target-earth-tf-plan` | `repo:viniciusramos11/target-earth-infra:pull_request` | `s3:ListBucket` on state bucket; `s3:GetObject` on `prod/terraform.tfstate` | Read-only plan permissions as prod modules land |
| `target-earth-tf-apply` | `repo:viniciusramos11/target-earth-infra:ref:refs/heads/main` | `s3:ListBucket`; `s3:GetObject`/`s3:PutObject` on `prod/terraform.tfstate`; `s3:GetObject`/`s3:PutObject`/`s3:DeleteObject` strictly on `prod/terraform.tfstate.tflock` | Scoped resource management permissions as prod modules land |
| `target-earth-app-deploy` | `repo:viniciusramos11/target-earth:ref:refs/heads/main` | None yet (trust policy only) | M2: ECR push; M4: frontend/output bucket sync if needed |

### Why `s3:DeleteObject` Is Omitted on `.tfstate`
S3 native state locking (`use_lockfile = true`) requires `s3:DeleteObject` on `prod/terraform.tfstate.tflock` so Terraform can release the lock after an apply. Granting `s3:DeleteObject` on `prod/terraform.tfstate` itself is unnecessary and would allow a compromised or misbehaving workflow to delete the active state object.

### Why Direct Apply on `main` Requires GitHub Guardrails
Because `tf-apply.yml` runs `terraform apply -auto-approve` on pushes to `main` (once `vars.AWS_BOOTSTRAP_READY == 'true'`):
- Enable **GitHub Rulesets / Branch Protection** on `main` (require PRs, require `ci-infra.yml` status checks, prevent force pushes and deletion).
- Keep **fork PR workflow approval** enabled so untrusted pull requests cannot execute workflows with IAM trust.
- Pin third-party GitHub Actions to full commit SHAs before production (actions currently using version tags carry `# TODO: Pin to full commit SHA before production.`).

## Cross-Repository Digest Handoff

To prevent drift or silent rollback when Terraform runs:
1. `target-earth` builds the `linux/arm64` Lambda container image on `ubuntu-24.04-arm`, pushes it to ECR, and obtains the immutable `@sha256:<digest>`.
2. `target-earth` updates `environments/prod/image.auto.tfvars.json` in this repository via automated commit or pull request.
3. Merging to `main` triggers `tf-apply.yml`, which applies the new digest through Terraform so Git remains the single source of truth.

`environments/prod/image.auto.tfvars.json` is explicitly exempted in `.gitignore` (`!environments/prod/image.auto.tfvars.json`) while all other `*.tfvars` and `*.tfvars.json` files remain ignored.

## Planned Modules (`modules/*`)

| Module | Milestone | Planned Purpose |
| :--- | :--- | :--- |
| `modules/ecr_worker` | M2 | Private ECR repository with lifecycle policy keeping max 2–3 images. |
| `modules/iam_oidc` | M2+ | Reusable least-privilege IAM policies/roles for app deployment and worker execution. |
| `modules/ingest_pipeline` | M2 / M4 | Containerized `linux/arm64` Lambda (`reserved_concurrent_executions = 1`, short CloudWatch log retention 7–14 days), SQS queue, and SNS subscription to `cirrus-es-prod-publish` (bbox overlap filter). |
| `modules/storage_cdn` | M4 | Private S3 output bucket + CloudFront distribution (`PriceClass_100`) with Origin Access Control (OAC) serving WebP imagery and static `manifests/{aoi}.json`. |
