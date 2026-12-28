terraform {
  backend "s3" {
    # Bucket is supplied at init time via -backend-config="bucket=<state-bucket-name>".
    key          = "prod/terraform.tfstate"
    region       = "us-west-2"
    encrypt      = true
    use_lockfile = true
  }
}
