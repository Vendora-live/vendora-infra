provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project   = "vendora"
      Env       = "prod"
      ManagedBy = "terraform"
      Repo      = "vendora-infra"
    }
  }
}

# No token here on purpose: the provider reads the CLOUDFLARE_API_TOKEN
# environment variable. Never put the token in a file.
provider "cloudflare" {}
