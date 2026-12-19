# tflint config for terraform/modules/*. Modules have no provider block, so the
# env's default_tags are invisible here; every module resource must carry the
# module's own Component tag. Run per module (see the CI job `terraform`):
#   tflint --chdir=terraform/modules/network --config=$PWD/terraform/modules/.tflint.hcl
plugin "aws" {
  enabled = true
  version = "0.50.0"
  source  = "github.com/terraform-linters/tflint-ruleset-aws"
}

rule "aws_resource_missing_tags" {
  enabled = true
  tags    = ["Component"]
}
