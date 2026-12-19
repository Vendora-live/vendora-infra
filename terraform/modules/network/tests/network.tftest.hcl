mock_provider "aws" {
  mock_data "aws_availability_zones" {
    defaults = {
      names = ["eu-central-1a", "eu-central-1b", "eu-central-1c"]
    }
  }
}

variables {
  public_ingress_ipv4_cidrs = ["173.245.48.0/20", "103.21.244.0/22"]
}

run "subnets_span_two_azs" {
  command = apply

  assert {
    condition     = [for s in aws_subnet.public : s.availability_zone] == ["eu-central-1a", "eu-central-1b"]
    error_message = "Public subnets must be in the first two AZs."
  }

  assert {
    condition     = [for s in aws_subnet.private : s.availability_zone] == ["eu-central-1a", "eu-central-1b"]
    error_message = "Private subnets must be in two different AZs (RDS subnet group needs two)."
  }

  assert {
    condition     = alltrue([for s in aws_subnet.private : s.map_public_ip_on_launch == false])
    error_message = "Private subnets must not auto-assign public IPs."
  }

  assert {
    condition     = [for s in aws_subnet.public : s.cidr_block] == ["10.20.0.0/24", "10.20.1.0/24"]
    error_message = "Unexpected public subnet CIDRs."
  }

  assert {
    condition     = [for s in aws_subnet.private : s.cidr_block] == ["10.20.10.0/24", "10.20.11.0/24"]
    error_message = "Unexpected private subnet CIDRs."
  }

  assert {
    condition     = length(output.public_subnet_ids) == 2 && length(output.private_subnet_ids) == 2
    error_message = "Outputs must expose two public and two private subnet IDs."
  }
}

run "subnets_follow_vpc_cidr" {
  command = apply

  variables {
    vpc_cidr = "10.30.0.0/16"
  }

  assert {
    condition     = [for s in aws_subnet.public : s.cidr_block] == ["10.30.0.0/24", "10.30.1.0/24"]
    error_message = "Public subnets must derive from vpc_cidr."
  }

  assert {
    condition     = [for s in aws_subnet.private : s.cidr_block] == ["10.30.10.0/24", "10.30.11.0/24"]
    error_message = "Private subnets must derive from vpc_cidr."
  }
}

run "private_route_table_has_no_internet_route" {
  command = apply

  assert {
    condition     = length(aws_route_table.private.route) == 0
    error_message = "Private route table must have no routes (no NAT, no IGW)."
  }

  assert {
    condition     = length([for r in aws_route_table.public.route : r if r.cidr_block == "0.0.0.0/0" && r.gateway_id == aws_internet_gateway.this.id]) == 1
    error_message = "Public route table must route 0.0.0.0/0 to the internet gateway."
  }
}

run "api_ingress_only_from_given_cidrs" {
  command = apply

  assert {
    condition     = toset([for r in values(aws_vpc_security_group_ingress_rule.api_public_v4) : r.from_port]) == toset([443])
    error_message = "API ingress must only open 443."
  }

  assert {
    condition     = toset([for r in values(aws_vpc_security_group_ingress_rule.api_public_v4) : r.cidr_ipv4]) == toset(var.public_ingress_ipv4_cidrs)
    error_message = "API ingress CIDRs must equal the input list."
  }

  assert {
    condition     = alltrue([for r in values(aws_vpc_security_group_ingress_rule.api_public_v4) : r.ip_protocol == "tcp" && r.from_port == r.to_port])
    error_message = "API ingress rules must be single-port TCP."
  }

  assert {
    condition     = length(aws_vpc_security_group_ingress_rule.api_public_v4) == 2
    error_message = "Expected 1 port x 2 CIDRs."
  }

  assert {
    condition = alltrue([
      for r in concat(
        values(aws_vpc_security_group_ingress_rule.api_public_v4),
        [aws_vpc_security_group_ingress_rule.ai_from_api],
        [aws_vpc_security_group_ingress_rule.db_from_api],
        [aws_vpc_security_group_ingress_rule.db_from_ai],
        [aws_vpc_security_group_egress_rule.api_https],
        [aws_vpc_security_group_egress_rule.api_to_db],
        [aws_vpc_security_group_egress_rule.api_to_ai],
        [aws_vpc_security_group_egress_rule.ai_https],
        [aws_vpc_security_group_egress_rule.ai_to_db],
      ) : r.from_port != 22 && r.to_port != 22
    ])
    error_message = "Port 22 must never be open."
  }
}

run "ai_ingress_only_from_api_sg" {
  command = apply


  assert {
    condition = alltrue([
      for r in [aws_vpc_security_group_ingress_rule.ai_from_api] :
      r.from_port == 8000 && r.to_port == 8000 && r.ip_protocol == "tcp"
      && r.referenced_security_group_id == aws_security_group.api.id
      && r.cidr_ipv4 == null && r.cidr_ipv6 == null
    ])
    error_message = "AI ingress must be 8000/tcp from the API SG only."
  }
}

run "db_ingress_only_from_app_sgs" {
  command = apply

  assert {
    condition = toset([
      for r in concat(
        [aws_vpc_security_group_ingress_rule.db_from_api],
        [aws_vpc_security_group_ingress_rule.db_from_ai],
      ) : r.referenced_security_group_id
    ]) == toset([aws_security_group.api.id, aws_security_group.ai.id])
    error_message = "DB ingress sources must be exactly the API and AI SGs."
  }

  assert {
    condition = alltrue([
      for r in concat(
        [aws_vpc_security_group_ingress_rule.db_from_api],
        [aws_vpc_security_group_ingress_rule.db_from_ai],
      ) : r.from_port == 5432 && r.to_port == 5432 && r.ip_protocol == "tcp"
      && r.cidr_ipv4 == null && r.cidr_ipv6 == null
    ])
    error_message = "DB ingress must be 5432/tcp with no CIDR."
  }
}

run "egress_is_least_privilege" {
  command = apply

  assert {
    condition = alltrue([
      for r in [aws_vpc_security_group_egress_rule.api_https] :
      r.security_group_id == aws_security_group.api.id && r.from_port == 443 && r.to_port == 443
      && r.ip_protocol == "tcp" && r.cidr_ipv4 == "0.0.0.0/0"
    ])
    error_message = "API must egress 443/tcp to the internet."
  }

  assert {
    condition = alltrue([
      for r in [aws_vpc_security_group_egress_rule.api_to_db] :
      r.from_port == 5432 && r.to_port == 5432 && r.ip_protocol == "tcp"
      && r.referenced_security_group_id == aws_security_group.db.id
    ])
    error_message = "API must egress 5432/tcp to the DB SG."
  }

  assert {
    condition = alltrue([
      for r in [aws_vpc_security_group_egress_rule.api_to_ai] :
      r.from_port == 8000 && r.to_port == 8000 && r.ip_protocol == "tcp"
      && r.referenced_security_group_id == aws_security_group.ai.id
    ])
    error_message = "API must egress 8000/tcp to the AI SG."
  }

  assert {
    condition = alltrue([
      for r in [aws_vpc_security_group_egress_rule.ai_https] :
      r.security_group_id == aws_security_group.ai.id && r.from_port == 443 && r.to_port == 443
      && r.ip_protocol == "tcp" && r.cidr_ipv4 == "0.0.0.0/0"
    ])
    error_message = "AI must egress 443/tcp to the internet."
  }

  assert {
    condition = alltrue([
      for r in [aws_vpc_security_group_egress_rule.ai_to_db] :
      r.from_port == 5432 && r.to_port == 5432 && r.ip_protocol == "tcp"
      && r.referenced_security_group_id == aws_security_group.db.id
    ])
    error_message = "AI must egress 5432/tcp to the DB SG."
  }

  assert {
    condition = alltrue([
      for r in concat(
        [aws_vpc_security_group_egress_rule.api_https],
        [aws_vpc_security_group_egress_rule.api_to_db],
        [aws_vpc_security_group_egress_rule.api_to_ai],
        [aws_vpc_security_group_egress_rule.ai_https],
        [aws_vpc_security_group_egress_rule.ai_to_db],
      ) : r.ip_protocol != "-1"
    ])
    error_message = "No all-protocol rules allowed."
  }

  assert {
    condition     = length(aws_security_group.db.egress) == 0
    error_message = "DB SG must have no inline egress."
  }

  assert {
    condition     = length(aws_security_group.api.egress) == 0 && length(aws_security_group.api.ingress) == 0 && length(aws_security_group.ai.egress) == 0 && length(aws_security_group.ai.ingress) == 0 && length(aws_security_group.db.ingress) == 0
    error_message = "Rules must be standalone resources, not inline."
  }
}

run "default_sg_is_locked" {
  command = apply

  assert {
    condition     = length(aws_default_security_group.this.ingress) == 0 && length(aws_default_security_group.this.egress) == 0
    error_message = "Default security group must have no rules."
  }
}

run "vpc_defaults_are_adopted_and_tagged" {
  command = apply

  assert {
    condition     = aws_default_route_table.this.tags["Component"] == "network" && aws_default_network_acl.this.tags["Component"] == "network"
    error_message = "Default route table and default NACL must be tagged Component = network."
  }

  assert {
    condition     = length(aws_default_route_table.this.route) == 0
    error_message = "Default (main) route table must have no routes."
  }

  assert {
    condition = (
      length(aws_default_network_acl.this.ingress) == 1 && length(aws_default_network_acl.this.egress) == 1
      && one(aws_default_network_acl.this.ingress).rule_no == 100 && one(aws_default_network_acl.this.egress).rule_no == 100
      && one(aws_default_network_acl.this.ingress).protocol == "-1" && one(aws_default_network_acl.this.egress).protocol == "-1"
      && one(aws_default_network_acl.this.ingress).cidr_block == "0.0.0.0/0" && one(aws_default_network_acl.this.egress).cidr_block == "0.0.0.0/0"
    )
    error_message = "Default NACL must keep AWS's allow-all rules (rule 100, -1, 0.0.0.0/0)."
  }
}

run "outputs_expose_ids" {
  command = apply

  assert {
    condition     = output.vpc_id == aws_vpc.this.id && output.sg_api_id == aws_security_group.api.id && output.sg_ai_id == aws_security_group.ai.id && output.sg_db_id == aws_security_group.db.id
    error_message = "Outputs must map to the VPC and SG IDs."
  }
}

run "empty_ingress_cidrs_rejected" {
  command = plan

  variables {
    public_ingress_ipv4_cidrs = []
  }

  expect_failures = [var.public_ingress_ipv4_cidrs]
}
