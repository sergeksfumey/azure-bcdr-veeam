<#
.SYNOPSIS
    Configures Veeam Backup for Azure policies via Veeam REST API.

.DESCRIPTION
    Creates and assigns workload-specific backup policies:
    - VM + VMSS policy (daily, 14-day retention)
    - SQL database policy (daily, 30-day retention)
    - Azure Files policy (daily, 30-day retention)

.PARAMETER VeeamServer
    Veeam Backup for Azure appliance URL.

.PARAMETER VeeamApiKey
    Veeam API key (retrieve from Key Vault in production).

.NOTES
    Run after Veeam appliance deployment and service account configuration
    Requires: Veeam Backup for Azure v5+ REST API
#>

[CmdletBinding()]
param (
    [Parameter(Mandatory)][string]$VeeamServer,
    [Parameter(Mandatory)][string]$VeeamApiKey
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Write-Log {
    param([string]$Message, [string]$Level = "INFO")
    Write-Output "[$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')] [$Level] $Message"
}

function Invoke-VeeamAPI {
    param([string]$Method, [string]$Endpoint, [object]$Body = $null)
    $headers = @{
        "x-api-key"    = $VeeamApiKey
        "Content-Type" = "application/json"
        "Accept"       = "application/json"
    }
    $params = @{
        Method  = $Method
        Uri     = "$VeeamServer/api/v8/$Endpoint"
        Headers = $headers
    }
    if ($Body) { $params.Body = $Body | ConvertTo-Json -Depth 10 }
    Invoke-RestMethod @params
}

try {
    Write-Log "=== VEEAM POLICY CONFIGURATION ==="

    # VM + VMSS Policy
    Write-Log "Creating VM and VMSS backup policy"
    $vmPolicy = @{
        name        = "policy-vm-vmss-daily"
        description = "Daily VM and VMSS backup -- Tier 1/2/3 workloads"
        isEnabled   = $true
        backupWindow = @{
            days  = @("Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday")
            hours = @(2)  # 02:00 UTC
        }
        retentionPolicy = @{
            type  = "Daily"
            count = 14
        }
        storageRepository = @{
            type        = "AzureBlob"
            accountName = "<tier1-storage-account>"
            container   = "vm-backups-tier1"
        }
        applicationAwareProcessing = $true
    }
    $vmPolicyResult = Invoke-VeeamAPI -Method POST -Endpoint "policies/vmBackup" -Body $vmPolicy
    Write-Log "VM policy created: $($vmPolicyResult.id)"

    # SQL Policy
    Write-Log "Creating SQL database backup policy"
    $sqlPolicy = @{
        name        = "policy-sql-daily"
        description = "Daily SQL database backup -- BCDRDb"
        isEnabled   = $true
        backupWindow = @{
            days  = @("Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday")
            hours = @(3)  # 03:00 UTC
        }
        retentionPolicy = @{
            type  = "Daily"
            count = 30
        }
    }
    $sqlPolicyResult = Invoke-VeeamAPI -Method POST -Endpoint "policies/sqlBackup" -Body $sqlPolicy
    Write-Log "SQL policy created: $($sqlPolicyResult.id)"

    # Azure Files Policy
    Write-Log "Creating Azure Files backup policy"
    $filesPolicy = @{
        name        = "policy-files-daily"
        description = "Daily Azure File Share backup -- backupfileshare"
        isEnabled   = $true
        backupWindow = @{
            days  = @("Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday")
            hours = @(4)  # 04:00 UTC
        }
        retentionPolicy = @{
            type  = "Daily"
            count = 30
        }
        storageRepository = @{
            type        = "AzureBlob"
            accountName = "<tier23-storage-account>"
            container   = "file-share-backups"
        }
    }
    $filesPolicyResult = Invoke-VeeamAPI -Method POST -Endpoint "policies/fileBackup" -Body $filesPolicy
    Write-Log "Files policy created: $($filesPolicyResult.id)"

    Write-Log "=== VEEAM POLICY CONFIGURATION COMPLETE ==="
    Write-Log "VM + VMSS policy: $($vmPolicyResult.id)"
    Write-Log "SQL policy: $($sqlPolicyResult.id)"
    Write-Log "Files policy: $($filesPolicyResult.id)"

} catch {
    Write-Log "Veeam policy configuration failed: $_" -Level "ERROR"
    throw
}
