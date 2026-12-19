# Cloudflare edge ranges: the only CIDRs allowed to reach the api on 443.
data "cloudflare_ip_ranges" "cloudflare" {}

locals {
  cloudflare_ipv4_cidrs = data.cloudflare_ip_ranges.cloudflare.ipv4_cidrs
}

module "network" {
  source = "../../modules/network"

  public_ingress_ipv4_cidrs = local.cloudflare_ipv4_cidrs
}
