variable "storage_prefix" {
  description = "Storage account name prefix (3-8 chars, lowercase alphanumeric)"
  type        = string
}

variable "resource_group_name" {
  type = string
}

variable "location" {
  type = string
}

variable "allowed_ip_ranges" {
  description = "IP ranges allowed to access Tier 1 storage (Veeam appliance IP)"
  type        = list(string)
  default     = []
}

variable "log_analytics_workspace_id" {
  type = string
}

variable "tags" {
  type    = map(string)
  default = {}
}
