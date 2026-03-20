-- ============================================================
-- 01_schema.sql
-- Tenant Rent History Tracking — full data model
-- ============================================================

-- -------------------------------------------------------
-- Properties
-- -------------------------------------------------------
CREATE TABLE dbo.Properties (
    PropertyID      INT             PRIMARY KEY,
    PropertyRef     NVARCHAR(20)    NOT NULL UNIQUE,   -- e.g. PROP-001
    PropertyName    NVARCHAR(200)   NOT NULL,
    PropertyType    NVARCHAR(50),
    Address1        NVARCHAR(200),
    Town            NVARCHAR(100),
    PostCode        NVARCHAR(20),
    Bedrooms        TINYINT,
    CreatedDate     DATE            DEFAULT GETDATE()
);

-- -------------------------------------------------------
-- Tenants
-- -------------------------------------------------------
CREATE TABLE dbo.Tenants (
    TenantID        INT             PRIMARY KEY,
    TenantRef       NVARCHAR(20)    NOT NULL UNIQUE,   -- e.g. TEN-001
    FirstName       NVARCHAR(100)   NOT NULL,
    LastName        NVARCHAR(100)   NOT NULL,
    Email           NVARCHAR(200),
    Phone           NVARCHAR(30),
    DateOfBirth     DATE,
    CreatedDate     DATE            DEFAULT GETDATE()
);

-- -------------------------------------------------------
-- TenantLeases — links tenant to property over time
-- -------------------------------------------------------
CREATE TABLE dbo.TenantLeases (
    LeaseID         INT             IDENTITY(1,1) PRIMARY KEY,
    TenantID        INT             NOT NULL REFERENCES dbo.Tenants(TenantID),
    PropertyID      INT             NOT NULL REFERENCES dbo.Properties(PropertyID),
    LeaseStartDate  DATE            NOT NULL,
    LeaseEndDate    DATE,                               -- NULL = current tenant
    LeaseType       NVARCHAR(50)    DEFAULT 'AST',      -- AST, Periodic, Fixed
    IsActive        AS (CASE WHEN LeaseEndDate IS NULL THEN CAST(1 AS BIT) ELSE CAST(0 AS BIT) END),
    CreatedDate     DATE            DEFAULT GETDATE()
);

-- -------------------------------------------------------
-- RentSchedule — effective date pattern for rent history
-- Never UPDATE; always INSERT a new row for each change
-- -------------------------------------------------------
CREATE TABLE dbo.RentSchedule (
    ScheduleID      INT             IDENTITY(1,1) PRIMARY KEY,
    LeaseID         INT             NOT NULL REFERENCES dbo.TenantLeases(LeaseID),
    PropertyID      INT             NOT NULL REFERENCES dbo.Properties(PropertyID),
    RentAmount      DECIMAL(10,2)   NOT NULL,
    EffectiveDate   DATE            NOT NULL,           -- Date new rent applies from
    ChangeReason    NVARCHAR(200),                      -- Annual review / Re-let / Adjustment
    CreatedDate     DATETIME2       DEFAULT GETDATE(),
    CreatedBy       NVARCHAR(200)   DEFAULT SYSTEM_USER,
    CONSTRAINT CK_RentSchedule_Amount CHECK (RentAmount > 0)
);

-- -------------------------------------------------------
-- RentAdjustments — one-off credits, charges, arrears
-- -------------------------------------------------------
CREATE TABLE dbo.RentAdjustments (
    AdjustmentID    INT             IDENTITY(1,1) PRIMARY KEY,
    LeaseID         INT             NOT NULL REFERENCES dbo.TenantLeases(LeaseID),
    PropertyID      INT             NOT NULL REFERENCES dbo.Properties(PropertyID),
    AdjustmentDate  DATE            NOT NULL,
    AdjustmentType  NVARCHAR(50)    NOT NULL,           -- Credit / Charge / Arrears / Deposit
    Amount          DECIMAL(10,2)   NOT NULL,           -- Positive = charge, Negative = credit
    Description     NVARCHAR(500),
    CreatedDate     DATETIME2       DEFAULT GETDATE()
);

-- -------------------------------------------------------
-- VoidPeriods — gaps between tenancies
-- -------------------------------------------------------
CREATE TABLE dbo.VoidPeriods (
    VoidID          INT             IDENTITY(1,1) PRIMARY KEY,
    PropertyID      INT             NOT NULL REFERENCES dbo.Properties(PropertyID),
    VoidStartDate   DATE            NOT NULL,
    VoidEndDate     DATE,                               -- NULL = still void
    VoidReason      NVARCHAR(200),
    CreatedDate     DATETIME2       DEFAULT GETDATE()
);

-- Indexes
CREATE INDEX IX_RentSchedule_PropertyID   ON dbo.RentSchedule   (PropertyID, EffectiveDate DESC);
CREATE INDEX IX_TenantLeases_PropertyID   ON dbo.TenantLeases   (PropertyID);
CREATE INDEX IX_TenantLeases_TenantID     ON dbo.TenantLeases   (TenantID);
CREATE INDEX IX_VoidPeriods_PropertyID    ON dbo.VoidPeriods     (PropertyID, VoidStartDate);
GO

-- ============================================================
-- 03_views.sql
-- ============================================================

-- -------------------------------------------------------
-- vw_CurrentRent — latest effective rent per property
-- -------------------------------------------------------
CREATE OR ALTER VIEW dbo.vw_CurrentRent AS
WITH RankedRent AS (
    SELECT
        rs.PropertyID,
        p.PropertyName,
        p.PropertyRef,
        p.Town,
        rs.RentAmount,
        rs.EffectiveDate,
        rs.ChangeReason,
        tl.TenantID,
        t.FirstName + ' ' + t.LastName     AS TenantName,
        tl.LeaseStartDate,
        ROW_NUMBER() OVER (
            PARTITION BY rs.PropertyID
            ORDER BY rs.EffectiveDate DESC
        )                                  AS RowNum
    FROM dbo.RentSchedule rs
    INNER JOIN dbo.Properties p ON rs.PropertyID = p.PropertyID
    INNER JOIN dbo.TenantLeases tl ON rs.LeaseID = tl.LeaseID AND tl.LeaseEndDate IS NULL
    INNER JOIN dbo.Tenants t ON tl.TenantID = t.TenantID
)
SELECT
    PropertyID, PropertyRef, PropertyName, Town,
    TenantID, TenantName, LeaseStartDate,
    RentAmount      AS CurrentRent,
    EffectiveDate   AS RentEffectiveFrom,
    ChangeReason    AS LastChangeReason
FROM RankedRent
WHERE RowNum = 1;
GO

-- -------------------------------------------------------
-- vw_RentHistory — full audit trail of rent changes
-- -------------------------------------------------------
CREATE OR ALTER VIEW dbo.vw_RentHistory AS
SELECT
    rs.ScheduleID,
    p.PropertyRef,
    p.PropertyName,
    t.FirstName + ' ' + t.LastName          AS TenantName,
    rs.EffectiveDate,
    rs.RentAmount,
    LAG(rs.RentAmount) OVER (
        PARTITION BY rs.PropertyID ORDER BY rs.EffectiveDate
    )                                       AS PreviousRent,
    rs.RentAmount - LAG(rs.RentAmount) OVER (
        PARTITION BY rs.PropertyID ORDER BY rs.EffectiveDate
    )                                       AS RentChangeAmount,
    ROUND(
        CASE WHEN LAG(rs.RentAmount) OVER (PARTITION BY rs.PropertyID ORDER BY rs.EffectiveDate) IS NULL THEN NULL
        ELSE (rs.RentAmount - LAG(rs.RentAmount) OVER (PARTITION BY rs.PropertyID ORDER BY rs.EffectiveDate))
             / LAG(rs.RentAmount) OVER (PARTITION BY rs.PropertyID ORDER BY rs.EffectiveDate) * 100
        END, 2)                             AS RentChangePct,
    rs.ChangeReason,
    rs.CreatedBy
FROM dbo.RentSchedule rs
INNER JOIN dbo.Properties p  ON rs.PropertyID = p.PropertyID
INNER JOIN dbo.TenantLeases tl ON rs.LeaseID = tl.LeaseID
INNER JOIN dbo.Tenants t     ON tl.TenantID = t.TenantID;
GO

-- -------------------------------------------------------
-- vw_TenantSummary
-- -------------------------------------------------------
CREATE OR ALTER VIEW dbo.vw_TenantSummary AS
SELECT
    t.TenantID,
    t.TenantRef,
    t.FirstName + ' ' + t.LastName          AS TenantName,
    t.Email,
    p.PropertyName,
    tl.LeaseStartDate,
    tl.LeaseEndDate,
    DATEDIFF(MONTH, tl.LeaseStartDate, ISNULL(tl.LeaseEndDate, GETDATE())) AS LeaseMonths,
    cr.CurrentRent,
    CASE WHEN tl.LeaseEndDate IS NULL THEN 'Active' ELSE 'Former' END       AS TenantStatus
FROM dbo.Tenants t
INNER JOIN dbo.TenantLeases tl ON t.TenantID = tl.TenantID
INNER JOIN dbo.Properties p ON tl.PropertyID = p.PropertyID
LEFT JOIN dbo.vw_CurrentRent cr ON tl.PropertyID = cr.PropertyID;
GO

PRINT 'Schema and views created.';
