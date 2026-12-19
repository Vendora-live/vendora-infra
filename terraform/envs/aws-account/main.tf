# Account-level resources. They live in their own root so that destroying
# envs/aws-prod on idle days never removes the budget alarms, the audit trail
# or the account guard rails.

module "budget" {
  source = "../../modules/budget"

  alert_emails = var.alert_emails
}

module "security_baseline" {
  source = "../../modules/security_baseline"

  providers = {
    aws           = aws
    aws.us_east_1 = aws.us_east_1
  }

  alert_emails = var.alert_emails
}

# Console view of everything Vendora owns, selected by the Project tag.
resource "aws_resourcegroups_group" "vendora" {
  name        = "vendora"
  description = "All Vendora resources selected by the Project tag"

  resource_query {
    type = "TAG_FILTERS_1_0"
    query = jsonencode({
      ResourceTypeFilters = ["AWS::AllSupported"]
      TagFilters = [
        { Key = "Project", Values = ["vendora"] }
      ]
    })
  }

  tags = {
    Component = "monitoring"
  }
}
