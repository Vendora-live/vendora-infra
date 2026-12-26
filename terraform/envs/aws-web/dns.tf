# The old Vercel records of both names must be deleted before the first apply:
# Cloudflare refuses a second record next to them, and the CAA list behind the
# Vercel CNAME of www does not allow Amazon to issue a certificate.
data "cloudflare_zone" "this" {
  filter = {
    name = var.domain
  }
}

# CloudFront only takes certificates from us-east-1.
resource "aws_acm_certificate" "web" {
  region = "us-east-1"

  domain_name               = var.domain
  subject_alternative_names = ["www.${var.domain}"]
  validation_method         = "DNS"

  tags = local.tags

  lifecycle {
    create_before_destroy = true
  }
}

resource "cloudflare_dns_record" "certificate" {
  for_each = {
    for host in local.hosts : host => one([
      for o in aws_acm_certificate.web.domain_validation_options : o if o.domain_name == host
    ])
  }

  zone_id = data.cloudflare_zone.this.zone_id
  name    = trimsuffix(each.value.resource_record_name, ".")
  type    = each.value.resource_record_type
  content = trimsuffix(each.value.resource_record_value, ".")
  proxied = false
  ttl     = 60
}

resource "aws_acm_certificate_validation" "web" {
  region = "us-east-1"

  certificate_arn = aws_acm_certificate.web.arn

  timeouts {
    create = "20m"
  }

  depends_on = [cloudflare_dns_record.certificate]
}

# Not proxied: CloudFront is the CDN, Cloudflare in front would be a second one.
resource "cloudflare_dns_record" "web" {
  for_each = toset(local.hosts)

  zone_id = data.cloudflare_zone.this.zone_id
  name    = each.value
  type    = "CNAME"
  content = aws_cloudfront_distribution.web.domain_name
  proxied = false
  ttl     = 1
}
