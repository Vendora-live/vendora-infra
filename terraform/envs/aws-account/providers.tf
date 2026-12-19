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

# Console sign-in events are published in us-east-1 only, so the root-login
# alarm lives there.
provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"

  default_tags {
    tags = {
      Project   = "vendora"
      Env       = "prod"
      ManagedBy = "terraform"
      Repo      = "vendora-infra"
    }
  }
}
