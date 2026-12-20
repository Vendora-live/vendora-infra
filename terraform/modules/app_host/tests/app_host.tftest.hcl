mock_provider "aws" {
  # key_name is computed; mocking it empty means the assertion only fails if the
  # module sets a key_name itself.
  mock_resource "aws_instance" {
    defaults = {
      key_name = ""
    }
  }
  mock_data "aws_ssm_parameter" {
    defaults = {
      value = "ami-0123456789abcdef0"
    }
  }
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "123456789012"
    }
  }
  mock_data "aws_region" {
    defaults = {
      region = "eu-central-1"
    }
  }
}

variables {
  name               = "api"
  component          = "api"
  subnet_id          = "subnet-0123456789abcdef0"
  security_group_ids = ["sg-0123456789abcdef0"]
  user_data          = "#!/bin/bash\necho hi"
  ssm_parameter_path = "/vendora/prod/api/"
  s3_bucket_arn      = "arn:aws:s3:::vendora-ops-123"
  s3_read_prefixes   = ["arn:aws:s3:::vendora-ops-123/config/api/*"]
  s3_write_prefixes  = ["arn:aws:s3:::vendora-ops-123/backups/api/*"]
}

run "instance_hardening" {
  command = apply

  assert {
    condition     = aws_instance.this.metadata_options[0].http_tokens == "required" && aws_instance.this.metadata_options[0].http_put_response_hop_limit == 1
    error_message = "IMDSv2 must be required with hop limit 1."
  }

  assert {
    condition     = aws_instance.this.credit_specification[0].cpu_credits == "standard"
    error_message = "CPU credits must be standard."
  }

  assert {
    condition     = aws_instance.this.root_block_device[0].encrypted && aws_instance.this.root_block_device[0].volume_type == "gp3" && aws_instance.this.root_block_device[0].volume_size == 20
    error_message = "Root disk must be encrypted gp3 20 GB."
  }

  assert {
    condition     = aws_instance.this.key_name == null || aws_instance.this.key_name == ""
    error_message = "No SSH key pair may be set."
  }

  assert {
    condition     = aws_instance.this.instance_type == "t3.small"
    error_message = "Default instance type must be t3.small."
  }
}

run "no_eip_by_default" {
  command = apply

  assert {
    condition     = length(aws_eip.this) == 0
    error_message = "No EIP unless attach_eip = true."
  }
}

run "eip_when_requested" {
  command = apply

  variables {
    attach_eip = true
  }

  assert {
    condition     = length(aws_eip.this) == 1
    error_message = "attach_eip = true must create one EIP."
  }
}

run "iam_is_least_privilege" {
  command = apply

  assert {
    condition = alltrue([
      for p in [aws_iam_role_policy.ssm_core.policy, aws_iam_role_policy.parameters.policy, aws_iam_role_policy.s3[0].policy] :
      alltrue([
        for s in jsondecode(p).Statement :
        alltrue([for a in flatten([s.Action]) : a != "*" && !endswith(a, "*")])
      ])
    ])
    error_message = "No IAM action may be a wildcard."
  }

  assert {
    condition     = jsondecode(aws_iam_role_policy.parameters.policy).Statement[0].Resource == "arn:aws:ssm:eu-central-1:123456789012:parameter/vendora/prod/api/*"
    error_message = "Parameter access must be limited to the given path."
  }

  assert {
    condition     = !strcontains(aws_iam_role_policy.ssm_core.policy, "ssm:GetParameter")
    error_message = "The wildcard-resource SSM core policy must not include parameter reads."
  }

  assert {
    condition     = !strcontains(join("", [aws_iam_role_policy.ssm_core.policy, aws_iam_role_policy.parameters.policy, aws_iam_role_policy.s3[0].policy, aws_iam_role.this.assume_role_policy]), "AmazonSSMManagedInstanceCore")
    error_message = "AmazonSSMManagedInstanceCore must not be used."
  }
}

run "s3_scoped" {
  command = apply

  assert {
    condition     = !strcontains(aws_iam_role_policy.s3[0].policy, "DeleteObject")
    error_message = "DeleteObject must not be granted."
  }

  assert {
    condition     = jsondecode(aws_iam_role_policy.s3[0].policy).Statement[2].Condition.StringLike["s3:prefix"] == ["config/api/*", "backups/api/*"]
    error_message = "ListBucket must be limited to the read/write prefixes."
  }
}

run "bad_parameter_path_rejected" {
  command = plan

  variables {
    ssm_parameter_path = "/"
  }

  expect_failures = [var.ssm_parameter_path]
}
