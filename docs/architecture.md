# Architecture Notes -- Azure Cloud BCDR Platform (Veeam for Azure)

## Deployment Environment

Region: France Central
Resource group: rg-bcdr-veeam-prod
VNets: VNET-0, VNET-1, VNET-2 (three separate VNets for workload isolation)

Key VMs:
- Jumpbox VM: controlled administrative access to the environment
- FSBackupVM: Veeam Backup for Microsoft Azure appliance
  - Managed Identity: primary auth for Azure resource access
  - Service Principal: scoped integrations where MI not supported
  - SP credentials: stored in Azure Key Vault

## Veeam Appliance Configuration

Veeam Backup for Microsoft Azure (v5+):
- Deployed from Azure Marketplace
- FSBackupVM: Standard_D4s_v5 (minimum for production workloads)
- System-Assigned Managed Identity assigned at VM creation
- Required role assignments for Managed Identity:
  - VM Contributor (for VM snapshot operations)
  - Storage Blob Data Contributor (for backup repository access)
  - SQL DB Contributor (for SQL backup operations)

Service Principal (for unsupported Managed Identity scenarios):
- Client ID and Secret stored in Azure Key Vault
- Key Vault access policy: Veeam appliance Managed Identity with Get/List secrets

## Backup Policies

VM + VMSS Policy (policy-vm-vmss-daily):
- Schedule: daily at 02:00 UTC
- Retention: 14 days
- Application-aware: enabled (VSS for Windows)
- Storage: Tier 1 GRS account -- vm-backups-tier1 container

SQL Policy (policy-sql-daily):
- Schedule: daily at 03:00 UTC (Veeam managed)
- BACPAC export: daily at 01:00 UTC (Azure Automation Runbook)
- Retention: 30 days
- Native PITR: primary recovery mechanism

Azure Files Policy (policy-files-daily):
- Schedule: daily at 04:00 UTC
- Retention: 30 days
- Storage: Tier 2/3 LRS account -- file-share-backups container

## Tiered Storage Lifecycle

Tier 1 storage account (GRS):
- vm-backups-tier1: VM and VMSS backup data
- sql-bacpac-exports: BACPAC export files + compliance reports
- Lifecycle: Hot (7d) --> Cool (30d) --> Archive (90d) --> Delete (365d)

Tier 2/3 storage account (LRS):
- vm-backups-tier23: standard workload VM backups
- file-share-backups: Azure File Share backup data
- Lifecycle: Hot (7d) --> Cool (30d) --> Archive --> Delete (180d)

Separate storage accounts rationale:
- Prevents throttling of Tier 1 high-frequency backups by Tier 2/3 operations
- Allows different redundancy levels per workload criticality
- Simplifies IAM scoping per tier

## SQL BACPAC Export

Export schedule: daily at 01:00 UTC (off-peak)
Export destination: sql-bacpac-exports container (Tier 1 storage)
Blob naming: DatabaseName/DatabaseName-yyyy-MM-dd.bacpac
Retention: previous day export removed after successful validation

Why BACPAC in addition to native PITR:
- PITR is service-dependent -- not usable if Azure SQL service unavailable
- BACPAC is portable -- transferable to on-premises, other clouds, or compliance archives
- BACPAC provides compliance evidence independent of Azure SQL service

BACPAC export limitations:
- CPU/IO intensive -- schedule off-peak
- Large databases (>500GB) may require extended export windows
- Does not capture real-time state -- point-in-time at export start

## Immutable Storage Gap

Production note: immutable blob storage not implemented in this design study.
Azure Blob time-based retention locks should be added before production deployment.

Implementation steps when ready:
1. Enable versioning on storage account (already configured)
2. Create immutability policy on backup containers:
   az storage container immutability-policy create --account-name <name> --container-name vm-backups-tier1 --period 30
3. Lock policy (irreversible -- plan retention carefully first):
   az storage container immutability-policy lock --account-name <name> --container-name vm-backups-tier1 --if-match <etag>
