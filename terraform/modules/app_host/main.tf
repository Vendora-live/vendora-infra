data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

data "aws_ssm_parameter" "ami" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

locals {
  account_id = data.aws_caller_identity.current.account_id
  region     = data.aws_region.current.region

  tags = {
    Component = var.component
  }
  named_tags = {
    Component = var.component
    Name      = "vendora-${var.name}"
  }

  # Prefixes (without the bucket ARN) for the s3:prefix ListBucket condition.
  s3_list_prefixes = [
    for arn in concat(var.s3_read_prefixes, var.s3_write_prefixes) :
    trimprefix(replace(arn, "/^arn:[^:]*:s3:::[^/]+\\//", ""), "/")
  ]
}

resource "aws_iam_role" "this" {
  name = "vendora-${var.name}-host"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })

  tags = local.tags
}

# Custom SSM core instead of AmazonSSMManagedInstanceCore: the managed policy
# grants ssm:GetParameter* on "*", which would let one host read the other's secrets.
# These agent actions do not support resource-level permissions, so "*" is required.
#trivy:ignore:AVD-AWS-0057
resource "aws_iam_role_policy" "ssm_core" {
  name = "ssm-core"
  role = aws_iam_role.this.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "ssm:UpdateInstanceInformation",
        "ssmmessages:CreateControlChannel",
        "ssmmessages:CreateDataChannel",
        "ssmmessages:OpenControlChannel",
        "ssmmessages:OpenDataChannel",
        "ec2messages:AcknowledgeMessage",
        "ec2messages:DeleteMessage",
        "ec2messages:FailMessage",
        "ec2messages:GetEndpoint",
        "ec2messages:GetMessages",
        "ec2messages:SendReply",
      ]
      Resource = "*"
    }]
  })
}

resource "aws_iam_role_policy" "parameters" {
  name = "parameters"
  role = aws_iam_role.this.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "ssm:GetParametersByPath",
        "ssm:GetParameter",
        "ssm:GetParameters",
      ]
      Resource = "arn:aws:ssm:${local.region}:${local.account_id}:parameter${var.ssm_parameter_path}*"
    }]
  })
}

resource "aws_iam_role_policy" "s3" {
  count = length(local.s3_list_prefixes) > 0 ? 1 : 0

  name = "s3"
  role = aws_iam_role.this.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      length(var.s3_read_prefixes) > 0 ? [{
        Effect   = "Allow"
        Action   = ["s3:GetObject"]
        Resource = var.s3_read_prefixes
      }] : [],
      length(var.s3_write_prefixes) > 0 ? [{
        Effect   = "Allow"
        Action   = ["s3:PutObject"]
        Resource = var.s3_write_prefixes
      }] : [],
      [{
        Effect    = "Allow"
        Action    = ["s3:ListBucket"]
        Resource  = var.s3_bucket_arn
        Condition = { StringLike = { "s3:prefix" = local.s3_list_prefixes } }
      }],
    )
  })
}

resource "aws_iam_instance_profile" "this" {
  name = "vendora-${var.name}-host"
  role = aws_iam_role.this.name

  tags = local.tags
}

resource "aws_instance" "this" {
  ami                    = data.aws_ssm_parameter.ami.value
  instance_type          = var.instance_type
  subnet_id              = var.subnet_id
  vpc_security_group_ids = var.security_group_ids
  iam_instance_profile   = aws_iam_instance_profile.this.name
  user_data              = var.user_data

  # No SSH key: access is via SSM Session Manager only.

  # standard: no surprise CPU-credit charges when the burst balance runs out.
  credit_specification {
    cpu_credits = "standard"
  }

  # IMDSv2 only; hop limit 1 keeps containers from reaching the instance role.
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = 20
    encrypted   = true
  }

  tags = local.named_tags

  # A new AMI or user_data must not silently destroy the machine; use -replace.
  lifecycle {
    ignore_changes = [ami, user_data]
  }
}

# Public IP is the point: Cloudflare proxies to this address (443 is limited to
# Cloudflare ranges by the security group).
#trivy:ignore:AVD-AWS-0009
resource "aws_eip" "this" {
  count = var.attach_eip ? 1 : 0

  instance = aws_instance.this.id
  domain   = "vpc"

  tags = local.named_tags
}
