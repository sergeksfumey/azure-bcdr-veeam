# FinOps Storage Governance Guide

## Storage Cost Model

Backup storage cost drivers:
1. Data volume: total GB stored per tier
2. Tier: Hot > Cool > Cold > Archive per GB/month
3. Access: retrieval costs apply for Cool, Cold, Archive
4. Replication: GRS costs ~2x LRS per GB

Cost optimisation strategy:
- Keep only recent backups in Hot tier (7 days)
- Automated lifecycle transitions reduce manual management overhead
- LRS for standard workloads (Tier 3) reduces replication cost
- Archive tier for compliance retention > 90 days

## Estimated Monthly Cost Breakdown

Hot tier (0-7 days):
- ~7 days of daily VM snapshots + BACPAC exports
- High transaction cost (frequent backup write operations)
- Benefit: fastest recovery (millisecond access)

Cool tier (8-30 days):
- ~23 days of backup data
- Lower storage cost, same access latency as Hot
- Ideal for: operational recovery window (most restores from this tier)

Archive tier (91+ days):
- Lowest storage cost per GB
- Rehydration required before restore (hours)
- Use case: compliance retention, rarely restored

## Power BI Dashboard Data Sources

Data connections for Power BI BCDR dashboard:
1. Azure Monitor Logs (Log Analytics workspace)
   - Backup job success/failure rates
   - Recovery point age distribution
   - Automation runbook execution history
2. Azure Storage Metrics (via Azure Monitor)
   - Storage utilisation per tier and container
   - Transaction volume and costs
3. Azure Cost Management exports
   - Actual storage costs per storage account
   - Monthly cost trends

Refresh schedule:
- Operational data: hourly (job status, recovery points)
- Cost data: daily (storage costs update with billing cycle lag)
- Compliance reporting: daily (sufficient for governance reporting)

## Cost Governance KPIs

Track monthly:
- Total backup storage cost vs budget
- Cost per protected VM (identify outliers)
- Archive tier growth rate (compliance retention accumulation)
- Recovery test frequency (validates backup ROI)

Alert thresholds:
- Storage account > 80% capacity: review retention policies or expand quota
- Monthly cost increase > 20% MoM: investigate backup size growth
- Zero BACPAC exports in 48 hours: automation failure investigation
