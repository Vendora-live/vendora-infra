# Bucket name is supplied at init time: terraform init -backend-config=backend.hcl
terraform {
  backend "s3" {
    key          = "aws-account/terraform.tfstate"
    region       = "eu-central-1"
    encrypt      = true
    use_lockfile = true
  }
}
