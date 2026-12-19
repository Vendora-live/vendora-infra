# tflint config for terraform/. Run per root stack (see the CI job `terraform`):
#   tflint --init && tflint --chdir=terraform/envs/aws-prod --config=$PWD/.tflint.hcl --call-module-type=all
plugin "aws" {
  enabled = true
  version = "0.50.0"
  source  = "github.com/terraform-linters/tflint-ruleset-aws"
}

# The ruleset takes the provider's default_tags into account.
rule "aws_resource_missing_tags" {
  enabled = true
  tags    = ["Project", "Env", "ManagedBy", "Repo"]
}
