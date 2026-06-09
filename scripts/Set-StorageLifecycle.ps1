<#
.SYNOPSIS
    Validates and reports on Azure Blob Storage lifecycle policy configuration.

.DESCRIPTION
    Checks that lifecycle management policies are correctly configured
    for the Veeam backup storage accounts.
    Reports current tier distribution of backup blobs.

.PARAMETER ResourceGroup
    Azure resource group.

.PARAMETER StorageAccountName
    Storage account to validate.
#>

[CmdletBinding()]
param (
    [Parameter(Mandatory)][string]$ResourceGroup,
    [Parameter(Mandatory)][string]$StorageAccountName
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Write-Log {
    param([string]$Message, [string]$Level = "INFO")
    Write-Output "[$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')] [$Level] $Message"
}

try {
    Write-Log "=== STORAGE LIFECYCLE VALIDATION ==="
    Write-Log "Storage Account: $StorageAccountName"

    $policy = Get-AzStorageAccountManagementPolicy `
        -ResourceGroupName $ResourceGroup `
        -StorageAccountName $StorageAccountName -ErrorAction SilentlyContinue

    if ($policy) {
        Write-Log "Lifecycle policy found: $($policy.Rules.Count) rules configured"
        foreach ($rule in $policy.Rules) {
            Write-Log "  Rule: $($rule.Name) | Enabled: $($rule.Enabled)"
            if ($rule.Definition.Actions.BaseBlob.TierToCoolAfterDaysModificationGreaterThan) {
                Write-Log "    Cool: after $($rule.Definition.Actions.BaseBlob.TierToCoolAfterDaysModificationGreaterThan) days"
            }
            if ($rule.Definition.Actions.BaseBlob.TierToArchiveAfterDaysModificationGreaterThan) {
                Write-Log "    Archive: after $($rule.Definition.Actions.BaseBlob.TierToArchiveAfterDaysModificationGreaterThan) days"
            }
            if ($rule.Definition.Actions.BaseBlob.DeleteAfterDaysModificationGreaterThan) {
                Write-Log "    Delete: after $($rule.Definition.Actions.BaseBlob.DeleteAfterDaysModificationGreaterThan) days"
            }
        }
    } else {
        Write-Log "No lifecycle policy found -- configure via Terraform or Azure portal" -Level "WARNING"
    }

    # Report blob tier distribution
    Write-Log "Retrieving blob tier distribution"
    $ctx = New-AzStorageContext -StorageAccountName $StorageAccountName -UseConnectedAccount
    $containers = Get-AzStorageContainer -Context $ctx

    foreach ($container in $containers) {
        $blobs   = Get-AzStorageBlob -Context $ctx -Container $container.Name
        $hotBlobs     = ($blobs | Where-Object { $_.ICloudBlob.Properties.StandardBlobTier -eq "Hot" }).Count
        $coolBlobs    = ($blobs | Where-Object { $_.ICloudBlob.Properties.StandardBlobTier -eq "Cool" }).Count
        $archiveBlobs = ($blobs | Where-Object { $_.ICloudBlob.Properties.StandardBlobTier -eq "Archive" }).Count
        Write-Log "Container: $($container.Name) | Hot: $hotBlobs | Cool: $coolBlobs | Archive: $archiveBlobs"
    }

    Write-Log "=== LIFECYCLE VALIDATION COMPLETE ==="

} catch {
    Write-Log "Lifecycle validation failed: $_" -Level "ERROR"
    throw
}
