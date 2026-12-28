output "state_bucket_name" {
  description = "Set as GitHub Actions repository variable TF_STATE_BUCKET in target-earth-infra."
  value       = aws_s3_bucket.tfstate.bucket
}

output "tf_plan_role_arn" {
  description = "Set as GitHub Actions repository variable AWS_TF_PLAN_ROLE_ARN in target-earth-infra (used when PR plan workflow is added)."
  value       = aws_iam_role.tf_plan.arn
}

output "tf_apply_role_arn" {
  description = "Set as GitHub Actions repository variable AWS_TF_APPLY_ROLE_ARN in target-earth-infra."
  value       = aws_iam_role.tf_apply.arn
}

output "app_deploy_role_arn" {
  description = "Set as GitHub Actions repository variable AWS_APP_DEPLOY_ROLE_ARN in target-earth."
  value       = aws_iam_role.app_deploy.arn
}
