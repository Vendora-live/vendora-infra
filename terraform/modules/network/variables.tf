variable "name_prefix" {
  description = "Prefix for the Name tag of every resource."
  type        = string
  default     = "vendora"
}

variable "vpc_cidr" {
  description = "CIDR block of the VPC."
  type        = string
  default     = "10.20.0.0/16"
}

variable "public_ingress_ipv4_cidrs" {
  description = "IPv4 CIDRs allowed to reach the api security group on 443 (Cloudflare ranges)."
  type        = list(string)

  validation {
    condition     = length(var.public_ingress_ipv4_cidrs) > 0
    error_message = "public_ingress_ipv4_cidrs must not be empty: the api must never be open to the world."
  }
}
