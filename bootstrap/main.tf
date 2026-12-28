data "aws_caller_identity" "current" {}

# ------------------------------------------------------------------------------
# Remote State S3 Bucket (S3 native locking with use_lockfile = true)
# ------------------------------------------------------------------------------

resource "aws_s3_bucket" "tfstate" {
  bucket = var.state_bucket_name

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_ownership_controls" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  versioning_configuration {
    status = "Enabled"
  }
}

# Intentionally using SSE-S3 (AES256) instead of a CMK ($1/mo fixed) to stay under the $1/mo budget target.
# Revisit if this account ever stores regulated data or requires KMS-level key policy separation.
#trivy:ignore:AWS-0132
resource "aws_s3_bucket_server_side_encryption_configuration" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  rule {
    id     = "expire-old-versions-and-incomplete-uploads"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days = 90
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

data "aws_iam_policy_document" "tfstate_tls_only" {
  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    resources = [
      aws_s3_bucket.tfstate.arn,
      "${aws_s3_bucket.tfstate.arn}/*",
    ]

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id
  policy = data.aws_iam_policy_document.tfstate_tls_only.json
}

# ------------------------------------------------------------------------------
# GitHub Actions OIDC Provider (thumbprint_list omitted; AWS uses root CAs)
# ------------------------------------------------------------------------------

resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

# ------------------------------------------------------------------------------
# IAM Role: target-earth-tf-plan (infra repo PRs, read-only state access)
# ------------------------------------------------------------------------------

data "aws_iam_policy_document" "tf_plan_assume" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:${var.github_infra_repo}:pull_request"]
    }
  }
}

resource "aws_iam_role" "tf_plan" {
  name               = "target-earth-tf-plan"
  assume_role_policy = data.aws_iam_policy_document.tf_plan_assume.json
}

data "aws_iam_policy_document" "tf_plan_state_read" {
  statement {
    sid       = "ListStateBucket"
    effect    = "Allow"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.tfstate.arn]
  }

  statement {
    sid       = "ReadProdState"
    effect    = "Allow"
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.tfstate.arn}/prod/terraform.tfstate"]
  }
}

resource "aws_iam_role_policy" "tf_plan_state_read" {
  name   = "target-earth-tf-plan-state-read"
  role   = aws_iam_role.tf_plan.id
  policy = data.aws_iam_policy_document.tf_plan_state_read.json
}

# ------------------------------------------------------------------------------
# IAM Role: target-earth-tf-apply (infra repo main branch, state + lockfile)
# Note: Intentionally omits s3:DeleteObject on prod/terraform.tfstate.
# ------------------------------------------------------------------------------

data "aws_iam_policy_document" "tf_apply_assume" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:${var.github_infra_repo}:ref:refs/heads/main"]
    }
  }
}

resource "aws_iam_role" "tf_apply" {
  name               = "target-earth-tf-apply"
  assume_role_policy = data.aws_iam_policy_document.tf_apply_assume.json
}

data "aws_iam_policy_document" "tf_apply_state_rw" {
  statement {
    sid       = "ListStateBucket"
    effect    = "Allow"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.tfstate.arn]
  }

  statement {
    sid    = "ReadWriteProdState"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:PutObject",
    ]
    resources = ["${aws_s3_bucket.tfstate.arn}/prod/terraform.tfstate"]
  }

  statement {
    sid    = "ManageProdStateLockfile"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:DeleteObject",
    ]
    resources = ["${aws_s3_bucket.tfstate.arn}/prod/terraform.tfstate.tflock"]
  }
}

resource "aws_iam_role_policy" "tf_apply_state_rw" {
  name   = "target-earth-tf-apply-state-rw"
  role   = aws_iam_role.tf_apply.id
  policy = data.aws_iam_policy_document.tf_apply_state_rw.json
}

# ------------------------------------------------------------------------------
# IAM Role: target-earth-app-deploy (app repo main branch; policies added in M2/M4)
# ------------------------------------------------------------------------------

data "aws_iam_policy_document" "app_deploy_assume" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:${var.github_app_repo}:ref:refs/heads/main"]
    }
  }
}

resource "aws_iam_role" "app_deploy" {
  name               = "target-earth-app-deploy"
  assume_role_policy = data.aws_iam_policy_document.app_deploy_assume.json
}

# ------------------------------------------------------------------------------
# Cost Alerts: SNS Topic + Email Subscription + AWS Budget
# ------------------------------------------------------------------------------

# Intentionally unencrypted: AWS Budgets cannot publish to alias/aws/sns (key policy is not editable),
# and a CMK costs $1/mo fixed. Messages contain only spend threshold alerts, no sensitive payloads.
#trivy:ignore:AWS-0095
resource "aws_sns_topic" "cost_alerts" {
  name = "target-earth-cost-alerts"
}

data "aws_iam_policy_document" "cost_alerts_topic_policy" {
  statement {
    sid     = "AllowAWSBudgetsPublish"
    effect  = "Allow"
    actions = ["sns:Publish"]

    principals {
      type        = "Service"
      identifiers = ["budgets.amazonaws.com"]
    }

    resources = [aws_sns_topic.cost_alerts.arn]

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
}

resource "aws_sns_topic_policy" "cost_alerts" {
  arn    = aws_sns_topic.cost_alerts.arn
  policy = data.aws_iam_policy_document.cost_alerts_topic_policy.json
}

resource "aws_sns_topic_subscription" "cost_alerts_email" {
  topic_arn = aws_sns_topic.cost_alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

resource "aws_budgets_budget" "monthly_cost" {
  name         = "target-earth-monthly-cost"
  budget_type  = "COST"
  limit_amount = var.monthly_budget_usd
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  # $1 actual spend threshold
  notification {
    comparison_operator       = "GREATER_THAN"
    threshold                 = 1
    threshold_type            = "ABSOLUTE_VALUE"
    notification_type         = "ACTUAL"
    subscriber_sns_topic_arns = [aws_sns_topic.cost_alerts.arn]
  }

  # 100% actual spend threshold ($3 with default budget)
  notification {
    comparison_operator       = "GREATER_THAN"
    threshold                 = 100
    threshold_type            = "PERCENTAGE"
    notification_type         = "ACTUAL"
    subscriber_sns_topic_arns = [aws_sns_topic.cost_alerts.arn]
  }

  # 100% forecasted spend threshold ($3 with default budget)
  notification {
    comparison_operator       = "GREATER_THAN"
    threshold                 = 100
    threshold_type            = "PERCENTAGE"
    notification_type         = "FORECASTED"
    subscriber_sns_topic_arns = [aws_sns_topic.cost_alerts.arn]
  }

  depends_on = [aws_sns_topic_policy.cost_alerts]
}
