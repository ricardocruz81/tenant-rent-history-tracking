-- ============================================================
-- 02_sample_data.sql
-- Tenant Rent History Tracking — demo data
-- ============================================================

INSERT INTO dbo.Properties VALUES (1,'PROP-001','Maple House','Terraced','12 Maple St','London','E1 6RF',3,'2018-01-01');
INSERT INTO dbo.Properties VALUES (2,'PROP-002','Oak Apartments','Flat','45 Oak Rd','Manchester','M1 2AB',1,'2019-03-01');
INSERT INTO dbo.Properties VALUES (3,'PROP-003','Cedar Court','Flat','100 Cedar Ave','Leeds','LS1 1EF',2,'2020-01-01');
INSERT INTO dbo.Properties VALUES (4,'PROP-004','Elm Rise','Semi-Detached','33 Elm Dr','Bristol','BS1 5GH',3,'2016-09-01');
INSERT INTO dbo.Properties VALUES (5,'PROP-005','Birch Cottage','Detached','7 Birch Ln','Birmingham','B2 4CD',4,'2017-06-01');

INSERT INTO dbo.Tenants VALUES (1,'TEN-001','James','Thompson','james.t@email.com','07700900001','2021-01-01');
INSERT INTO dbo.Tenants VALUES (2,'TEN-002','Sarah','Patel','sarah.p@email.com','07700900002','2021-01-01');
INSERT INTO dbo.Tenants VALUES (3,'TEN-003','Michael','Roberts','m.roberts@email.com','07700900003','2021-01-01');
INSERT INTO dbo.Tenants VALUES (4,'TEN-004','Emma','Williams','e.williams@email.com','07700900004','2021-01-01');
INSERT INTO dbo.Tenants VALUES (5,'TEN-005','David','Khan','d.khan@email.com','07700900005','2023-01-01');
INSERT INTO dbo.Tenants VALUES (6,'TEN-006','Lucy','Green','l.green@email.com','07700900006','2020-01-01');

-- Leases (including former tenant on Property 1)
INSERT INTO dbo.TenantLeases VALUES (6,1,'2020-01-01','2022-12-31','AST','2020-01-01');  -- Former
INSERT INTO dbo.TenantLeases VALUES (1,1,'2023-01-01',NULL,'AST','2023-01-01');           -- Current
INSERT INTO dbo.TenantLeases VALUES (2,2,'2021-03-01',NULL,'AST','2021-03-01');
INSERT INTO dbo.TenantLeases VALUES (3,3,'2021-06-01',NULL,'AST','2021-06-01');
INSERT INTO dbo.TenantLeases VALUES (4,4,'2020-09-01',NULL,'Periodic','2020-09-01');

-- Void on Property 5 (no current tenant)
INSERT INTO dbo.VoidPeriods (PropertyID,VoidStartDate,VoidEndDate,VoidReason)
VALUES (5,'2024-01-01',NULL,'Tenant departed, refurbishment in progress');
INSERT INTO dbo.VoidPeriods (PropertyID,VoidStartDate,VoidEndDate,VoidReason)
VALUES (1,'2022-06-01','2022-12-31','Gap between tenancies');

-- Rent schedule (effective date pattern — each row is a change point)
-- Property 1, Lease 2 (Tenant James Thompson)
INSERT INTO dbo.RentSchedule (LeaseID,PropertyID,RentAmount,EffectiveDate,ChangeReason) VALUES (2,1,1200.00,'2023-01-01','New tenancy');
INSERT INTO dbo.RentSchedule (LeaseID,PropertyID,RentAmount,EffectiveDate,ChangeReason) VALUES (2,1,1250.00,'2024-01-01','Annual review');
INSERT INTO dbo.RentSchedule (LeaseID,PropertyID,RentAmount,EffectiveDate,ChangeReason) VALUES (2,1,1300.00,'2025-01-01','Annual review');

-- Property 2 (Sarah Patel)
INSERT INTO dbo.RentSchedule (LeaseID,PropertyID,RentAmount,EffectiveDate,ChangeReason) VALUES (3,2,850.00,'2021-03-01','New tenancy');
INSERT INTO dbo.RentSchedule (LeaseID,PropertyID,RentAmount,EffectiveDate,ChangeReason) VALUES (3,2,875.00,'2022-03-01','Annual review');
INSERT INTO dbo.RentSchedule (LeaseID,PropertyID,RentAmount,EffectiveDate,ChangeReason) VALUES (3,2,900.00,'2023-03-01','Annual review');
INSERT INTO dbo.RentSchedule (LeaseID,PropertyID,RentAmount,EffectiveDate,ChangeReason) VALUES (3,2,950.00,'2024-03-01','Annual review');

-- Property 3 (Michael Roberts)
INSERT INTO dbo.RentSchedule (LeaseID,PropertyID,RentAmount,EffectiveDate,ChangeReason) VALUES (4,3,1100.00,'2021-06-01','New tenancy');
INSERT INTO dbo.RentSchedule (LeaseID,PropertyID,RentAmount,EffectiveDate,ChangeReason) VALUES (4,3,1150.00,'2022-06-01','Annual review');
INSERT INTO dbo.RentSchedule (LeaseID,PropertyID,RentAmount,EffectiveDate,ChangeReason) VALUES (4,3,1200.00,'2023-06-01','Annual review');

-- One-off adjustments
INSERT INTO dbo.RentAdjustments (LeaseID,PropertyID,AdjustmentDate,AdjustmentType,Amount,Description)
VALUES (3,2,'2022-08-01','Credit',-50.00,'Boiler repair inconvenience credit');
INSERT INTO dbo.RentAdjustments (LeaseID,PropertyID,AdjustmentDate,AdjustmentType,Amount,Description)
VALUES (4,3,'2023-01-15','Arrears',100.00,'January partial payment shortfall');

PRINT 'Sample data inserted.';
