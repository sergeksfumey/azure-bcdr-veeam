variable "resource_group_name" {
  type    = string
  default = "rg-bcdr-veeam-prod"
}

variable "location" {
  type    = string
  default = "francecentral"
}

variable "storage_prefix" {
  description = "Storage account name prefix (3-8 chars)"
  type        = string
}

variable "veeam_appliance_ip_ranges" {
  description = "Veeam appliance private IP for storage access"
  type        = list(string)
}

variable "sql_server_resource_id" {
  type = string
}

variable "sql_server_name" {
  type = string
}

variable "sql_database_name" {
  type    = string
  default = "BCDRDb"
}
