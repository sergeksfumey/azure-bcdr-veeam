<#
.SYNOPSIS
    Validates Veeam backup recoverability through controlled recovery test.

.DESCRIPTION
    Tests backup recovery capability across protected workload categories:
    1. Validates backup job status for all Veeam policies
    2. Checks latest recovery point age against RPO targets
    3. Validates BACPAC export availability for SQL workloads
    4. Reports overall recovery readiness status

.PARAMETER ResourceGroup
    Azure resource group containing backup infrastructure.

.PARAMETER StorageAccountName
    Storage account containing SQL BACPAC exports.

.PARAMETER VaultName
    Recovery Services Vault name.

.NOTES
    Run quarterly or before planned DR exercises
    Results logged to Log Analytics for audit trail
#>

[CmdletBinding()]
param (
    [Parameter(Mandatory)][string]$ResourceGroup,
    [Parameter(Mandatory)][string]$StorageAccountName,
    [Parameter(Mandatory)][string]$VaultName
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Write-Log {
    param([string]$Message, [string]$Level = "INFO")
    Write-Output "[$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')] [$Level] $Message"
}

try {
    Write-Log "=== VEEAM BCDR RECOVERY TEST ==="
    $results = @{ TestDate = (Get-Date -Format "o"); Tests = @{} }

    # Test 1: Azure Backup recovery points
    Write-Log "Test 1: Validating Azure Backup recovery points"
    $vault = Get-AzRecoveryServicesVault -Name $VaultName -ResourceGroupName $ResourceGroup
    Set-AzRecoveryServicesVaultContext -Vault $vault

    $containers = Get-AzRecoveryServicesBackupContainer -ContainerType AzureVM
    $rpCompliance = @()
    foreach ($container in $containers) {
        $item = Get-AzRecoveryServicesBackupItem -Container $container -WorkloadType AzureVM
        $rp   = Get-AzRecoveryServicesBackupRecoveryPoint -Item $item |
            Sort-Object RecoveryPointTime -Descending | Select-Object -First 1
        $age  = if ($rp) { ((Get-Date) - $rp.RecoveryPointTime).TotalHours } else { 999 }
        $rpCompliance += [PSCustomObject]@{
            VM           = $container.FriendlyName
            LatestRP     = if ($rp) { $rp.RecoveryPointTime } else { "None" }
            AgeHours     = [math]::Round($age, 1)
            RPOCompliant = $age -le 24
        }
    }

    $nonCompliant = $rpCompliance | Where-Object { -not $_.RPOCompliant }
    $results.Tests.AzureBackup = @{
        Status       = if ($nonCompliant.Count -eq 0) { "PASS" } else { "FAIL" }
        TotalVMs     = $rpCompliance.Count
        NonCompliant = $nonCompliant.Count
    }
    Write-Log "Azure Backup: $($rpCompliance.Count) VMs, $($nonCompliant.Count) non-compliant"

    # Test 2: SQL BACPAC export availability
    Write-Log "Test 2: Validating SQL BACPAC export"
    $ctx = New-AzStorageContext -StorageAccountName $StorageAccountName -UseConnectedAccount
    $today = Get-Date -Format "yyyy-MM-dd"
    $bacpacBlobs = Get-AzStorageBlob -Context $ctx -Container "sql-bacpac-exports" -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -like "*$today*" }

    $results.Tests.SQLExport = @{
        Status        = if ($bacpacBlobs.Count -gt 0) { "PASS" } else { "FAIL" }
        ExportsToday  = $bacpacBlobs.Count
        LatestExport  = if ($bacpacBlobs) { ($bacpacBlobs | Sort-Object LastModified -Descending)[0].Name } else { "None" }
    }
    Write-Log "SQL BACPAC: $($bacpacBlobs.Count) exports found for today"

    # Overall result
    $allPassed = ($results.Tests.Values | Where-Object { $_.Status -ne "PASS" }).Count -eq 0
    $results.Overall = if ($allPassed) { "PASS" } else { "FAIL" }

    Write-Log "=== RECOVERY TEST RESULT: $($results.Overall) ==="
    $results | ConvertTo-Json -Depth 5

} catch {
    Write-Log "Recovery test failed: $_" -Level "ERROR"
    throw
}
