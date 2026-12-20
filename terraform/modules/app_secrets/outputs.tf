output "parameter_names" {
  description = "Names of the Terraform-managed SecureString parameters."
  value       = sort(values(local.parameter_names))
}
