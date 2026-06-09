# =============================================================================
# Environment: Production
# Description: Azure Cloud BCDR Platform -- Veeam for Azure Integration
# =============================================================================

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.80"
    }
  }

  backend "azurerm" {
    resource_group_name  = "rg-tfstate-prod"
    storage_account_name = "stgtfstateprod001"
    container_name       = "tfstate"
    key                  = "bcdr-veeam/prod.tfstate"
  }
}

provider "azurerm" {
  features {}
}

resource "azurerm_resource_group" "main" {
  name     = var.resource_group_name
  location = var.location
  tags     = local.tags
}

resource "azurerm_log_analytics_workspace" "main" {
  name                = "law-bcdr-veeam-prod"
  resource_group_name = azurerm_resource_group.main.name
  location            = var.location
  sku                 = "PerGB2018"
  retention_in_days   = 90
  tags                = local.tags
}

module "backup_storage" {
  source                     = "../../modules/backup-storage"
  storage_prefix             = var.storage_prefix
  resource_group_name        = azurerm_resource_group.main.name
  location                   = var.location
  allowed_ip_ranges          = var.veeam_appliance_ip_ranges
  log_analytics_workspace_id = azurerm_log_analytics_workspace.main.id
  tags                       = local.tags
}

module "automation_account" {
  source                      = "../../modules/automation-account"
  automation_account_name     = "aa-bcdr-sql-export-prod"
  resource_group_name         = azurerm_resource_group.main.name
  location                    = var.location
  sql_server_resource_id      = var.sql_server_resource_id
  sql_server_name             = var.sql_server_name
  sql_database_name           = var.sql_database_name
  storage_account_resource_id = module.backup_storage.tier1_storage_account_id
  storage_account_name        = module.backup_storage.tier1_storage_account_name
  tags                        = local.tags
}

locals {
  tags = {
    environment = "prod"
    project     = "bcdr-veeam"
    owner       = "infrastructure-team"
    region      = "francecentral"
  }
}
