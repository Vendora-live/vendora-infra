# Remote state lives in the bucket this stack creates. The bucket name comes
# from `terraform init -backend-config=backend.hcl` (see backend.hcl.example).
# First run: see first-run/backend_override.tf.example.
terraform {
  backend "s3" {
    key          = "bootstrap/terraform.tfstate"
    region       = "eu-central-1"
    encrypt      = true
    use_lockfile = true
  }
}
