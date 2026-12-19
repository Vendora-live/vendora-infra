mock_provider "aws" {
  mock_data "aws_availability_zones" {
    defaults = {
      names = ["eu-central-1a", "eu-central-1b", "eu-central-1c"]
    }
  }
}

mock_provider "cloudflare" {
  mock_data "cloudflare_ip_ranges" {
    defaults = {
      ipv4_cidrs = ["173.245.48.0/20"]
    }
  }
}

run "network_gets_cloudflare_ranges" {
  command = apply

  assert {
    condition     = tolist(local.cloudflare_ipv4_cidrs) == tolist(["173.245.48.0/20"])
    error_message = "The ranges handed to module.network must be exactly the Cloudflare IPv4 ranges."
  }
}
