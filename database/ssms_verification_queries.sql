/* ============================================================================
   NeuralHire - SSMS Verification & Report Screenshot Queries
   PUSL2019 Information Management & Retrieval - Coursework (C1)
   ----------------------------------------------------------------------------
   Run setup_ai_freelance_db.sql first, then highlight & execute any block
   below in SSMS to inspect sample data, views, UDFs, triggers, and procedures.
   ============================================================================ */

USE AIFreelancePlatformDB;
GO

-- 1. Inspect core tables (10+ sample records each)
SELECT * FROM dbo.AICategory;
SELECT * FROM dbo.AISkill;
SELECT * FROM dbo.Freelancer;
SELECT * FROM dbo.Client;
SELECT * FROM dbo.AIService;
SELECT * FROM dbo.Project;
SELECT * FROM dbo.Proposal;
SELECT * FROM dbo.ProjectAssignment;
SELECT * FROM dbo.Payment;
SELECT * FROM dbo.Review;
SELECT * FROM dbo.Complaint;
GO

-- 2. Test User-Defined Functions (Scalar & Table-Valued)
SELECT Amount, dbo.fn_CalculatePlatformFee(Amount) AS CalculatedFee
FROM (VALUES (2500.00), (4999.99), (5000.00), (10200.00)) v(Amount);

SELECT FreelancerID, FirstName + N' ' + LastName AS Name,
       dbo.fn_GetFreelancerAvgRating(FreelancerID) AS AvgRating,
       dbo.fn_GetFreelancerSkillMatch(FreelancerID, 13) AS MatchPctForProject13
FROM dbo.Freelancer
ORDER BY MatchPctForProject13 DESC;

SELECT * FROM dbo.fn_GetProjectFinancials(2);
GO

-- 3. Query Views
SELECT * FROM dbo.vw_FreelancerProjectSummary ORDER BY GrossEarnings DESC;
SELECT * FROM dbo.vw_ClientProjectSummary     ORDER BY TotalSpent DESC;
SELECT * FROM dbo.vw_ProjectPaymentSummary    ORDER BY AssignmentID;
SELECT * FROM dbo.vw_AIServiceCatalog         ORDER BY BasePrice DESC;
SELECT * FROM dbo.vw_ProjectBoard             ORDER BY PostedAt DESC;
SELECT * FROM dbo.vw_MonthlyRevenue           ORDER BY PaymentYear, PaymentMonth;
GO

-- 4. Execute Stored Procedures
EXEC dbo.sp_FindFreelancersBySkills @SkillIDsCsv = N'2,3';
EXEC dbo.sp_GenerateProjectReport @ProjectStatus = N'Open';
EXEC dbo.sp_GenerateRevenueReport @StartDate = '2026-07-01', @EndDate = '2026-12-31';
EXEC dbo.sp_GeneratePlatformDashboardReport;
GO

-- 5. Inspect Trigger Audit Trail (populated automatically by trg_Project_StatusAudit)
SELECT h.HistoryID, h.ProjectID, p.Title, h.OldStatus, h.NewStatus, h.ChangedAt, h.ChangeNote
FROM dbo.ProjectStatusHistory h
JOIN dbo.Project p ON p.ProjectID = h.ProjectID
ORDER BY h.ProjectID, h.HistoryID;
GO
