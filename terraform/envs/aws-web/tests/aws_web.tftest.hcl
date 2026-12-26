# Run with no cloud credentials in the environment; every provider is mocked.
mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "123456789012" }
  }
  mock_data "aws_cloudfront_cache_policy" {
    defaults = { id = "cache-policy" }
  }
  mock_data "aws_cloudfront_response_headers_policy" {
    defaults = { id = "headers-policy" }
  }
  mock_resource "aws_s3_bucket" {
    defaults = {
      arn                         = "arn:aws:s3:::vendora-web-123456789012"
      bucket_regional_domain_name = "vendora-web-123456789012.s3.eu-central-1.amazonaws.com"
    }
  }
  mock_resource "aws_acm_certificate" {
    defaults = {
      arn = "arn:aws:acm:us-east-1:123456789012:certificate/00000000-0000-0000-0000-000000000000"
      domain_validation_options = [
        { domain_name = "vendora.live", resource_record_name = "_a.vendora.live.", resource_record_type = "CNAME", resource_record_value = "_x.acm-validations.aws." },
        { domain_name = "www.vendora.live", resource_record_name = "_b.www.vendora.live.", resource_record_type = "CNAME", resource_record_value = "_y.acm-validations.aws." },
      ]
    }
  }
  mock_resource "aws_acm_certificate_validation" {
    defaults = { certificate_arn = "arn:aws:acm:us-east-1:123456789012:certificate/00000000-0000-0000-0000-000000000000" }
  }
  mock_resource "aws_cloudfront_function" {
    defaults = { arn = "arn:aws:cloudfront::123456789012:function/vendora-web" }
  }
  mock_resource "aws_cloudfront_distribution" {
    defaults = {
      arn         = "arn:aws:cloudfront::123456789012:distribution/EWEB"
      domain_name = "dweb.cloudfront.net"
    }
  }
  mock_resource "aws_iam_openid_connect_provider" {
    defaults = { arn = "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com" }
  }
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::123456789012:role/vendora-web-deploy" }
  }
}
mock_provider "cloudflare" {
  mock_data "cloudflare_zone" {
    defaults = { zone_id = "0123456789abcdef0123456789abcdef" }
  }
}

run "bucket_is_private" {
  assert {
    condition = alltrue([
      aws_s3_bucket_public_access_block.web.block_public_acls,
      aws_s3_bucket_public_access_block.web.block_public_policy,
      aws_s3_bucket_public_access_block.web.ignore_public_acls,
      aws_s3_bucket_public_access_block.web.restrict_public_buckets,
    ])
    error_message = "Nobody reads the bucket directly"
  }
  assert {
    condition = [
      for s in jsondecode(aws_s3_bucket_policy.web.policy).Statement : s if s.Effect == "Allow"
      ] == [{
        Sid       = "CloudFrontRead"
        Effect    = "Allow"
        Principal = { Service = "cloudfront.amazonaws.com" }
        Action    = "s3:GetObject"
        Resource  = "arn:aws:s3:::vendora-web-123456789012/*"
        Condition = { StringEquals = { "aws:SourceArn" = "arn:aws:cloudfront::123456789012:distribution/EWEB" } }
    }]
    error_message = "Only our own distribution may read, and only read"
  }
  assert {
    condition     = one(aws_cloudfront_distribution.web.origin).origin_access_control_id == aws_cloudfront_origin_access_control.web.id
    error_message = "CloudFront must sign its requests to the bucket"
  }
}

run "https_only" {
  assert {
    condition     = aws_cloudfront_distribution.web.default_cache_behavior[0].viewer_protocol_policy == "redirect-to-https"
    error_message = "http must be redirected"
  }
  assert {
    condition     = aws_cloudfront_distribution.web.viewer_certificate[0].minimum_protocol_version == "TLSv1.2_2021"
    error_message = "TLS 1.2 or newer"
  }
  assert {
    condition     = aws_cloudfront_distribution.web.default_cache_behavior[0].response_headers_policy_id == "headers-policy"
    error_message = "Security headers (HSTS, nosniff, no framing) must be sent"
  }
}

run "names_and_certificate" {
  assert {
    condition     = toset(aws_cloudfront_distribution.web.aliases) == toset(["vendora.live", "www.vendora.live"])
    error_message = "Both names are served"
  }
  assert {
    condition     = aws_acm_certificate.web.region == "us-east-1" && aws_acm_certificate_validation.web.region == "us-east-1"
    error_message = "CloudFront only takes certificates from us-east-1"
  }
  assert {
    condition     = { for k, r in cloudflare_dns_record.web : k => [r.content, r.type, r.proxied] } == { "vendora.live" = ["dweb.cloudfront.net", "CNAME", false], "www.vendora.live" = ["dweb.cloudfront.net", "CNAME", false] }
    error_message = "Both names point at CloudFront, without a second CDN in front"
  }
  assert {
    condition     = length(cloudflare_dns_record.certificate) == 2 && alltrue([for r in cloudflare_dns_record.certificate : !r.proxied && !endswith(r.name, ".")])
    error_message = "One unproxied validation record per name"
  }
}

run "routes_go_through_the_function" {
  assert {
    condition     = aws_cloudfront_function.web.code == replace(file("../../../deploy/aws/web/viewer-request.js"), "\r\n", "\n")
    error_message = "The tested file must be the deployed one"
  }
  assert {
    condition     = one(aws_cloudfront_distribution.web.default_cache_behavior[0].function_association).event_type == "viewer-request"
    error_message = "The function must see every request"
  }
  assert {
    condition     = length(aws_cloudfront_distribution.web.custom_error_response) == 0
    error_message = "A missing file must stay an error, not become the page"
  }
}

run "deploy_role_is_narrow" {
  assert {
    condition = jsondecode(aws_iam_role.deploy.assume_role_policy).Statement[0].Condition == {
      StringEquals = {
        "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
        "token.actions.githubusercontent.com:sub" = "repo:Vendora-live/vendora-frontend:environment:production"
      }
    }
    error_message = "Only the production environment of the frontend repo may sign in"
  }
  assert {
    condition = { for s in jsondecode(aws_iam_role_policy.deploy.policy).Statement : s.Sid => [s.Action, s.Resource] } == {
      Upload     = [["s3:PutObject"], "arn:aws:s3:::vendora-web-123456789012/*"]
      Invalidate = [["cloudfront:CreateInvalidation", "cloudfront:GetInvalidation"], "arn:aws:cloudfront::123456789012:distribution/EWEB"]
    }
    error_message = "Upload files and clear this cache, nothing else"
  }
}
