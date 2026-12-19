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
