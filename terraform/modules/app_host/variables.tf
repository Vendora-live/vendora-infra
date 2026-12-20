variable "name" {
  description = "Host name suffix, e.g. \"api\" or \"ai\"."
  type        = string
}

variable "component" {
  description = "Value of the Component tag (api, ai)."
  type        = string
}

variable "subnet_id" {
  description = "Subnet the instance is launched into."
  type        = string
}

variable "security_group_ids" {
  description = "Security groups attached to the instance."
  type        = list(string)
}

variable "instance_type" {
  description = "EC2 instance type."
  type        = string
  default     = "t3.small"
}

variable "user_data" {
  description = "Fully rendered user data script. Changes are ignored after creation (replace on purpose with -replace)."
  type        = string
}

variable "attach_eip" {
  description = "Attach an Elastic IP (api: Cloudflare origin; ai stays private)."
  type        = bool
  default     = false
}

variable "ssm_parameter_path" {
  description = "Parameter Store path prefix this host may read, e.g. /vendora/prod/api/."
  type        = string

  validation {
    condition     = startswith(var.ssm_parameter_path, "/") && endswith(var.ssm_parameter_path, "/") && length(var.ssm_parameter_path) > 2
    error_message = "ssm_parameter_path must start and end with / and name a real prefix (never the whole store)."
  }
}

variable "s3_bucket_arn" {
  description = "Bucket ARN used for s3:ListBucket (restricted by s3:prefix to the prefixes below)."
  type        = string
}

variable "s3_read_prefixes" {
  description = "Object ARN patterns the host may GetObject, e.g. arn:aws:s3:::bucket/config/api/*."
  type        = list(string)
  default     = []
}

variable "s3_write_prefixes" {
  description = "Object ARN patterns the host may PutObject."
  type        = list(string)
  default     = []
}
