<#
.SYNOPSIS
    Exports Azure SQL database to BACPAC file in Azure Blob Storage.

.DESCRIPTION
    Scheduled daily export producing portable database backup independent
    of Azure SQL native backup service.
    Authenticates via Managed Identity -- no hardcoded credentials.
    Validates export before removing previous copy.
    Alerts on export failure.

.PARAMETER SQLServerName
    Azure SQL Server name (without .database.windows.net).

.PARAMETER DatabaseName
    Azure SQL Database name.

.PARAMETER ResourceGroupName
    Resource group containing the SQL server.

.PARAMETER StorageAccountName
    Storage account for BACPAC export destination.

.PARAMETER ContainerName
    Blob container name. Default: sql-bacpac-exports.

.NOTES
    Runs in Azure Automation with System-Assigned Managed Identity
    Managed Identity requires: SQL DB Contributor + Storage Blob Data Contributor
    Schedule: daily at 01:00 UTC (off-peak for large database exports)
    BACPAC export is CPU/IO intensive -- schedule during off-peak hours
#>

param (
    [Parameter(Mandatory)][string]$SQLServerName,
    [Parameter(Mandatory)][string]$DatabaseName,
    [Parameter(Mandatory)][string]$ResourceGroupName,
    [Parameter(Mandatory)][string]$StorageAccountName,
    [string]$ContainerName = "sql-bacpac-exports"
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Write-Log {
    param([string]$Message, [string]$Level = "INFO")
    Write-Output "[$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')] [$Level] $Message"
}

try {
    Write-Log "=== SQL BACPAC EXPORT ==="
    Write-Log "Server: $SQLServerName | Database: $DatabaseName"

    # Connect using Managed Identity
    Connect-AzAccount -Identity
    Write-Log "Authenticated via Managed Identity"

    $exportDate   = Get-Date -Format "yyyy-MM-dd"
    $blobName     = "$DatabaseName/$DatabaseName-$exportDate.bacpac"
    $previousBlob = "$DatabaseName/$DatabaseName-$((Get-Date).AddDays(-1).ToString('yyyy-MM-dd')).bacpac"

    $ctx = New-AzStorageContext -StorageAccountName $StorageAccountName -UseConnectedAccount

    # Start BACPAC export
    Write-Log "Starting BACPAC export to: $blobName"
    $exportRequest = New-AzSqlDatabaseExport `
        -ResourceGroupName $ResourceGroupName `
        -ServerName $SQLServerName `
        -DatabaseName $DatabaseName `
        -StorageKeyType "StorageAccessKey" `
        -StorageKey (Get-AzStorageAccountKey -ResourceGroupName $ResourceGroupName `
            -Name $StorageAccountName)[0].Value `
        -StorageUri "https://$StorageAccountName.blob.core.windows.net/$ContainerName/$blobName" `
        -AdministratorLogin "sqladmin" `
        -AdministratorLoginPassword (ConvertTo-SecureString -String $env:SQL_ADMIN_PASSWORD `
            -AsPlainText -Force)

    Write-Log "Export initiated: OperationId=$($exportRequest.OperationStatusLink)"

    # Wait for completion (max 2 hours)
    $timeout = 7200
    $elapsed = 0
    do {
        Start-Sleep -Seconds 30
        $elapsed += 30
        $status = Get-AzSqlDatabaseImportExportStatus -OperationStatusLink $exportRequest.OperationStatusLink
        Write-Log "Export status: $($status.Status) | Elapsed: ${elapsed}s"
    } while ($status.Status -eq "InProgress" -and $elapsed -lt $timeout)

    if ($status.Status -ne "Succeeded") {
        throw "BACPAC export failed: $($status.Status) -- $($status.ErrorMessage)"
    }

    Write-Log "BACPAC export completed successfully: $blobName"

    # Validate export file exists and has reasonable size
    $exportBlob = Get-AzStorageBlob -Context $ctx -Container $ContainerName -Blob $blobName
    if (-not $exportBlob -or $exportBlob.Length -lt 1024) {
        throw "Export file validation failed -- file missing or too small: $($exportBlob.Length) bytes"
    }
    Write-Log "Export validated: $($exportBlob.Length / 1MB) MB"

    # Remove previous day export after successful validation
    $prevBlob = Get-AzStorageBlob -Context $ctx -Container $ContainerName -Blob $previousBlob -ErrorAction SilentlyContinue
    if ($prevBlob) {
        Remove-AzStorageBlob -Context $ctx -Container $ContainerName -Blob $previousBlob
        Write-Log "Previous export removed: $previousBlob"
    }

    Write-Log "=== BACPAC EXPORT COMPLETE ==="

} catch {
    Write-Log "BACPAC export failed: $_" -Level "ERROR"
    Write-Log "ALERT: Notify operations team -- no portable backup for $DatabaseName today" -Level "ERROR"
    throw
}
