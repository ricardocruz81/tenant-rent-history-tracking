-- ============================================================
-- 04_stored_procs.sql
-- Procedures for rent changes and void management
-- ============================================================

-- -------------------------------------------------------
-- usp_ApplyRentChange
-- Adds a new rent schedule row (never updates existing)
-- -------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.usp_ApplyRentChange
    @LeaseID        INT,
    @PropertyID     INT,
    @NewRentAmount  DECIMAL(10,2),
    @EffectiveDate  DATE,
    @ChangeReason   NVARCHAR(200)
AS
BEGIN
    SET NOCOUNT ON;

    -- Validate lease exists and is active
    IF NOT EXISTS (
        SELECT 1 FROM dbo.TenantLeases
        WHERE LeaseID = @LeaseID AND PropertyID = @PropertyID AND LeaseEndDate IS NULL
    )
    BEGIN
        RAISERROR('Lease not found or not active. Cannot apply rent change.', 16, 1);
        RETURN;
    END

    -- Validate effective date is not in the past beyond 30 days
    IF @EffectiveDate < DATEADD(DAY, -30, CAST(GETDATE() AS DATE))
    BEGIN
        RAISERROR('Effective date cannot be more than 30 days in the past.', 16, 1);
        RETURN;
    END

    -- Validate no future schedule already exists on this date
    IF EXISTS (
        SELECT 1 FROM dbo.RentSchedule
        WHERE LeaseID = @LeaseID AND EffectiveDate = @EffectiveDate
    )
    BEGIN
        RAISERROR('A rent schedule entry already exists for this effective date.', 16, 1);
        RETURN;
    END

    -- Insert new schedule row
    INSERT INTO dbo.RentSchedule (LeaseID, PropertyID, RentAmount, EffectiveDate, ChangeReason)
    VALUES (@LeaseID, @PropertyID, @NewRentAmount, @EffectiveDate, @ChangeReason);

    PRINT 'Rent change recorded. New rent: £' + CAST(@NewRentAmount AS NVARCHAR)
        + ' effective ' + CAST(@EffectiveDate AS NVARCHAR);
END;
GO

-- -------------------------------------------------------
-- usp_EndTenancy
-- Closes a lease and opens a void period
-- -------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.usp_EndTenancy
    @LeaseID        INT,
    @LeaseEndDate   DATE,
    @VoidReason     NVARCHAR(200) = 'Tenancy ended'
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRANSACTION;

    DECLARE @PropertyID INT;

    SELECT @PropertyID = PropertyID
    FROM dbo.TenantLeases
    WHERE LeaseID = @LeaseID AND LeaseEndDate IS NULL;

    IF @PropertyID IS NULL
    BEGIN
        ROLLBACK;
        RAISERROR('Active lease not found.', 16, 1);
        RETURN;
    END

    -- Close the lease
    UPDATE dbo.TenantLeases
    SET LeaseEndDate = @LeaseEndDate
    WHERE LeaseID = @LeaseID;

    -- Open void period
    INSERT INTO dbo.VoidPeriods (PropertyID, VoidStartDate, VoidReason)
    VALUES (@PropertyID, DATEADD(DAY, 1, @LeaseEndDate), @VoidReason);

    COMMIT;
    PRINT 'Tenancy ended and void period opened for PropertyID ' + CAST(@PropertyID AS NVARCHAR);
END;
GO

-- -------------------------------------------------------
-- usp_StartNewTenancy
-- Creates a lease and closes any open void period
-- -------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.usp_StartNewTenancy
    @TenantID       INT,
    @PropertyID     INT,
    @LeaseStartDate DATE,
    @InitialRent    DECIMAL(10,2),
    @LeaseType      NVARCHAR(50) = 'AST'
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRANSACTION;

    DECLARE @LeaseID INT;

    -- Create lease
    INSERT INTO dbo.TenantLeases (TenantID, PropertyID, LeaseStartDate, LeaseType)
    VALUES (@TenantID, @PropertyID, @LeaseStartDate, @LeaseType);

    SET @LeaseID = SCOPE_IDENTITY();

    -- Set initial rent
    INSERT INTO dbo.RentSchedule (LeaseID, PropertyID, RentAmount, EffectiveDate, ChangeReason)
    VALUES (@LeaseID, @PropertyID, @InitialRent, @LeaseStartDate, 'New tenancy');

    -- Close any open void period for this property
    UPDATE dbo.VoidPeriods
    SET VoidEndDate = DATEADD(DAY, -1, @LeaseStartDate)
    WHERE PropertyID = @PropertyID AND VoidEndDate IS NULL;

    COMMIT;
    PRINT 'New tenancy started. LeaseID: ' + CAST(@LeaseID AS NVARCHAR);
END;
GO

-- ============================================================
-- 05_queries.sql
-- Example reporting queries
-- ============================================================

-- Properties with no rent review in 2+ years
SELECT
    p.PropertyRef,
    p.PropertyName,
    p.Town,
    MAX(rs.EffectiveDate)   AS LastReviewDate,
    DATEDIFF(MONTH, MAX(rs.EffectiveDate), GETDATE()) AS MonthsSinceReview,
    MAX(rs.RentAmount)      AS CurrentRent
FROM dbo.Properties p
INNER JOIN dbo.TenantLeases tl ON p.PropertyID = tl.PropertyID AND tl.LeaseEndDate IS NULL
INNER JOIN dbo.RentSchedule rs ON tl.LeaseID = rs.LeaseID
GROUP BY p.PropertyRef, p.PropertyName, p.Town
HAVING MAX(rs.EffectiveDate) < DATEADD(YEAR, -2, GETDATE())
ORDER BY MonthsSinceReview DESC;
GO

-- Full rent change history with running total
SELECT
    p.PropertyName,
    t.FirstName + ' ' + t.LastName AS TenantName,
    rs.EffectiveDate,
    rs.RentAmount,
    rs.ChangeReason,
    SUM(rs.RentAmount) OVER (
        PARTITION BY rs.PropertyID ORDER BY rs.EffectiveDate
        ROWS UNBOUNDED PRECEDING
    ) AS CumulativeRent
FROM dbo.RentSchedule rs
INNER JOIN dbo.Properties p ON rs.PropertyID = p.PropertyID
INNER JOIN dbo.TenantLeases tl ON rs.LeaseID = tl.LeaseID
INNER JOIN dbo.Tenants t ON tl.TenantID = t.TenantID
ORDER BY p.PropertyName, rs.EffectiveDate;
GO

-- Income lost to voids by property
SELECT
    p.PropertyRef,
    p.PropertyName,
    COUNT(v.VoidID)                     AS VoidCount,
    SUM(DATEDIFF(DAY, v.VoidStartDate,
        ISNULL(v.VoidEndDate, GETDATE()))) AS TotalVoidDays,
    ROUND(SUM(
        DATEDIFF(DAY, v.VoidStartDate, ISNULL(v.VoidEndDate, GETDATE()))
        / 30.44
        * ISNULL(avg_r.AvgRent, 0)
    ), 2)                               AS TotalIncomeLost
FROM dbo.Properties p
INNER JOIN dbo.VoidPeriods v ON p.PropertyID = v.PropertyID
LEFT JOIN (
    SELECT PropertyID, AVG(RentAmount) AS AvgRent
    FROM dbo.RentSchedule GROUP BY PropertyID
) avg_r ON p.PropertyID = avg_r.PropertyID
GROUP BY p.PropertyRef, p.PropertyName
ORDER BY TotalIncomeLost DESC;
GO
