# =============================================================================
# Module: backup-storage
# Description: Azure Blob Storage for Veeam backup repository with tiered lifecycle
# =============================================================================

terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.80"
    }
  }
}

# Tier 1 storage account (GRS -- survives regional outage)
resource "azurerm_storage_account" "tier1" {
  name                     = "${var.storage_prefix}t1prod"
  resource_group_name      = var.resource_group_name
  location                 = var.location
  account_tier             = "Standard"
  account_replication_type = "GRS"
  account_kind             = "StorageV2"
  min_tls_version          = "TLS1_2"

  blob_properties {
    versioning_enabled = true
    delete_retention_policy {
      days = 30
    }
  }

  network_rules {
    default_action = "Deny"
    bypass         = ["AzureServices"]
    ip_rules       = var.allowed_ip_ranges
  }

  tags = var.tags
}

# Tier 2/3 storage account (LRS -- cost optimised)
resource "azurerm_storage_account" "tier23" {
  name                     = "${var.storage_prefix}t23prod"
  resource_group_name      = var.resource_group_name
  location                 = var.location
  account_tier             = "Standard"
  account_replication_type = "LRS"
  account_kind             = "StorageV2"
  min_tls_version          = "TLS1_2"

  blob_properties {
    versioning_enabled = true
    delete_retention_policy {
      days = 30
    }
  }

  tags = var.tags
}

# Containers
resource "azurerm_storage_container" "vm_backups_t1" {
  name                  = "vm-backups-tier1"
  storage_account_name  = azurerm_storage_account.tier1.name
  container_access_type = "private"
}

resource "azurerm_storage_container" "vm_backups_t23" {
  name                  = "vm-backups-tier23"
  storage_account_name  = azurerm_storage_account.tier23.name
  container_access_type = "private"
}

resource "azurerm_storage_container" "sql_exports" {
  name                  = "sql-bacpac-exports"
  storage_account_name  = azurerm_storage_account.tier1.name
  container_access_type = "private"
}

resource "azurerm_storage_container" "file_backups" {
  name                  = "file-share-backups"
  storage_account_name  = azurerm_storage_account.tier23.name
  container_access_type = "private"
}

# Lifecycle management policy -- automated tier transitions
resource "azurerm_storage_management_policy" "tier1_lifecycle" {
  storage_account_id = azurerm_storage_account.tier1.id

  rule {
    name    = "backup-tiering-t1"
    enabled = true
    filters {
      blob_types   = ["blockBlob"]
      prefix_match = ["vm-backups-tier1/"]
    }
    actions {
      base_blob {
        tier_to_cool_after_days_since_modification_greater_than    = 7
        tier_to_archive_after_days_since_modification_greater_than = 90
        delete_after_days_since_modification_greater_than          = 365
      }
    }
  }

  rule {
    name    = "sql-export-tiering"
    enabled = true
    filters {
      blob_types   = ["blockBlob"]
      prefix_match = ["sql-bacpac-exports/"]
    }
    actions {
      base_blob {
        tier_to_cool_after_days_since_modification_greater_than    = 7
        tier_to_archive_after_days_since_modification_greater_than = 30
        delete_after_days_since_modification_greater_than          = 365
      }
    }
  }
}

resource "azurerm_storage_management_policy" "tier23_lifecycle" {
  storage_account_id = azurerm_storage_account.tier23.id

  rule {
    name    = "backup-tiering-t23"
    enabled = true
    filters {
      blob_types = ["blockBlob"]
    }
    actions {
      base_blob {
        tier_to_cool_after_days_since_modification_greater_than    = 7
        tier_to_archive_after_days_since_modification_greater_than = 30
        delete_after_days_since_modification_greater_than          = 180
      }
    }
  }
}

# Diagnostic settings
resource "azurerm_monitor_diagnostic_setting" "tier1_storage" {
  name                       = "diag-storage-tier1"
  target_resource_id         = "${azurerm_storage_account.tier1.id}/blobServices/default"
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log { category = "StorageRead" }
  enabled_log { category = "StorageWrite" }
  enabled_log { category = "StorageDelete" }

  metric {
    category = "Transaction"
    enabled  = true
  }
}

output "tier1_storage_account_id" {
  value = azurerm_storage_account.tier1.id
}

output "tier1_storage_account_name" {
  value = azurerm_storage_account.tier1.name
}

output "tier23_storage_account_id" {
  value = azurerm_storage_account.tier23.id
}

output "sql_exports_container_name" {
  value = azurerm_storage_container.sql_exports.name
}
