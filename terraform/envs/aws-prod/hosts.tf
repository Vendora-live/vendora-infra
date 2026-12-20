locals {
  ops_bucket_name = data.aws_s3_bucket.ops.bucket
  ops_bucket_arn  = data.aws_s3_bucket.ops.arn

  api_s3_read_prefixes  = ["${local.ops_bucket_arn}/config/api/*", "${local.ops_bucket_arn}/uploads/*"]
  api_s3_write_prefixes = ["${local.ops_bucket_arn}/uploads/*"]
  ai_s3_read_prefixes   = ["${local.ops_bucket_arn}/config/ai/*"]
  ai_s3_write_prefixes  = []

  # Everything the first boot copies from s3://<ops>/config/<role>/.
  config_objects = {
    "config/api/compose.yml"                   = aws_s3_object.api_compose
    "config/api/nginx.conf"                    = aws_s3_object.api_nginx
    "config/api/cloudflare-origin-pull-ca.pem" = aws_s3_object.api_origin_pull_ca
    "config/api/release.env"                   = aws_s3_object.api_release_env
    "config/ai/compose.yml"                    = aws_s3_object.ai_compose
    "config/ai/release.env"                    = aws_s3_object.ai_release_env
  }
}

# --- config objects (non-secret; secrets come from Parameter Store at service start) ---
resource "aws_s3_object" "api_compose" {
  bucket = local.ops_bucket_name
  key    = "config/api/compose.yml"
  source = "${path.module}/../../../deploy/aws/api/compose.yml"
  etag   = filemd5("${path.module}/../../../deploy/aws/api/compose.yml")

  tags = { Component = "api" }
}

resource "aws_s3_object" "api_nginx" {
  bucket = local.ops_bucket_name
  key    = "config/api/nginx.conf"
  content = templatefile("${path.module}/../../../deploy/aws/api/nginx.conf.tftpl", {
    cloudflare_ipv4_cidrs = local.cloudflare_ipv4_cidrs
  })

  tags = { Component = "api" }
}

resource "aws_s3_object" "api_origin_pull_ca" {
  bucket = local.ops_bucket_name
  key    = "config/api/cloudflare-origin-pull-ca.pem"
  source = "${path.module}/../../../deploy/aws/api/cloudflare-origin-pull-ca.pem"
  etag   = filemd5("${path.module}/../../../deploy/aws/api/cloudflare-origin-pull-ca.pem")

  tags = { Component = "api" }
}

resource "aws_s3_object" "api_release_env" {
  bucket  = local.ops_bucket_name
  key     = "config/api/release.env"
  content = <<-EOT
    BACKEND_IMAGE_TAG=${var.backend_image_tag}
    DB_HOST=${module.database.address}
    AI_PRIVATE_IP=${module.ai.private_ip}
  EOT

  tags = { Component = "api" }
}

resource "aws_s3_object" "ai_compose" {
  bucket = local.ops_bucket_name
  key    = "config/ai/compose.yml"
  source = "${path.module}/../../../deploy/aws/ai/compose.yml"
  etag   = filemd5("${path.module}/../../../deploy/aws/ai/compose.yml")

  tags = { Component = "ai" }
}

resource "aws_s3_object" "ai_release_env" {
  bucket  = local.ops_bucket_name
  key     = "config/ai/release.env"
  content = <<-EOT
    AI_IMAGE_TAG=${var.ai_image_tag}
    DB_HOST=${module.database.address}
  EOT

  tags = { Component = "ai" }
}

# --- hosts ---
# ai first: api's release.env needs its private IP.
module "ai" {
  source = "../../modules/app_host"

  name               = "ai"
  component          = "ai"
  subnet_id          = module.network.public_subnet_ids[1]
  security_group_ids = [module.network.sg_ai_id]
  attach_eip         = false
  ssm_parameter_path = "/vendora/prod/ai/"
  s3_bucket_arn      = local.ops_bucket_arn
  s3_read_prefixes   = local.ai_s3_read_prefixes
  s3_write_prefixes  = local.ai_s3_write_prefixes

  user_data = templatefile("${path.module}/../../../deploy/aws/bootstrap.sh.tftpl", {
    role          = "ai"
    ops_bucket    = local.ops_bucket_name
    app_autostart = var.app_autostart
    region        = var.region
  })

  # The host reads these objects on first boot.
  depends_on = [aws_s3_object.ai_compose, aws_s3_object.ai_release_env]
}

module "api" {
  source = "../../modules/app_host"

  name               = "api"
  component          = "api"
  subnet_id          = module.network.public_subnet_ids[0]
  security_group_ids = [module.network.sg_api_id]
  attach_eip         = true
  ssm_parameter_path = "/vendora/prod/api/"
  s3_bucket_arn      = local.ops_bucket_arn
  s3_read_prefixes   = local.api_s3_read_prefixes
  s3_write_prefixes  = local.api_s3_write_prefixes

  user_data = templatefile("${path.module}/../../../deploy/aws/bootstrap.sh.tftpl", {
    role          = "api"
    ops_bucket    = local.ops_bucket_name
    app_autostart = var.app_autostart
    region        = var.region
  })

  depends_on = [
    aws_s3_object.api_compose,
    aws_s3_object.api_nginx,
    aws_s3_object.api_origin_pull_ca,
    aws_s3_object.api_release_env,
  ]
}
