# Tenant Rent History Tracking System

A comprehensive SQL data model for tracking tenants, properties, rent changes, adjustments, and void periods — with analytical views for current rent, full history, and occupancy reporting.

---

## Architecture

```
┌─────────────────────────────────────────┐
│              Data Model                  │
│                                         │
│  dbo.Properties ──┐                     │
│                   │                     │
│  dbo.Tenants ─────┼── dbo.TenantLeases  │
│                   │         │           │
│  dbo.RentSchedule ┘         │           │
│          │                  │           │
│  dbo.RentAdjustments        │           │
│          │                  │           │
│  dbo.VoidPeriods ───────────┘           │
└────────────────────┬────────────────────┘
                     │
                     ▼
┌─────────────────────────────────────────┐
│              SQL Views                   │
│                                         │
│  vw_CurrentRent       (live rent)        │
│  vw_RentHistory       (full timeline)    │
│  vw_VoidPeriods       (occupancy gaps)   │
│  vw_TenantSummary     (tenant overview)  │
│  vw_AnnualIncome      (yearly totals)    │
└─────────────────────────────────────────┘
```

---

## Project Structure

```
8-tenant-rent-history-tracking
├── README.md
├── sql
│   ├── 01_schema.sql               # All table definitions
│   ├── 02_sample_data.sql          # Demo INSERT statements
│   ├── 03_views.sql                # Analytical views
│   ├── 04_stored_procs.sql         # Rent change + void procs
│   └── 05_queries.sql              # Example reporting queries
└── sample-data
    └── tenants.csv
```

---

## Data Model

### Core Tables

**dbo.Properties** — Property master data
**dbo.Tenants** — Tenant personal details (name, contact)
**dbo.TenantLeases** — Links tenant to property with lease dates
**dbo.RentSchedule** — Rent amount history with effective dates
**dbo.RentAdjustments** — One-off adjustments (credits, arrears)
**dbo.VoidPeriods** — Gaps between tenancies per property

### Key Design Decisions

- `RentSchedule` uses an **effective date pattern** — every rent change creates a new row rather than updating existing. This preserves the full history.
- `TenantLeases` allows multiple leases per tenant (if they move between properties) and multiple tenants per property over time.
- `VoidPeriods` is auto-managed via triggers when a lease ends without a new one starting.

---

## Views Summary

### vw_CurrentRent
Returns the current (most recent effective) rent for each active tenancy.

```sql
-- Uses ROW_NUMBER() to find latest rent record per property
ROW_NUMBER() OVER (PARTITION BY PropertyID ORDER BY EffectiveDate DESC)
```

### vw_RentHistory
Full timeline of rent changes per property — useful for audits and disputes.

```sql
-- Uses LAG() to show previous rent and change amount
LAG(RentAmount) OVER (PARTITION BY PropertyID ORDER BY EffectiveDate)
```

### vw_VoidPeriods
All void periods with duration and estimated income lost.

### vw_TenantSummary
One row per tenant showing: current property, lease dates, current rent, total paid, arrears flag.

### vw_AnnualIncome
Year-by-year income per property with year-on-year comparison.

---

## Example Queries

```sql
-- Current rent for all active properties
SELECT * FROM dbo.vw_CurrentRent ORDER BY PropertyName;

-- Properties with no rent increase in 2+ years
SELECT PropertyID, PropertyName, MAX(EffectiveDate) AS LastReviewDate
FROM dbo.vw_RentHistory
GROUP BY PropertyID, PropertyName
HAVING MAX(EffectiveDate) < DATEADD(YEAR, -2, GETDATE());

-- Total income lost to voids this year
SELECT SUM(EstimatedIncomeLost) AS TotalVoidLoss
FROM dbo.vw_VoidPeriods
WHERE YEAR(VoidStartDate) = YEAR(GETDATE());
```

---

## Skills Demonstrated
- Effective date data modelling pattern
- SQL window functions (ROW_NUMBER, LAG, LEAD)
- Complex multi-table view design
- Audit trail / history preservation
- Property sector domain knowledge
- Tenant lifecycle tracking
