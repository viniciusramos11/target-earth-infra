# target-earth-infra

Infrastructure-as-Code repository for **Target Earth**, managing AWS `us-west-2` remote state, GitHub Actions OIDC IAM roles, cost guardrails, and production serverless resources via Terraform.

> **Status:** Scaffold ready with `.terraform.lock.hcl` files generated and committed for both `bootstrap/` and `environments/prod/`. AWS bootstrap has **not** been applied yet, and `modules/*` are placeholders (`.gitkeep`).

Application code, geospatial worker, backfill script, and static frontend live in the sibling repository: [`viniciusramos11/target-earth`](https://github.com/viniciusramos11/target-earth).

## Repository Layout

```text
.
├── .github/workflows/
│   ├── ci-infra.yml               # fmt, validate, tflint, Trivy config scan (ARM64)
│   └── tf-apply.yml               # Gated prod apply on push to main (OIDC)
├── .gitattributes                 # LF line-ending rules
├── .gitignore                     # Ignores tfstate/tfvars except image.auto.tfvars.json
├── .tflint.hcl                    # Local modules + terraform recommended + aws 0.50.0
├── bootstrap/                     # Local-first state bucket, OIDC provider, roles, budget
│   ├── main.tf
│   ├── outputs.tf
│   ├── terraform.tfvars.example
│   ├── variables.tf
│   └── versions.tf
├── docs/
│   ├── architecture.md            # Two-repo split, OIDC matrix, digest handoff, modules
│   ├── bootstrap-and-state.md     # First local apply, S3 locking, lockfile generation
│   └── terraform-004-map.md       # Terraform Associate (004) objective mapping
├── environments/prod/             # Prod root skeleton (S3 backend + image_digest var)
│   ├── backend.tf
│   ├── image.auto.tfvars.json
│   ├── main.tf
│   └── versions.tf
├── modules/                       # Planned resource modules (M2–M4)
│   ├── ecr_worker/.gitkeep
│   ├── iam_oidc/.gitkeep
│   ├── ingest_pipeline/.gitkeep
│   └── storage_cdn/.gitkeep
└── README.md
```

## Required GitHub Actions Repository Variables

Set these **after** applying `bootstrap/` locally:

| Variable | Repository | Value Source |
| :--- | :--- | :--- |
| `AWS_BOOTSTRAP_READY` | `target-earth-infra` | Set to `true` only after bootstrap succeeds (gates `tf-apply.yml`). |
| `TF_STATE_BUCKET` | `target-earth-infra` | `bootstrap` output `state_bucket_name`. |
| `AWS_TF_APPLY_ROLE_ARN` | `target-earth-infra` | `bootstrap` output `tf_apply_role_arn`. |
| `AWS_TF_PLAN_ROLE_ARN` | `target-earth-infra` | `bootstrap` output `tf_plan_role_arn` (for future PR plan workflow). |
| `AWS_APP_DEPLOY_ROLE_ARN` | `target-earth` | `bootstrap` output `app_deploy_role_arn`. |

## Security & Cost Guardrails
- **Zero static AWS keys:** GitHub Actions OIDC → AWS IAM (`thumbprint_list` omitted).
- **Least-privilege state IAM:** `target-earth-tf-apply` cannot call `s3:DeleteObject` on `prod/terraform.tfstate` (only on `prod/terraform.tfstate.tflock`).
- **State protection:** Versioned, private (`BucketOwnerEnforced`), AES256-encrypted, TLS-only, `prevent_destroy = true`.
- **Budget alerts:** Monthly AWS Budget (`$3` default) alerting via SNS at `$1` actual, `100%` actual, and `100%` forecasted.
- **No secrets committed:** Only `bootstrap/terraform.tfvars.example` and `environments/prod/image.auto.tfvars.json` are tracked.
- **Supply-chain note:** Install Trivy from `homebrew/core` (not `aquasecurity/trivy`). Actions not yet pinned by SHA carry `# TODO: Pin to full commit SHA before production.`

## Offline Validation Commands
After generating and committing `.terraform.lock.hcl` for all 5 platforms (see [docs/bootstrap-and-state.md](docs/bootstrap-and-state.md)):

```sh
terraform fmt -check -recursive
terraform -chdir=bootstrap init -backend=false -input=false -lockfile=readonly
terraform -chdir=bootstrap validate
terraform -chdir=environments/prod init -backend=false -input=false -lockfile=readonly
terraform -chdir=environments/prod validate
tflint --init --config="$(pwd)/.tflint.hcl"
tflint --chdir=bootstrap --config="$(pwd)/.tflint.hcl"
tflint --chdir=environments/prod --config="$(pwd)/.tflint.hcl"
```

> `ci-infra.yml` runs with `-lockfile=readonly` against the committed `.terraform.lock.hcl` files in both `bootstrap/` and `environments/prod/` (`hashicorp/aws` `6.75.0`).

## Documentation
- [docs/architecture.md](docs/architecture.md) — Two-repo separation of duties, OIDC matrix, and planned modules.
- [docs/bootstrap-and-state.md](docs/bootstrap-and-state.md) — First local apply, S3 native locking, caveats, and cross-OS lockfiles.
- [docs/terraform-004-map.md](docs/terraform-004-map.md) — Mapping to HashiCorp Terraform Associate (`004`) exam objectives.

## Milestones
- [ ] M0 — Scaffold, generate `.terraform.lock.hcl` (done), apply `bootstrap/` locally, set GitHub vars
- [ ] M1 — Data exploration & AOI verification (in `target-earth`)
- [ ] M2 — `modules/ecr_worker`, scoped `target-earth-app-deploy` policy, digest handoff
- [ ] M3 — Historical backfill (in `target-earth`)
- [ ] M4 — `modules/ingest_pipeline` & `modules/storage_cdn`
- [ ] M5 — Static frontend & SHA-pinning hardening
