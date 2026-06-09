# =============================================================================
# Module: automation-account
# Description: Azure Automation Account for SQL BACPAC export runbooks
# =============================================================================

terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.80"
    }
  }
}

resource "azurerm_automation_account" "main" {
  name                = var.automation_account_name
  resource_group_name = var.resource_group_name
  location            = var.location
  sku_name            = "Basic"

  identity {
    type = "SystemAssigned"
  }

  tags = var.tags
}

# Grant Automation Managed Identity access to SQL and Storage
resource "azurerm_role_assignment" "sql_contributor" {
  scope                = var.sql_server_resource_id
  role_definition_name = "SQL DB Contributor"
  principal_id         = azurerm_automation_account.main.identity[0].principal_id
}

resource "azurerm_role_assignment" "storage_blob_contributor" {
  scope                = var.storage_account_resource_id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_automation_account.main.identity[0].principal_id
}

# SQL BACPAC export runbook
resource "azurerm_automation_runbook" "sql_export" {
  name                    = "Export-SQLtoBACPAC"
  location                = var.location
  resource_group_name     = var.resource_group_name
  automation_account_name = azurerm_automation_account.main.name
  log_verbose             = false
  log_progress            = true
  runbook_type            = "PowerShell"
  description             = "Exports Azure SQL database to BACPAC in Blob Storage via Managed Identity"

  content = file("${path.module}/runbook-content/Export-SQLtoBACPAC.ps1")

  tags = var.tags
}

# Schedule -- daily at 01:00 UTC (off-peak for large databases)
resource "azurerm_automation_schedule" "daily_sql_export" {
  name                    = "schedule-daily-sql-export"
  resource_group_name     = var.resource_group_name
  automation_account_name = azurerm_automation_account.main.name
  frequency               = "Day"
  interval                = 1
  timezone                = "UTC"
  start_time              = "2024-01-01T01:00:00Z"
  description             = "Daily SQL BACPAC export at 01:00 UTC"
}

# Link schedule to runbook
resource "azurerm_automation_job_schedule" "sql_export_schedule" {
  resource_group_name     = var.resource_group_name
  automation_account_name = azurerm_automation_account.main.name
  schedule_name           = azurerm_automation_schedule.daily_sql_export.name
  runbook_name            = azurerm_automation_runbook.sql_export.name

  parameters = {
    sqlservername        = var.sql_server_name
    databasename         = var.sql_database_name
    resourcegroupname    = var.resource_group_name
    storageaccountname   = var.storage_account_name
    containername        = "sql-bacpac-exports"
  }
}

output "automation_account_id" {
  value = azurerm_automation_account.main.id
}

output "automation_managed_identity_id" {
  value = azurerm_automation_account.main.identity[0].principal_id
}
