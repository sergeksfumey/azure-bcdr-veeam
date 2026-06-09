# Azure Cloud Business Continuity Platform (Veeam for Azure Integration)

[![Case Study](https://img.shields.io/badge/Live%20Case%20Study-sergeksfumey.com-0A66C2?style=flat&logo=google-chrome&logoColor=white)](https://sergeksfumey.com/projects/azure-cloud-business-continuity-platform-(veeam-for-azure-integration))
[![Architecture](https://img.shields.io/badge/Architecture-Cloud%20BCDR-7B2D8B?style=flat)]()
[![Platform](https://img.shields.io/badge/Platform-Veeam%20for%20Azure-blue?style=flat)]()
[![FinOps](https://img.shields.io/badge/FinOps-Tiered%20Storage%20Lifecycle-green?style=flat)]()

> **Design Study** -- Independent architecture exercise for Azure environments. Not associated with a production deployment.

Cloud-native business continuity platform integrating Veeam Backup for Microsoft Azure with policy-driven protection across IaaS VMs, VM Scale Sets, Azure SQL, and Azure File Shares -- centralised orchestration, tiered Blob Storage repository, SQL BACPAC export automation, and Power BI governance reporting.

---

## Architecture Diagram

```mermaid
flowchart TD
    subgraph Workloads["Protected Workloads"]
        VMs["Azure VMs\nTier 1/2/3\nIaaS workloads"]
        VMSS["VM Scale Sets\nLinux WebVMSS\nFlexible orchestration"]
        SQL["Azure SQL Database\nBCDRDb\nPaaS workloads"]
        Files["Azure File Shares\nbackupfileshare 100TiB"]
    end

    subgraph Veeam["Veeam Backup for Azure"]
        VeeamAppliance["Veeam Appliance VM\nFSBackupVM\nManaged Identity"]
        VMPolicy["VM + VMSS Policy\nDaily backup\nSnapshot-based"]
        SQLPolicy["SQL Policy\nNative PITR\n+ BACPAC export"]
        FilesPolicy["Files Policy\nSnapshot + Veeam agent"]
    end

    subgraph Storage["Tiered Blob Repository"]
        Hot["Hot tier\n0-7 days\nFrequent recovery"]
        Cool["Cool tier\n8-30 days\nOperational window"]
        Archive["Archive tier\n91+ days\nCompliance retention"]
    end

    subgraph Automation["Automation Layer"]
        Runbook["Azure Automation Runbook\nBACPAC export\nManaged Identity auth"]
    end

    subgraph Monitoring["Monitoring and Reporting"]
        LA["Log Analytics\nBackup diagnostics"]
        PowerBI["Power BI\nKPI dashboard\nFinOps reporting"]
    end

    VMs --> VMPolicy
    VMSS --> VMPolicy
    SQL --> SQLPolicy
    Files --> FilesPolicy
    VMPolicy --> VeeamAppliance
    SQLPolicy --> VeeamAppliance
    FilesPolicy --> VeeamAppliance
    SQL --> Runbook
    VeeamAppliance --> Hot
    Runbook --> Hot
    Hot -->|lifecycle policy| Cool
    Cool -->|lifecycle policy| Archive
    VeeamAppliance --> LA
    Runbook --> LA
    LA --> PowerBI
```

---

## Recovery Objectives

| Workload | Criticality | Target RPO | Target RTO | Recovery Mechanism |
|---|---|---|---|---|
| Azure VMs -- Mission Critical | Tier 1 | 1 hour | 2 hours | Veeam snapshot restore |
| Azure VMs -- Business Important | Tier 2 | 4 hours | 4 hours | Veeam backup restore |
| Azure VMs -- Standard | Tier 3 | 24 hours | 8 hours | Veeam backup restore |
| Azure SQL Database | Tier 2 | 1 hour | 4 hours | Native PITR + BACPAC export |
| Azure File Shares | Tier 2 | 4 hours | 2 hours | Snapshot restore + Veeam |
| VM Scale Sets | Tier 2 | 4 hours | 4 hours | Image + configuration restore |

---

## Executive Summary

Architected a cloud-native business continuity and backup platform integrating Veeam Backup for Microsoft Azure with Azure-native storage, automation, monitoring, and resilience services -- delivering centralised recovery governance, policy-driven retention management, workload-aware backup orchestration, and scalable RPO/RTO enforcement across IaaS, PaaS, and storage workloads.

The architecture addresses the challenge of heterogeneous Azure workload protection -- where VMs, PaaS SQL databases, and Azure File Shares each require distinct backup methodologies that native Azure Backup alone cannot govern consistently through a single operational platform.

---

## Architecture Principles

- Centralised continuity orchestration -- single platform governing backup across all workload categories
- Workload-aware protection -- backup methodology matched to workload characteristics and RPO requirements
- Policy-driven governance -- schedules, retention windows, and storage tiers defined through policies
- Automation-first workflows -- backup operations, SQL exports, and lifecycle transitions without manual intervention
- Scalable cloud-native architecture -- no on-premises backup infrastructure dependencies
- Secure identity-driven integration -- Managed Identity as the default authentication model
- Separation of orchestration, storage, automation, and monitoring -- independent failure modes
- Recovery readiness validation -- backup completeness must be regularly tested, not assumed

---

## Why Veeam over Native Azure Backup Alone

| Capability | Azure Backup | Veeam for Azure |
|---|---|---|
| VM backup | Native | Enhanced flexibility |
| Cross-workload unified console | Limited | Single pane of glass |
| Custom retention policies | Limited | Granular policy control |
| File-level recovery from VM backup | Limited | Direct file-level restore |
| VMSS instance-level protection | Limited | Agent-based coverage |
| Cost visibility per workload | Absent | Integrated reporting |
| Script-driven recovery orchestration | Limited | API-driven workflows |

Veeam and Azure Backup are used complementarily -- Azure Backup handles native workload snapshots, Veeam provides the governance and recovery layer above them.

---

## Architecture Layers

### 1. Infrastructure Layer -- Protected Workloads

IaaS -- Azure VMs:
- Veeam agent-based or agentless snapshot backup
- VSS application-consistent backup for Windows workloads
- Tier 1: hourly | Tier 2: every 4 hours | Tier 3: daily

IaaS -- VM Scale Sets:
- Stateless VMSS: VM image backup + configuration-as-code
- Stateful VMSS: Veeam agent integration for persistent data disks
- Custom image retained in Azure Compute Gallery for rapid rebuild

PaaS -- Azure SQL Database:
- Native PITR: primary recovery for operational incidents
- BACPAC export automation: portable copies independent of Azure SQL service
- Long-term retention (LTR): regulatory compliance beyond native PITR windows

Storage -- Azure File Shares:
- Snapshot-based protection for fast operational recovery
- Veeam backup policy: retention beyond snapshot windows

### 2. Veeam Orchestration Layer

Core capabilities:
- Centralised backup policy management across all registered workload endpoints
- Workload-specific orchestration: policy-driven schedule, retention, and storage tier
- Automated retention enforcement: copies beyond retention window automatically removed
- Recovery workflow management: VM restore, file-level, disk-level from single console
- Cross-workload governance: unified job status visibility and alert management

Veeam appliance (FSBackupVM):
- Deployed as Azure Marketplace VM in France Central
- Managed Identity for Azure resource access -- no service principal secrets
- Service Principal for scoped integrations where Managed Identity not supported
- SP credentials stored in Azure Key Vault -- never hardcoded

### 3. Tiered Blob Storage Repository

| Backup Age | Storage Tier | Latency | Cost |
|---|---|---|---|
| 0-7 days | Hot | Milliseconds | Highest |
| 8-30 days | Cool | Milliseconds | Reduced |
| 31-90 days | Cold | Hours | Low |
| 91+ days | Archive | Hours (rehydration) | Lowest |

Storage design:
- Separate storage accounts: Tier 1 vs Tier 2/3 (prevents throttling)
- GRS for Tier 1 repositories: survives regional Azure outage
- LRS for Tier 3 and archive: appropriate cost-performance trade-off
- Lifecycle policies: automated tier transitions based on last-modified date

NOTE: Immutable blob storage not currently implemented. Azure Blob time-based retention locks should be treated as a production deployment requirement to address ransomware backup deletion risk.

### 4. Automation Layer

SQL BACPAC export runbook:
- Scheduled daily export of Azure SQL databases to Blob Storage
- Managed Identity authentication -- no hardcoded credentials
- Export validation before removing previous copy
- Alert notification on export failure

Deployment automation:
- PowerShell + Azure CLI: Veeam appliance config, policy assignment, repository setup
- Runbook-driven recovery preparation for declared DR events

### 5. Security Layer

| Control | Implementation |
|---|---|
| Primary auth | Managed Identity (Veeam appliance + Azure Automation) |
| Scoped integration | Service Principal (minimum permissions, Key Vault stored) |
| Backup admins | Backup Contributor role |
| Governance stakeholders | Backup Reader role (read-only) |
| Recovery operators | Recovery Operator role (scoped to specific vaults) |

### 6. Monitoring and Reporting Layer

Veeam Console (operational):
- Real-time backup job status: success, warning, failure per policy
- Recovery point inventory: restore points per workload with age and tier
- Retention compliance monitoring
- Email/webhook alerts for job failures and policy violations

Azure Monitor (infrastructure):
- Backup vault diagnostic logs to Log Analytics
- Alert rules: job failures, storage capacity, Automation Runbook failures
- Metric alerts: SQL export completion and BACPAC size anomalies

Power BI (executive):
- BCDR KPI dashboard: coverage %, RPO compliance, recovery test results
- Storage cost trending by workload tier (FinOps)
- Compliance reporting: retention policy adherence across all workloads

---

## Design Decisions

### ADR-001 -- Veeam Complementing Native Azure Backup
**Decision:** Veeam for Azure as governance layer above native Azure Backup
**Rationale:** Azure Backup lacks cross-workload governance console, granular file-level recovery, and orchestration flexibility. Veeam adds unified governance and recovery capabilities. Both platforms used complementarily.
**Trade-off:** Dual platform management complexity. Mitigated through unified Veeam Console.

### ADR-002 -- Workload-Specific Backup Policies
**Decision:** Separate policies per workload criticality tier
**Rationale:** Uniform policies create over-protection of non-critical workloads (cost) or under-protection of critical workloads (risk). Workload-specific policies optimise both simultaneously.
**Trade-off:** More policies to manage. Mitigated through policy-as-code templates.

### ADR-003 -- SQL BACPAC Export Automation
**Decision:** Azure Automation Runbook for scheduled BACPAC exports
**Rationale:** Native Azure SQL PITR cannot produce portable backup files for compliance evidence outside Azure or cross-environment recovery. BACPAC exports provide self-contained files independent of Azure SQL service.
**Trade-off:** Export CPU/IO impact on database. Schedule during off-peak hours. Large databases may require duration assessment.

### ADR-004 -- Managed Identity as Primary Auth
**Decision:** Managed Identity for Veeam appliance and Azure Automation
**Rationale:** Service principal credentials require rotation, secure storage, and create leak risk. Managed Identity eliminates credential management for supported scenarios.
**Trade-off:** Managed Identity not supported in all scenarios -- Service Principal used for exceptions.

### ADR-005 -- Tiered Storage Lifecycle
**Decision:** Automated Hot/Cool/Cold/Archive transitions via lifecycle policies
**Rationale:** Hot tier for all backup ages is unnecessarily expensive. Automated tiering based on age optimises cost without manual overhead.
**Trade-off:** Archive rehydration latency (hours). Mitigated by retaining recent copies in Hot/Cool.

### ADR-006 -- Power BI for Executive Reporting
**Decision:** Power BI dashboards for governance stakeholder reporting
**Rationale:** Veeam Console is not accessible to governance stakeholders. Power BI transforms backup operational data into governance-oriented KPI reporting.
**Trade-off:** Data refresh latency (not real-time). Real-time monitoring via Veeam Console or Azure Monitor alerts.

---

## Technologies

| Category | Technologies |
|---|---|
| Backup Platform | Veeam Backup for Microsoft Azure |
| Cloud Infrastructure | Azure VMs · VM Scale Sets · Azure SQL · Azure File Shares |
| Storage | Azure Blob Storage (Hot, Cool, Cold, Archive) |
| Automation | Azure Automation Runbooks · PowerShell · Azure CLI |
| Identity and Security | Managed Identity · Service Principal · Azure Key Vault · Azure RBAC |
| Monitoring | Veeam Console · Azure Monitor · Log Analytics · Power BI |

---

## Repository Structure
```
azure-bcdr-veeam/
├── terraform/
│   ├── modules/
│   │   ├── backup-storage/
│   │   └── automation-account/
│   └── environments/
│       └── prod/
├── runbooks/
│   ├── Export-SQLtoBACPAC.ps1
│   ├── Invoke-VeeamRecoveryTest.ps1
│   └── Get-BCDRComplianceReport.ps1
├── scripts/
│   ├── Configure-VeeamPolicies.ps1
│   └── Set-StorageLifecycle.ps1
├── kql/
│   ├── backup-job-health.kql
│   └── sql-export-monitoring.kql
├── docs/
│   ├── architecture.md
│   └── finops-storage-guide.md
└── pipelines/
    └── azure-pipelines.yml
```
---

## Key Trade-offs Summary

| Decision | Benefit | Trade-off |
|---|---|---|
| Veeam + Azure Backup | Unified governance + native strengths | Dual platform management |
| Workload-specific policies | Cost and risk optimisation | More policies to manage |
| BACPAC export automation | Portable compliance backups | CPU/IO impact during export |
| Managed Identity | No credential management | Not supported in all scenarios |
| Tiered storage lifecycle | Cost optimisation at scale | Archive rehydration latency |
| NO immutable storage (current) | Simpler architecture | Ransomware backup deletion risk |

---

## Future Evolution

- Immutable blob storage: Azure Blob time-based retention locks (production requirement)
- Cross-region recovery: secondary Veeam appliance + GRS-replicated repositories
- Automated recovery validation: scheduled restore tests without manual execution
- Terraform IaC modules: Veeam appliance, policies, and storage configuration
- Cyber recovery vault: isolated recovery environment for ransomware scenarios
- FinOps-driven tier optimisation via Azure Cost Management integration

---

*Part of the [sergeksfumey](https://github.com/sergeksfumey) infrastructure architecture portfolio · [sergeksfumey.com](https://sergeksfumey.com)*
