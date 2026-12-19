output "budget_names" {
  description = "Names of the monthly cost budgets (actual, forecast)."
  value       = [aws_budgets_budget.actual.name, aws_budgets_budget.forecast.name]
}
