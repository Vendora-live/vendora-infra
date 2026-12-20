output "vpc_id" {
  value = module.network.vpc_id
}

output "public_subnet_ids" {
  value = module.network.public_subnet_ids
}

output "private_subnet_ids" {
  value = module.network.private_subnet_ids
}

output "sg_api_id" {
  value = module.network.sg_api_id
}

output "sg_ai_id" {
  value = module.network.sg_ai_id
}

output "sg_db_id" {
  value = module.network.sg_db_id
}

output "api_public_ip" {
  value = module.api.public_ip
}

output "api_instance_id" {
  value = module.api.instance_id
}

output "ai_instance_id" {
  value = module.ai.instance_id
}

output "db_endpoint" {
  value = module.database.endpoint
}
