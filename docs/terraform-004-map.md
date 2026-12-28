# Terraform Associate (004) Objective Map

Target Earth doubles as a hands-on study project for **HashiCorp Terraform Associate (`004`, Terraform `1.12`)**. This table maps repository milestones and patterns to exam objectives.

> **Important Exam Note:** This repository uses GitHub Actions + S3 remote state rather than HCP Terraform. **HCP Terraform UI, workspace collaboration, private registry, Sentinel/policy enforcement, and governance features must be studied separately.**

| Exam Objective Area | Where It Shows Up in `target-earth-infra` | Milestone |
| :--- | :--- | :--- |
| **IaC concepts & declarative workflow** | `bootstrap/` and `environments/prod/` separation; `init → plan → apply` lifecycle in `tf-apply.yml`. | M0 |
| **Provider configuration & version constraints** | `required_version = ">= 1.12"`, `hashicorp/aws ~> 6.0`, `default_tags`, cross-OS `.terraform.lock.hcl`. | M0 |
| **Variables, validation & outputs** | `validation` blocks on `state_bucket_name`, `alert_email`, `image_digest`; `sensitive = true` caveat; outputs feeding GitHub Actions variables. | M0 |
| **Remote state & state locking** | S3 backend with `encrypt = true` and native `use_lockfile = true` (no DynamoDB); partial backend config via `-backend-config`. | M0 |
| **Resource dependencies & lifecycle rules** | `lifecycle { prevent_destroy = true }` on state bucket; explicit `depends_on` on `aws_budgets_budget.monthly_cost`. | M0 |
| **Data sources & IAM policy documents** | `data "aws_caller_identity"` and `data "aws_iam_policy_document"` for least-privilege trust and bucket policies. | M0 |
| **Terraform formatting, validation & linting** | `terraform fmt -check -recursive`, `terraform validate`, `tflint`, and Trivy IaC config scan in `ci-infra.yml`. | M0 |
| **Reusable modules** | `modules/ecr_worker`, `modules/iam_oidc`, `modules/ingest_pipeline`, `modules/storage_cdn`. | M2–M4 |
| **Automated drift & safe delivery** | Planned scheduled drift detection workflow and immutable `image.auto.tfvars.json` handoff. | M2–M4 |
