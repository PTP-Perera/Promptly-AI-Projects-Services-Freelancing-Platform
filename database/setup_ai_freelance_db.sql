/* ============================================================================
   NeuralHire - AI Projects and Services Freelancing Platform
   PUSL2019 Information Management & Retrieval - Coursework (C1)
   ----------------------------------------------------------------------------
   Target  : Microsoft SQL Server 2017+ (tested on SQL Server 2025 Express)
   Usage   : Open this file in SQL Server Management Studio (SSMS) and press
             F5 (Execute). The script is fully re-runnable: it drops and
             recreates the AIFreelancePlatformDB database every time.

   Contents
     SECTION 0  - Database creation
     SECTION 1  - Tables (DDL) with PK / FK / NOT NULL / UNIQUE / CHECK / DEFAULT
     SECTION 2  - Indexes (performance for FK joins and frequent filters)
     SECTION 3  - User-Defined Functions (6)
     SECTION 4  - Triggers (5)
     SECTION 5  - Views (6)
     SECTION 6  - Stored Procedures (16)
     SECTION 7  - Sample data (DML) - 10+ meaningful rows per core table
     SECTION 8  - Quick verification summary

   Demo login password for EVERY seeded account:  Password@123
   ============================================================================ */

SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ============================================================================
   SECTION 0 - DATABASE CREATION
   ============================================================================ */
USE master;
GO

IF DB_ID(N'AIFreelancePlatformDB') IS NOT NULL
BEGIN
    -- Kick out open connections (e.g. the running web app) so the drop succeeds.
    ALTER DATABASE AIFreelancePlatformDB SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE AIFreelancePlatformDB;
END
GO

CREATE DATABASE AIFreelancePlatformDB;
GO

USE AIFreelancePlatformDB;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* ============================================================================
   SECTION 1 - TABLES
   Design notes (3NF):
   * PlatformUser holds only authentication / account data shared by all roles.
     Role-specific attributes live in Freelancer, Client and Staff (1:1 with
     PlatformUser) so there are no NULL-heavy "wide" rows and no transitive
     dependencies.
   * Many-to-many relationships are resolved with junction tables
     (FreelancerSkill, ProjectSkill).
   * ProjectAssignment references the accepted Proposal only; the project and
     freelancer are derived through the proposal, which avoids storing the same
     fact twice (no update anomalies).
   * ProjectAssignment.AmountPaid / PaymentStatus are CONTROLLED derived values
     maintained exclusively by trigger trg_Payment_SyncAssignmentBalance so the
     outstanding balance can be read cheaply (documented denormalisation).
   ============================================================================ */

-- ---------------------------------------------------------------------------
-- 1.1 PlatformUser : one row per login account (all four user types)
-- ---------------------------------------------------------------------------
CREATE TABLE dbo.PlatformUser
(
    UserID          INT IDENTITY(1,1)  NOT NULL,
    Email           NVARCHAR(150)      NOT NULL,
    PasswordHash    VARBINARY(32)      NOT NULL,           -- SHA2_256(salt + password)
    PasswordSalt    NVARCHAR(36)       NOT NULL CONSTRAINT DF_PlatformUser_Salt DEFAULT (CONVERT(NVARCHAR(36), NEWID())),
    UserRole        NVARCHAR(20)       NOT NULL,
    AccountStatus   NVARCHAR(20)       NOT NULL CONSTRAINT DF_PlatformUser_Status DEFAULT (N'Active'),
    PhoneNumber     NVARCHAR(20)       NULL,
    CreatedAt       DATETIME2(0)       NOT NULL CONSTRAINT DF_PlatformUser_CreatedAt DEFAULT (SYSDATETIME()),
    LastLoginAt     DATETIME2(0)       NULL,
    CONSTRAINT PK_PlatformUser PRIMARY KEY (UserID),
    CONSTRAINT UQ_PlatformUser_Email UNIQUE (Email),
    CONSTRAINT CK_PlatformUser_Email CHECK (Email LIKE N'%_@_%._%'),
    CONSTRAINT CK_PlatformUser_Role CHECK (UserRole IN (N'Freelancer', N'Client', N'Admin', N'Manager')),
    CONSTRAINT CK_PlatformUser_Status CHECK (AccountStatus IN (N'Active', N'Suspended', N'Deactivated'))
);
GO

-- ---------------------------------------------------------------------------
-- 1.2 Freelancer : profile of an AI professional (1:1 with PlatformUser)
-- ---------------------------------------------------------------------------
CREATE TABLE dbo.Freelancer
(
    FreelancerID        INT IDENTITY(1,1) NOT NULL,
    UserID              INT               NOT NULL,
    FirstName           NVARCHAR(50)      NOT NULL,
    LastName            NVARCHAR(50)      NOT NULL,
    ProfessionalTitle   NVARCHAR(120)     NOT NULL,
    Bio                 NVARCHAR(1000)    NULL,
    HourlyRate          DECIMAL(10,2)     NOT NULL,
    ExperienceYears     TINYINT           NOT NULL CONSTRAINT DF_Freelancer_Exp DEFAULT (0),
    Country             NVARCHAR(60)      NOT NULL,
    AvailabilityStatus  NVARCHAR(20)      NOT NULL CONSTRAINT DF_Freelancer_Avail DEFAULT (N'Available'),
    PortfolioURL        NVARCHAR(255)     NULL,
    AvatarURL           NVARCHAR(500)     NULL,
    IsVerified          BIT               NOT NULL CONSTRAINT DF_Freelancer_Verified DEFAULT (0),
    CONSTRAINT PK_Freelancer PRIMARY KEY (FreelancerID),
    CONSTRAINT UQ_Freelancer_User UNIQUE (UserID),
    CONSTRAINT FK_Freelancer_User FOREIGN KEY (UserID) REFERENCES dbo.PlatformUser(UserID) ON DELETE CASCADE,
    CONSTRAINT CK_Freelancer_Rate CHECK (HourlyRate > 0 AND HourlyRate <= 1000),
    CONSTRAINT CK_Freelancer_Exp CHECK (ExperienceYears <= 50),
    CONSTRAINT CK_Freelancer_Avail CHECK (AvailabilityStatus IN (N'Available', N'Busy', N'Unavailable'))
);
GO

-- ---------------------------------------------------------------------------
-- 1.3 Client : individual or organisation that posts AI projects
-- ---------------------------------------------------------------------------
CREATE TABLE dbo.Client
(
    ClientID        INT IDENTITY(1,1) NOT NULL,
    UserID          INT               NOT NULL,
    ClientType      NVARCHAR(20)      NOT NULL,
    DisplayName     NVARCHAR(120)     NOT NULL,     -- organisation name or person's name
    ContactPerson   NVARCHAR(100)     NOT NULL,
    Industry        NVARCHAR(60)      NOT NULL,
    Country         NVARCHAR(60)      NOT NULL,
    CompanySize     NVARCHAR(20)      NULL,
    Website         NVARCHAR(255)     NULL,
    AvatarURL       NVARCHAR(500)     NULL,
    Description     NVARCHAR(1000)    NULL,
    CONSTRAINT PK_Client PRIMARY KEY (ClientID),
    CONSTRAINT UQ_Client_User UNIQUE (UserID),
    CONSTRAINT FK_Client_User FOREIGN KEY (UserID) REFERENCES dbo.PlatformUser(UserID) ON DELETE CASCADE,
    CONSTRAINT CK_Client_Type CHECK (ClientType IN (N'Individual', N'Organization')),
    CONSTRAINT CK_Client_Size CHECK (CompanySize IS NULL OR CompanySize IN (N'1', N'2-10', N'11-50', N'51-200', N'201-1000', N'1000+'))
);
GO

-- ---------------------------------------------------------------------------
-- 1.4 Staff : administrative staff and managers / decision makers
-- ---------------------------------------------------------------------------
CREATE TABLE dbo.Staff
(
    StaffID     INT IDENTITY(1,1) NOT NULL,
    UserID      INT               NOT NULL,
    FullName    NVARCHAR(100)     NOT NULL,
    JobTitle    NVARCHAR(100)     NOT NULL,
    Department  NVARCHAR(60)      NOT NULL,
    HireDate    DATE              NOT NULL CONSTRAINT DF_Staff_HireDate DEFAULT (CAST(SYSDATETIME() AS DATE)),
    CONSTRAINT PK_Staff PRIMARY KEY (StaffID),
    CONSTRAINT UQ_Staff_User UNIQUE (UserID),
    CONSTRAINT FK_Staff_User FOREIGN KEY (UserID) REFERENCES dbo.PlatformUser(UserID) ON DELETE CASCADE
);
GO

-- ---------------------------------------------------------------------------
-- 1.5 AICategory : AI domain / service category (ML, NLP, CV, GenAI ...)
-- ---------------------------------------------------------------------------
CREATE TABLE dbo.AICategory
(
    CategoryID      INT IDENTITY(1,1) NOT NULL,
    CategoryName    NVARCHAR(80)      NOT NULL,
    Description     NVARCHAR(400)     NULL,
    IconKey         NVARCHAR(30)      NOT NULL CONSTRAINT DF_AICategory_Icon DEFAULT (N'spark'),
    IsActive        BIT               NOT NULL CONSTRAINT DF_AICategory_Active DEFAULT (1),
    CONSTRAINT PK_AICategory PRIMARY KEY (CategoryID),
    CONSTRAINT UQ_AICategory_Name UNIQUE (CategoryName)
);
GO

-- ---------------------------------------------------------------------------
-- 1.6 AISkill : individual AI skill, grouped under a category
-- ---------------------------------------------------------------------------
CREATE TABLE dbo.AISkill
(
    SkillID     INT IDENTITY(1,1) NOT NULL,
    SkillName   NVARCHAR(80)      NOT NULL,
    CategoryID  INT               NOT NULL,
    Description NVARCHAR(300)     NULL,
    IsActive    BIT               NOT NULL CONSTRAINT DF_AISkill_Active DEFAULT (1),
    CONSTRAINT PK_AISkill PRIMARY KEY (SkillID),
    CONSTRAINT UQ_AISkill_Name UNIQUE (SkillName),
    CONSTRAINT FK_AISkill_Category FOREIGN KEY (CategoryID) REFERENCES dbo.AICategory(CategoryID)
);
GO

-- ---------------------------------------------------------------------------
-- 1.7 FreelancerSkill : M:N between Freelancer and AISkill
-- ---------------------------------------------------------------------------
CREATE TABLE dbo.FreelancerSkill
(
    FreelancerID        INT           NOT NULL,
    SkillID             INT           NOT NULL,
    ProficiencyLevel    NVARCHAR(20)  NOT NULL CONSTRAINT DF_FreelancerSkill_Level DEFAULT (N'Intermediate'),
    YearsOfExperience   DECIMAL(4,1)  NOT NULL CONSTRAINT DF_FreelancerSkill_Years DEFAULT (0),
    CONSTRAINT PK_FreelancerSkill PRIMARY KEY (FreelancerID, SkillID),
    CONSTRAINT FK_FreelancerSkill_Freelancer FOREIGN KEY (FreelancerID) REFERENCES dbo.Freelancer(FreelancerID) ON DELETE CASCADE,
    CONSTRAINT FK_FreelancerSkill_Skill FOREIGN KEY (SkillID) REFERENCES dbo.AISkill(SkillID),
    CONSTRAINT CK_FreelancerSkill_Level CHECK (ProficiencyLevel IN (N'Beginner', N'Intermediate', N'Advanced', N'Expert')),
    CONSTRAINT CK_FreelancerSkill_Years CHECK (YearsOfExperience >= 0 AND YearsOfExperience <= 50)
);
GO

-- ---------------------------------------------------------------------------
-- 1.8 AIService : productised services offered by freelancers (1:N)
-- ---------------------------------------------------------------------------
CREATE TABLE dbo.AIService
(
    ServiceID       INT IDENTITY(1,1) NOT NULL,
    FreelancerID    INT               NOT NULL,
    CategoryID      INT               NOT NULL,
    ServiceTitle    NVARCHAR(150)     NOT NULL,
    Description     NVARCHAR(1000)    NOT NULL,
    PricingModel    NVARCHAR(10)      NOT NULL CONSTRAINT DF_AIService_Pricing DEFAULT (N'Fixed'),
    BasePrice       DECIMAL(10,2)     NOT NULL,
    DeliveryDays    SMALLINT          NOT NULL,
    IsActive        BIT               NOT NULL CONSTRAINT DF_AIService_Active DEFAULT (1),
    CreatedAt       DATETIME2(0)      NOT NULL CONSTRAINT DF_AIService_CreatedAt DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_AIService PRIMARY KEY (ServiceID),
    CONSTRAINT FK_AIService_Freelancer FOREIGN KEY (FreelancerID) REFERENCES dbo.Freelancer(FreelancerID) ON DELETE CASCADE,
    CONSTRAINT FK_AIService_Category FOREIGN KEY (CategoryID) REFERENCES dbo.AICategory(CategoryID),
    CONSTRAINT UQ_AIService_FreelancerTitle UNIQUE (FreelancerID, ServiceTitle),
    CONSTRAINT CK_AIService_Pricing CHECK (PricingModel IN (N'Fixed', N'Hourly')),
    CONSTRAINT CK_AIService_Price CHECK (BasePrice > 0),
    CONSTRAINT CK_AIService_Delivery CHECK (DeliveryDays BETWEEN 1 AND 365)
);
GO

-- ---------------------------------------------------------------------------
-- 1.9 Project : AI project posted by a client (1:N Client -> Project)
-- ---------------------------------------------------------------------------
CREATE TABLE dbo.Project
(
    ProjectID       INT IDENTITY(1,1) NOT NULL,
    ClientID        INT               NOT NULL,
    CategoryID      INT               NOT NULL,
    Title           NVARCHAR(150)     NOT NULL,
    Description     NVARCHAR(2000)    NOT NULL,
    BudgetType      NVARCHAR(10)      NOT NULL CONSTRAINT DF_Project_BudgetType DEFAULT (N'Fixed'),
    BudgetMin       DECIMAL(12,2)     NOT NULL,
    BudgetMax       DECIMAL(12,2)     NOT NULL,
    ExperienceLevel NVARCHAR(20)      NOT NULL CONSTRAINT DF_Project_Exp DEFAULT (N'Intermediate'),
    Deadline        DATE              NULL,
    ProjectStatus   NVARCHAR(20)      NOT NULL CONSTRAINT DF_Project_Status DEFAULT (N'Open'),
    PostedAt        DATETIME2(0)      NOT NULL CONSTRAINT DF_Project_PostedAt DEFAULT (SYSDATETIME()),
    CompletedAt     DATETIME2(0)      NULL,
    CONSTRAINT PK_Project PRIMARY KEY (ProjectID),
    CONSTRAINT FK_Project_Client FOREIGN KEY (ClientID) REFERENCES dbo.Client(ClientID),
    CONSTRAINT FK_Project_Category FOREIGN KEY (CategoryID) REFERENCES dbo.AICategory(CategoryID),
    CONSTRAINT CK_Project_BudgetType CHECK (BudgetType IN (N'Fixed', N'Hourly')),
    CONSTRAINT CK_Project_BudgetMin CHECK (BudgetMin > 0),
    CONSTRAINT CK_Project_BudgetRange CHECK (BudgetMax >= BudgetMin),
    CONSTRAINT CK_Project_Exp CHECK (ExperienceLevel IN (N'Entry', N'Intermediate', N'Expert')),
    CONSTRAINT CK_Project_Status CHECK (ProjectStatus IN (N'Open', N'In Progress', N'Completed', N'Cancelled', N'On Hold')),
    CONSTRAINT CK_Project_Deadline CHECK (Deadline IS NULL OR Deadline >= CAST(PostedAt AS DATE))
);
GO

-- ---------------------------------------------------------------------------
-- 1.10 ProjectRequirement : structured requirements of a project (1:N)
-- ---------------------------------------------------------------------------
CREATE TABLE dbo.ProjectRequirement
(
    RequirementID   INT IDENTITY(1,1) NOT NULL,
    ProjectID       INT               NOT NULL,
    RequirementType NVARCHAR(20)      NOT NULL,
    Description     NVARCHAR(500)     NOT NULL,
    Priority        NVARCHAR(10)      NOT NULL CONSTRAINT DF_ProjectRequirement_Priority DEFAULT (N'Medium'),
    IsMandatory     BIT               NOT NULL CONSTRAINT DF_ProjectRequirement_Mandatory DEFAULT (1),
    CONSTRAINT PK_ProjectRequirement PRIMARY KEY (RequirementID),
    CONSTRAINT FK_ProjectRequirement_Project FOREIGN KEY (ProjectID) REFERENCES dbo.Project(ProjectID) ON DELETE CASCADE,
    CONSTRAINT CK_ProjectRequirement_Type CHECK (RequirementType IN (N'Functional', N'Technical', N'Data', N'Deliverable', N'Compliance')),
    CONSTRAINT CK_ProjectRequirement_Priority CHECK (Priority IN (N'Low', N'Medium', N'High', N'Critical'))
);
GO

-- ---------------------------------------------------------------------------
-- 1.11 ProjectSkill : M:N between Project and AISkill (required skills)
-- ---------------------------------------------------------------------------
CREATE TABLE dbo.ProjectSkill
(
    ProjectID       INT          NOT NULL,
    SkillID         INT          NOT NULL,
    ImportanceLevel NVARCHAR(10) NOT NULL CONSTRAINT DF_ProjectSkill_Importance DEFAULT (N'Required'),
    CONSTRAINT PK_ProjectSkill PRIMARY KEY (ProjectID, SkillID),
    CONSTRAINT FK_ProjectSkill_Project FOREIGN KEY (ProjectID) REFERENCES dbo.Project(ProjectID) ON DELETE CASCADE,
    CONSTRAINT FK_ProjectSkill_Skill FOREIGN KEY (SkillID) REFERENCES dbo.AISkill(SkillID),
    CONSTRAINT CK_ProjectSkill_Importance CHECK (ImportanceLevel IN (N'Required', N'Preferred'))
);
GO

-- ---------------------------------------------------------------------------
-- 1.12 Proposal : bid submitted by a freelancer for a project
-- ---------------------------------------------------------------------------
CREATE TABLE dbo.Proposal
(
    ProposalID      INT IDENTITY(1,1) NOT NULL,
    ProjectID       INT               NOT NULL,
    FreelancerID    INT               NOT NULL,
    CoverLetter     NVARCHAR(2000)    NOT NULL,
    BidAmount       DECIMAL(12,2)     NOT NULL,
    EstimatedDays   SMALLINT          NOT NULL,
    ProposalStatus  NVARCHAR(20)      NOT NULL CONSTRAINT DF_Proposal_Status DEFAULT (N'Pending'),
    SubmittedAt     DATETIME2(0)      NOT NULL CONSTRAINT DF_Proposal_SubmittedAt DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_Proposal PRIMARY KEY (ProposalID),
    CONSTRAINT FK_Proposal_Project FOREIGN KEY (ProjectID) REFERENCES dbo.Project(ProjectID),
    CONSTRAINT FK_Proposal_Freelancer FOREIGN KEY (FreelancerID) REFERENCES dbo.Freelancer(FreelancerID),
    CONSTRAINT UQ_Proposal_ProjectFreelancer UNIQUE (ProjectID, FreelancerID),  -- one bid per freelancer per project
    CONSTRAINT CK_Proposal_Bid CHECK (BidAmount > 0),
    CONSTRAINT CK_Proposal_Days CHECK (EstimatedDays BETWEEN 1 AND 730),
    CONSTRAINT CK_Proposal_Status CHECK (ProposalStatus IN (N'Pending', N'Shortlisted', N'Accepted', N'Rejected', N'Withdrawn'))
);
GO

-- ---------------------------------------------------------------------------
-- 1.13 ProjectAssignment : freelancer selected for a project (via proposal)
-- ---------------------------------------------------------------------------
CREATE TABLE dbo.ProjectAssignment
(
    AssignmentID        INT IDENTITY(1,1) NOT NULL,
    ProposalID          INT               NOT NULL,
    AgreedAmount        DECIMAL(12,2)     NOT NULL,
    StartDate           DATE              NOT NULL CONSTRAINT DF_Assignment_Start DEFAULT (CAST(SYSDATETIME() AS DATE)),
    DueDate             DATE              NULL,
    CompletedDate       DATE              NULL,
    AssignmentStatus    NVARCHAR(20)      NOT NULL CONSTRAINT DF_Assignment_Status DEFAULT (N'Active'),
    ProgressPercent     TINYINT           NOT NULL CONSTRAINT DF_Assignment_Progress DEFAULT (0),
    AmountPaid          DECIMAL(12,2)     NOT NULL CONSTRAINT DF_Assignment_Paid DEFAULT (0),      -- maintained by trigger
    PaymentStatus       NVARCHAR(20)      NOT NULL CONSTRAINT DF_Assignment_PayStatus DEFAULT (N'Unpaid'), -- maintained by trigger
    OutstandingAmount   AS (AgreedAmount - AmountPaid) PERSISTED,
    CONSTRAINT PK_ProjectAssignment PRIMARY KEY (AssignmentID),
    CONSTRAINT UQ_ProjectAssignment_Proposal UNIQUE (ProposalID),
    CONSTRAINT FK_ProjectAssignment_Proposal FOREIGN KEY (ProposalID) REFERENCES dbo.Proposal(ProposalID),
    CONSTRAINT CK_Assignment_Amount CHECK (AgreedAmount > 0),
    CONSTRAINT CK_Assignment_Status CHECK (AssignmentStatus IN (N'Active', N'Completed', N'Terminated')),
    CONSTRAINT CK_Assignment_Progress CHECK (ProgressPercent BETWEEN 0 AND 100),
    CONSTRAINT CK_Assignment_Paid CHECK (AmountPaid >= 0 AND AmountPaid <= AgreedAmount),
    CONSTRAINT CK_Assignment_PayStatus CHECK (PaymentStatus IN (N'Unpaid', N'Partially Paid', N'Fully Paid')),
    CONSTRAINT CK_Assignment_Dates CHECK (DueDate IS NULL OR DueDate >= StartDate),
    CONSTRAINT CK_Assignment_Completed CHECK (CompletedDate IS NULL OR CompletedDate >= StartDate)
);
GO

-- ---------------------------------------------------------------------------
-- 1.14 Payment : money paid by the client against an assignment (1:N)
-- ---------------------------------------------------------------------------
CREATE TABLE dbo.Payment
(
    PaymentID       INT IDENTITY(1,1) NOT NULL,
    AssignmentID    INT               NOT NULL,
    Amount          DECIMAL(12,2)     NOT NULL,
    PlatformFee     DECIMAL(12,2)     NULL,   -- snapshot of the fee at payment time (set by trigger via UDF)
    FreelancerPayout AS (Amount - ISNULL(PlatformFee, 0)),
    PaymentMethod   NVARCHAR(20)      NOT NULL,
    TransactionRef  NVARCHAR(50)      NOT NULL,
    PaymentStatus   NVARCHAR(20)      NOT NULL CONSTRAINT DF_Payment_Status DEFAULT (N'Completed'),
    PaymentDate     DATETIME2(0)      NOT NULL CONSTRAINT DF_Payment_Date DEFAULT (SYSDATETIME()),
    Notes           NVARCHAR(255)     NULL,
    CONSTRAINT PK_Payment PRIMARY KEY (PaymentID),
    CONSTRAINT FK_Payment_Assignment FOREIGN KEY (AssignmentID) REFERENCES dbo.ProjectAssignment(AssignmentID),
    CONSTRAINT UQ_Payment_TransactionRef UNIQUE (TransactionRef),
    CONSTRAINT CK_Payment_Amount CHECK (Amount > 0),
    CONSTRAINT CK_Payment_Fee CHECK (PlatformFee IS NULL OR (PlatformFee >= 0 AND PlatformFee <= Amount)),
    CONSTRAINT CK_Payment_Method CHECK (PaymentMethod IN (N'Credit Card', N'Bank Transfer', N'PayPal', N'Stripe', N'Crypto')),
    CONSTRAINT CK_Payment_Status CHECK (PaymentStatus IN (N'Pending', N'Completed', N'Failed', N'Refunded'))
);
GO

-- ---------------------------------------------------------------------------
-- 1.15 Review : rating left by client (about freelancer) or freelancer
--               (about client) after an assignment. Reviewer/reviewee are
--               derived from the assignment -> no redundant columns.
-- ---------------------------------------------------------------------------
CREATE TABLE dbo.Review
(
    ReviewID        INT IDENTITY(1,1) NOT NULL,
    AssignmentID    INT               NOT NULL,
    ReviewerRole    NVARCHAR(20)      NOT NULL,
    Rating          TINYINT           NOT NULL,
    Comment         NVARCHAR(1000)    NULL,
    ReviewDate      DATETIME2(0)      NOT NULL CONSTRAINT DF_Review_Date DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_Review PRIMARY KEY (ReviewID),
    CONSTRAINT FK_Review_Assignment FOREIGN KEY (AssignmentID) REFERENCES dbo.ProjectAssignment(AssignmentID),
    CONSTRAINT UQ_Review_AssignmentRole UNIQUE (AssignmentID, ReviewerRole),   -- each side reviews once
    CONSTRAINT CK_Review_Role CHECK (ReviewerRole IN (N'Client', N'Freelancer')),
    CONSTRAINT CK_Review_Rating CHECK (Rating BETWEEN 1 AND 5)
);
GO

-- ---------------------------------------------------------------------------
-- 1.16 Complaint : disputes / complaints handled by administrative staff
-- ---------------------------------------------------------------------------
CREATE TABLE dbo.Complaint
(
    ComplaintID     INT IDENTITY(1,1) NOT NULL,
    RaisedByUserID  INT               NOT NULL,
    AgainstUserID   INT               NULL,
    ProjectID       INT               NULL,
    Category        NVARCHAR(20)      NOT NULL,
    Subject         NVARCHAR(150)     NOT NULL,
    Description     NVARCHAR(2000)    NOT NULL,
    Priority        NVARCHAR(10)      NOT NULL CONSTRAINT DF_Complaint_Priority DEFAULT (N'Medium'),
    ComplaintStatus NVARCHAR(20)      NOT NULL CONSTRAINT DF_Complaint_Status DEFAULT (N'Open'),
    AssignedStaffID INT               NULL,
    Resolution      NVARCHAR(1000)    NULL,
    CreatedAt       DATETIME2(0)      NOT NULL CONSTRAINT DF_Complaint_CreatedAt DEFAULT (SYSDATETIME()),
    ResolvedAt      DATETIME2(0)      NULL,
    CONSTRAINT PK_Complaint PRIMARY KEY (ComplaintID),
    CONSTRAINT FK_Complaint_RaisedBy FOREIGN KEY (RaisedByUserID) REFERENCES dbo.PlatformUser(UserID),
    CONSTRAINT FK_Complaint_Against FOREIGN KEY (AgainstUserID) REFERENCES dbo.PlatformUser(UserID),
    CONSTRAINT FK_Complaint_Project FOREIGN KEY (ProjectID) REFERENCES dbo.Project(ProjectID),
    CONSTRAINT FK_Complaint_Staff FOREIGN KEY (AssignedStaffID) REFERENCES dbo.Staff(StaffID),
    CONSTRAINT CK_Complaint_Category CHECK (Category IN (N'Payment', N'Quality', N'Communication', N'Deadline', N'Fraud', N'Other')),
    CONSTRAINT CK_Complaint_Priority CHECK (Priority IN (N'Low', N'Medium', N'High', N'Critical')),
    CONSTRAINT CK_Complaint_Status CHECK (ComplaintStatus IN (N'Open', N'Under Review', N'Resolved', N'Dismissed')),
    CONSTRAINT CK_Complaint_NotSelf CHECK (AgainstUserID IS NULL OR AgainstUserID <> RaisedByUserID),
    CONSTRAINT CK_Complaint_Resolved CHECK (ResolvedAt IS NULL OR ResolvedAt >= CreatedAt)
);
GO

-- ---------------------------------------------------------------------------
-- 1.17 PlatformSetting : key/value platform information (fee rates etc.)
-- ---------------------------------------------------------------------------
CREATE TABLE dbo.PlatformSetting
(
    SettingKey          NVARCHAR(50)  NOT NULL,
    SettingValue        NVARCHAR(200) NOT NULL,
    Description         NVARCHAR(300) NULL,
    UpdatedAt           DATETIME2(0)  NOT NULL CONSTRAINT DF_PlatformSetting_Updated DEFAULT (SYSDATETIME()),
    UpdatedByStaffID    INT           NULL,
    CONSTRAINT PK_PlatformSetting PRIMARY KEY (SettingKey),
    CONSTRAINT FK_PlatformSetting_Staff FOREIGN KEY (UpdatedByStaffID) REFERENCES dbo.Staff(StaffID)
);
GO

-- ---------------------------------------------------------------------------
-- 1.18 ProjectStatusHistory : audit trail written by trigger (project tracking)
-- ---------------------------------------------------------------------------
CREATE TABLE dbo.ProjectStatusHistory
(
    HistoryID   INT IDENTITY(1,1) NOT NULL,
    ProjectID   INT               NOT NULL,
    OldStatus   NVARCHAR(20)      NULL,
    NewStatus   NVARCHAR(20)      NOT NULL,
    ChangedAt   DATETIME2(0)      NOT NULL CONSTRAINT DF_History_ChangedAt DEFAULT (SYSDATETIME()),
    ChangeNote  NVARCHAR(255)     NULL,
    CONSTRAINT PK_ProjectStatusHistory PRIMARY KEY (HistoryID),
    CONSTRAINT FK_History_Project FOREIGN KEY (ProjectID) REFERENCES dbo.Project(ProjectID) ON DELETE CASCADE
);
GO

/* ============================================================================
   SECTION 2 - INDEXES (non-clustered indexes on FK / filter columns)
   ============================================================================ */
CREATE INDEX IX_AISkill_Category          ON dbo.AISkill(CategoryID);
CREATE INDEX IX_FreelancerSkill_Skill     ON dbo.FreelancerSkill(SkillID) INCLUDE (ProficiencyLevel);
CREATE INDEX IX_AIService_Freelancer      ON dbo.AIService(FreelancerID);
CREATE INDEX IX_AIService_Category        ON dbo.AIService(CategoryID) WHERE IsActive = 1;
CREATE INDEX IX_Project_Client            ON dbo.Project(ClientID);
CREATE INDEX IX_Project_Category_Status   ON dbo.Project(CategoryID, ProjectStatus);
CREATE INDEX IX_ProjectSkill_Skill        ON dbo.ProjectSkill(SkillID);
CREATE INDEX IX_Proposal_Freelancer       ON dbo.Proposal(FreelancerID) INCLUDE (ProposalStatus);
CREATE INDEX IX_Payment_Assignment        ON dbo.Payment(AssignmentID) INCLUDE (Amount, PaymentStatus);
CREATE INDEX IX_Payment_Date              ON dbo.Payment(PaymentDate) INCLUDE (Amount, PlatformFee, PaymentStatus);
CREATE INDEX IX_Complaint_Status          ON dbo.Complaint(ComplaintStatus, Priority);
CREATE INDEX IX_History_Project           ON dbo.ProjectStatusHistory(ProjectID, ChangedAt);
GO

/* ============================================================================
   SECTION 3 - USER-DEFINED FUNCTIONS
   ============================================================================ */

-- ---------------------------------------------------------------------------
-- UDF 1: fn_HashPassword (scalar)
-- Produces a salted SHA2_256 hash so plain-text passwords are never stored.
-- ---------------------------------------------------------------------------
CREATE OR ALTER FUNCTION dbo.fn_HashPassword
(
    @Password NVARCHAR(128),
    @Salt     NVARCHAR(36)
)
RETURNS VARBINARY(32)
AS
BEGIN
    RETURN HASHBYTES('SHA2_256', CONCAT(@Salt, N'|', @Password));
END;
GO

-- ---------------------------------------------------------------------------
-- UDF 2: fn_CalculatePlatformFee (scalar)
-- Tiered commission read from PlatformSetting so admins can change rates
-- without code changes:
--   * standard rate (default 10%) for payments below the threshold
--   * discounted rate (default 7%) for payments >= threshold (default 5000)
-- ---------------------------------------------------------------------------
CREATE OR ALTER FUNCTION dbo.fn_CalculatePlatformFee
(
    @Amount DECIMAL(12,2)
)
RETURNS DECIMAL(12,2)
AS
BEGIN
    IF @Amount IS NULL OR @Amount <= 0
        RETURN 0;

    DECLARE @StandardPct  DECIMAL(5,2)  = ISNULL((SELECT TRY_CAST(SettingValue AS DECIMAL(5,2))  FROM dbo.PlatformSetting WHERE SettingKey = N'PLATFORM_FEE_PERCENT'), 10);
    DECLARE @DiscountPct  DECIMAL(5,2)  = ISNULL((SELECT TRY_CAST(SettingValue AS DECIMAL(5,2))  FROM dbo.PlatformSetting WHERE SettingKey = N'DISCOUNT_FEE_PERCENT'), 7);
    DECLARE @Threshold    DECIMAL(12,2) = ISNULL((SELECT TRY_CAST(SettingValue AS DECIMAL(12,2)) FROM dbo.PlatformSetting WHERE SettingKey = N'DISCOUNT_THRESHOLD'), 5000);

    RETURN CAST(ROUND(@Amount * (CASE WHEN @Amount >= @Threshold THEN @DiscountPct ELSE @StandardPct END) / 100.0, 2) AS DECIMAL(12,2));
END;
GO

-- ---------------------------------------------------------------------------
-- UDF 3: fn_GetFreelancerAvgRating (scalar)
-- Average rating a freelancer received from clients (0 when no reviews yet).
-- ---------------------------------------------------------------------------
CREATE OR ALTER FUNCTION dbo.fn_GetFreelancerAvgRating
(
    @FreelancerID INT
)
RETURNS DECIMAL(3,2)
AS
BEGIN
    DECLARE @Avg DECIMAL(3,2);

    SELECT @Avg = CAST(AVG(CAST(r.Rating AS DECIMAL(4,2))) AS DECIMAL(3,2))
    FROM dbo.Review r
    JOIN dbo.ProjectAssignment a ON a.AssignmentID = r.AssignmentID
    JOIN dbo.Proposal p          ON p.ProposalID   = a.ProposalID
    WHERE p.FreelancerID = @FreelancerID
      AND r.ReviewerRole = N'Client';          -- only reviews written ABOUT the freelancer

    RETURN ISNULL(@Avg, 0);
END;
GO

-- ---------------------------------------------------------------------------
-- UDF 4: fn_GetClientAvgRating (scalar)
-- Average rating a client received from freelancers.
-- ---------------------------------------------------------------------------
CREATE OR ALTER FUNCTION dbo.fn_GetClientAvgRating
(
    @ClientID INT
)
RETURNS DECIMAL(3,2)
AS
BEGIN
    DECLARE @Avg DECIMAL(3,2);

    SELECT @Avg = CAST(AVG(CAST(r.Rating AS DECIMAL(4,2))) AS DECIMAL(3,2))
    FROM dbo.Review r
    JOIN dbo.ProjectAssignment a ON a.AssignmentID = r.AssignmentID
    JOIN dbo.Proposal p          ON p.ProposalID   = a.ProposalID
    JOIN dbo.Project pj          ON pj.ProjectID   = p.ProjectID
    WHERE pj.ClientID = @ClientID
      AND r.ReviewerRole = N'Freelancer';

    RETURN ISNULL(@Avg, 0);
END;
GO

-- ---------------------------------------------------------------------------
-- UDF 5: fn_GetFreelancerSkillMatch (scalar)
-- Percentage of a project's REQUIRED skills that a freelancer possesses.
-- If a project has no "Required" skills, all its listed skills are used.
-- ---------------------------------------------------------------------------
CREATE OR ALTER FUNCTION dbo.fn_GetFreelancerSkillMatch
(
    @FreelancerID INT,
    @ProjectID    INT
)
RETURNS DECIMAL(5,1)
AS
BEGIN
    DECLARE @Total INT, @Matched INT;
    DECLARE @HasRequired BIT = CASE WHEN EXISTS (SELECT 1 FROM dbo.ProjectSkill WHERE ProjectID = @ProjectID AND ImportanceLevel = N'Required') THEN 1 ELSE 0 END;

    SELECT @Total   = COUNT(*),
           @Matched = SUM(CASE WHEN fs.FreelancerID IS NOT NULL THEN 1 ELSE 0 END)
    FROM dbo.ProjectSkill ps
    LEFT JOIN dbo.FreelancerSkill fs ON fs.SkillID = ps.SkillID AND fs.FreelancerID = @FreelancerID
    WHERE ps.ProjectID = @ProjectID
      AND (@HasRequired = 0 OR ps.ImportanceLevel = N'Required');

    IF ISNULL(@Total, 0) = 0
        RETURN 100.0;      -- no skills specified => everyone is a match

    RETURN CAST(100.0 * @Matched / @Total AS DECIMAL(5,1));
END;
GO

-- ---------------------------------------------------------------------------
-- UDF 6: fn_GetProjectFinancials (inline table-valued)
-- Full money picture of a project: agreed total, paid, outstanding,
-- platform fees earned and freelancer net earnings.
-- ---------------------------------------------------------------------------
CREATE OR ALTER FUNCTION dbo.fn_GetProjectFinancials
(
    @ProjectID INT
)
RETURNS TABLE
AS
RETURN
(
    SELECT  pj.ProjectID,
            pj.Title,
            pj.BudgetMin,
            pj.BudgetMax,
            a.AssignmentID,
            ISNULL(a.AgreedAmount, 0)                                                         AS AgreedAmount,
            ISNULL(SUM(CASE WHEN py.PaymentStatus = N'Completed' THEN py.Amount END), 0)      AS TotalPaid,
            ISNULL(a.AgreedAmount, 0)
              - ISNULL(SUM(CASE WHEN py.PaymentStatus = N'Completed' THEN py.Amount END), 0)  AS OutstandingAmount,
            ISNULL(SUM(CASE WHEN py.PaymentStatus = N'Completed' THEN py.PlatformFee END), 0) AS PlatformFees,
            ISNULL(SUM(CASE WHEN py.PaymentStatus = N'Completed' THEN py.FreelancerPayout END), 0) AS FreelancerNetEarnings,
            ISNULL(SUM(CASE WHEN py.PaymentStatus = N'Pending' THEN py.Amount END), 0)        AS PendingAmount,
            COUNT(py.PaymentID)                                                               AS PaymentCount
    FROM dbo.Project pj
    LEFT JOIN dbo.Proposal p           ON p.ProjectID = pj.ProjectID
    LEFT JOIN dbo.ProjectAssignment a  ON a.ProposalID = p.ProposalID AND a.AssignmentStatus <> N'Terminated'
    LEFT JOIN dbo.Payment py           ON py.AssignmentID = a.AssignmentID
    WHERE pj.ProjectID = @ProjectID
      AND (a.AssignmentID IS NOT NULL OR NOT EXISTS (SELECT 1 FROM dbo.Proposal p2
                                                     JOIN dbo.ProjectAssignment a2 ON a2.ProposalID = p2.ProposalID
                                                     WHERE p2.ProjectID = pj.ProjectID AND a2.AssignmentStatus <> N'Terminated'))
    GROUP BY pj.ProjectID, pj.Title, pj.BudgetMin, pj.BudgetMax, a.AssignmentID, a.AgreedAmount
);
GO

/* ============================================================================
   SECTION 4 - TRIGGERS
   All triggers are set-based (safe for multi-row INSERT/UPDATE statements).
   THROW inside a trigger rolls back the whole transaction, so invalid
   business operations never leave partial data behind.
   ============================================================================ */

-- ---------------------------------------------------------------------------
-- TRIGGER 1: trg_Assignment_AfterInsert
-- When a freelancer is assigned to a project:
--   * validates the business rules (project Open, proposal still pending,
--     freelancer account active, one assignment per project)
--   * marks the chosen proposal Accepted and auto-rejects competing ones
--   * moves the project to 'In Progress'
-- ---------------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.trg_Assignment_AfterInsert
ON dbo.ProjectAssignment
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) RETURN;

    -- Edge case 1: two assignments for the same project in one statement.
    IF EXISTS (SELECT p.ProjectID
               FROM inserted i JOIN dbo.Proposal p ON p.ProposalID = i.ProposalID
               GROUP BY p.ProjectID HAVING COUNT(*) > 1)
        THROW 50010, N'Only one freelancer can be assigned to a project at a time.', 1;

    -- Edge case 2: project already assigned / completed / cancelled / on hold.
    IF EXISTS (SELECT 1
               FROM inserted i
               JOIN dbo.Proposal p ON p.ProposalID = i.ProposalID
               JOIN dbo.Project pj ON pj.ProjectID = p.ProjectID
               WHERE pj.ProjectStatus <> N'Open')
        THROW 50011, N'A freelancer can only be assigned to a project whose status is Open.', 1;

    -- Edge case 3: proposal was withdrawn / rejected / already accepted.
    IF EXISTS (SELECT 1
               FROM inserted i JOIN dbo.Proposal p ON p.ProposalID = i.ProposalID
               WHERE p.ProposalStatus NOT IN (N'Pending', N'Shortlisted'))
        THROW 50012, N'Only Pending or Shortlisted proposals can be accepted.', 1;

    -- Edge case 4: freelancer account suspended / deactivated.
    IF EXISTS (SELECT 1
               FROM inserted i
               JOIN dbo.Proposal p     ON p.ProposalID = i.ProposalID
               JOIN dbo.Freelancer f   ON f.FreelancerID = p.FreelancerID
               JOIN dbo.PlatformUser u ON u.UserID = f.UserID
               WHERE u.AccountStatus <> N'Active')
        THROW 50013, N'The selected freelancer account is not active.', 1;

    -- Accept the chosen proposal.
    UPDATE p
    SET    ProposalStatus = N'Accepted'
    FROM   dbo.Proposal p
    JOIN   inserted i ON i.ProposalID = p.ProposalID;

    -- Reject all other open proposals for the same project(s).
    UPDATE p
    SET    ProposalStatus = N'Rejected'
    FROM   dbo.Proposal p
    WHERE  p.ProposalStatus IN (N'Pending', N'Shortlisted')
      AND  p.ProjectID IN (SELECT pp.ProjectID FROM inserted i JOIN dbo.Proposal pp ON pp.ProposalID = i.ProposalID);

    -- Pass a human readable note to the audit trigger on Project.
    EXEC sys.sp_set_session_context @key = N'StatusNote', @value = N'Freelancer assigned - project moved to In Progress';

    UPDATE pj
    SET    ProjectStatus = N'In Progress'
    FROM   dbo.Project pj
    JOIN   dbo.Proposal p ON p.ProjectID = pj.ProjectID
    JOIN   inserted i     ON i.ProposalID = p.ProposalID;

    EXEC sys.sp_set_session_context @key = N'StatusNote', @value = NULL;
END;
GO

-- ---------------------------------------------------------------------------
-- TRIGGER 2: trg_Assignment_AfterUpdate
-- Keeps the project status in sync with the assignment lifecycle:
--   Active -> Completed  : project becomes 'Completed' (dates stamped)
--   Active -> Terminated : project is re-opened ('Open') for new proposals
-- Completed / Terminated are final states and cannot be changed again.
-- ---------------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.trg_Assignment_AfterUpdate
ON dbo.ProjectAssignment
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT UPDATE(AssignmentStatus) RETURN;

    IF EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.AssignmentID = i.AssignmentID
               WHERE d.AssignmentStatus IN (N'Completed', N'Terminated')
                 AND i.AssignmentStatus <> d.AssignmentStatus)
        THROW 50014, N'Completed or terminated assignments cannot change status.', 1;

    -- Stamp completion details on the assignment itself.
    UPDATE a
    SET    CompletedDate   = ISNULL(a.CompletedDate, CAST(SYSDATETIME() AS DATE)),
           ProgressPercent = 100
    FROM   dbo.ProjectAssignment a
    JOIN   inserted i ON i.AssignmentID = a.AssignmentID
    JOIN   deleted d  ON d.AssignmentID = i.AssignmentID
    WHERE  i.AssignmentStatus = N'Completed' AND d.AssignmentStatus <> N'Completed';

    -- Completed -> project completed.
    IF EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.AssignmentID = i.AssignmentID
               WHERE i.AssignmentStatus = N'Completed' AND d.AssignmentStatus <> N'Completed')
    BEGIN
        EXEC sys.sp_set_session_context @key = N'StatusNote', @value = N'Assignment completed - project closed';

        UPDATE pj
        SET    ProjectStatus = N'Completed',
               CompletedAt   = CAST(a.CompletedDate AS DATETIME2(0))
        FROM   dbo.Project pj
        JOIN   dbo.Proposal p          ON p.ProjectID = pj.ProjectID
        JOIN   dbo.ProjectAssignment a ON a.ProposalID = p.ProposalID
        JOIN   inserted i              ON i.AssignmentID = a.AssignmentID
        JOIN   deleted d               ON d.AssignmentID = i.AssignmentID
        WHERE  i.AssignmentStatus = N'Completed' AND d.AssignmentStatus <> N'Completed';
    END

    -- Terminated -> project re-opened so the client can hire someone else.
    IF EXISTS (SELECT 1 FROM inserted i JOIN deleted d ON d.AssignmentID = i.AssignmentID
               WHERE i.AssignmentStatus = N'Terminated' AND d.AssignmentStatus <> N'Terminated')
    BEGIN
        EXEC sys.sp_set_session_context @key = N'StatusNote', @value = N'Assignment terminated - project re-opened';

        UPDATE pj
        SET    ProjectStatus = N'Open'
        FROM   dbo.Project pj
        JOIN   dbo.Proposal p ON p.ProjectID = pj.ProjectID
        JOIN   inserted i     ON i.ProposalID = p.ProposalID
        JOIN   deleted d      ON d.AssignmentID = i.AssignmentID
        WHERE  i.AssignmentStatus = N'Terminated' AND d.AssignmentStatus <> N'Terminated'
          AND  pj.ProjectStatus = N'In Progress';
    END

    EXEC sys.sp_set_session_context @key = N'StatusNote', @value = NULL;
END;
GO

-- ---------------------------------------------------------------------------
-- TRIGGER 3: trg_Payment_SyncAssignmentBalance
-- Fires whenever a payment is recorded, changed (e.g. Pending -> Completed,
-- Completed -> Refunded) or deleted:
--   * snapshots the platform fee using fn_CalculatePlatformFee
--   * blocks payments against terminated assignments
--   * blocks over-payment beyond the agreed amount
--   * recalculates AmountPaid (and therefore OutstandingAmount) and the
--     Unpaid / Partially Paid / Fully Paid status of the assignment
-- ---------------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.trg_Payment_SyncAssignmentBalance
ON dbo.Payment
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted) RETURN;

    -- New payments are not allowed on terminated assignments.
    IF EXISTS (SELECT 1
               FROM inserted i
               LEFT JOIN deleted d ON d.PaymentID = i.PaymentID
               JOIN dbo.ProjectAssignment a ON a.AssignmentID = i.AssignmentID
               WHERE d.PaymentID IS NULL AND a.AssignmentStatus = N'Terminated')
        THROW 50030, N'Payments cannot be recorded against a terminated assignment.', 1;

    -- Fee snapshot for new rows or when the amount is edited.
    -- (Direct trigger recursion is OFF by default, so this UPDATE does not re-fire the trigger.)
    UPDATE py
    SET    PlatformFee = dbo.fn_CalculatePlatformFee(py.Amount)
    FROM   dbo.Payment py
    JOIN   inserted i     ON i.PaymentID = py.PaymentID
    LEFT JOIN deleted d   ON d.PaymentID = i.PaymentID
    WHERE  i.PlatformFee IS NULL OR (d.PaymentID IS NOT NULL AND d.Amount <> i.Amount);

    -- Recalculate totals for every affected assignment (only Completed payments count).
    DECLARE @Totals TABLE (AssignmentID INT PRIMARY KEY, Paid DECIMAL(12,2) NOT NULL);

    INSERT INTO @Totals (AssignmentID, Paid)
    SELECT af.AssignmentID,
           ISNULL(SUM(CASE WHEN py.PaymentStatus = N'Completed' THEN py.Amount END), 0)
    FROM  (SELECT AssignmentID FROM inserted UNION SELECT AssignmentID FROM deleted) af
    LEFT JOIN dbo.Payment py ON py.AssignmentID = af.AssignmentID
    GROUP BY af.AssignmentID;

    IF EXISTS (SELECT 1 FROM @Totals t JOIN dbo.ProjectAssignment a ON a.AssignmentID = t.AssignmentID
               WHERE t.Paid > a.AgreedAmount)
        THROW 50031, N'Payment rejected: total paid would exceed the agreed project amount.', 1;

    UPDATE a
    SET    AmountPaid    = t.Paid,
           PaymentStatus = CASE WHEN t.Paid = 0                THEN N'Unpaid'
                                WHEN t.Paid >= a.AgreedAmount  THEN N'Fully Paid'
                                ELSE N'Partially Paid' END
    FROM   dbo.ProjectAssignment a
    JOIN   @Totals t ON t.AssignmentID = a.AssignmentID;
END;
GO

-- ---------------------------------------------------------------------------
-- TRIGGER 4: trg_Project_StatusAudit
-- Project tracking / audit trail. Logs every status change into
-- ProjectStatusHistory and enforces cancellation rules:
--   * a project with an ACTIVE assignment cannot be cancelled
--   * cancelling a project auto-rejects its pending proposals
-- ---------------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.trg_Project_StatusAudit
ON dbo.Project
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) RETURN;

    IF EXISTS (SELECT 1
               FROM inserted i
               JOIN deleted d               ON d.ProjectID = i.ProjectID
               JOIN dbo.Proposal p          ON p.ProjectID = i.ProjectID
               JOIN dbo.ProjectAssignment a ON a.ProposalID = p.ProposalID
               WHERE i.ProjectStatus = N'Cancelled' AND d.ProjectStatus <> N'Cancelled'
                 AND a.AssignmentStatus = N'Active')
        THROW 50020, N'Cannot cancel a project while a freelancer assignment is active. Terminate the assignment first.', 1;

    INSERT INTO dbo.ProjectStatusHistory (ProjectID, OldStatus, NewStatus, ChangeNote)
    SELECT i.ProjectID,
           d.ProjectStatus,
           i.ProjectStatus,
           COALESCE(CAST(SESSION_CONTEXT(N'StatusNote') AS NVARCHAR(255)),
                    CASE WHEN d.ProjectID IS NULL THEN N'Project posted' ELSE N'Status updated manually' END)
    FROM inserted i
    LEFT JOIN deleted d ON d.ProjectID = i.ProjectID
    WHERE d.ProjectID IS NULL OR d.ProjectStatus <> i.ProjectStatus;

    UPDATE pr
    SET    ProposalStatus = N'Rejected'
    FROM   dbo.Proposal pr
    JOIN   inserted i     ON i.ProjectID = pr.ProjectID
    LEFT JOIN deleted d   ON d.ProjectID = i.ProjectID
    WHERE  i.ProjectStatus = N'Cancelled'
      AND  ISNULL(d.ProjectStatus, N'') <> N'Cancelled'
      AND  pr.ProposalStatus IN (N'Pending', N'Shortlisted');
END;
GO

-- ---------------------------------------------------------------------------
-- TRIGGER 5: trg_Review_ValidateAssignment
-- Reviews may only be written once the work is completed.
-- ---------------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.trg_Review_ValidateAssignment
ON dbo.Review
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM inserted i
               JOIN dbo.ProjectAssignment a ON a.AssignmentID = i.AssignmentID
               WHERE a.AssignmentStatus <> N'Completed')
        THROW 50040, N'Reviews can only be submitted for completed assignments.', 1;
END;
GO

/* ============================================================================
   SECTION 5 - VIEWS
   Aggregates are pre-computed in derived tables before joining so that the
   one-to-many joins never multiply (fan-out) the totals.
   ============================================================================ */

-- ---------------------------------------------------------------------------
-- VIEW 1: vw_FreelancerProjectSummary
-- ---------------------------------------------------------------------------
CREATE OR ALTER VIEW dbo.vw_FreelancerProjectSummary
AS
SELECT  f.FreelancerID,
        f.UserID,
        f.FirstName + N' ' + f.LastName                  AS FreelancerName,
        f.FirstName,
        f.LastName,
        f.ProfessionalTitle,
        f.Bio,
        f.Country,
        f.HourlyRate,
        f.ExperienceYears,
        f.AvailabilityStatus,
        f.IsVerified,
        f.PortfolioURL,
        f.AvatarURL,
        u.Email,
        u.AccountStatus,
        u.CreatedAt                                      AS MemberSince,
        ISNULL(pr.TotalProposals, 0)                     AS TotalProposals,
        ISNULL(pr.AcceptedProposals, 0)                  AS AcceptedProposals,
        ISNULL(asg.ActiveProjects, 0)                    AS ActiveProjects,
        ISNULL(asg.CompletedProjects, 0)                 AS CompletedProjects,
        ISNULL(asg.TotalContractValue, 0)                AS TotalContractValue,
        ISNULL(pay.GrossEarnings, 0)                     AS GrossEarnings,
        ISNULL(pay.PlatformFees, 0)                      AS PlatformFees,
        ISNULL(pay.NetEarnings, 0)                       AS NetEarnings,
        dbo.fn_GetFreelancerAvgRating(f.FreelancerID)    AS AvgRating,
        ISNULL(rv.ReviewCount, 0)                        AS ReviewCount,
        ISNULL(sk.SkillCount, 0)                         AS SkillCount,
        sk.SkillList,
        ISNULL(sv.ActiveServices, 0)                     AS ActiveServices
FROM dbo.Freelancer f
JOIN dbo.PlatformUser u ON u.UserID = f.UserID
LEFT JOIN (SELECT FreelancerID,
                  COUNT(*) AS TotalProposals,
                  SUM(CASE WHEN ProposalStatus = N'Accepted' THEN 1 ELSE 0 END) AS AcceptedProposals
           FROM dbo.Proposal GROUP BY FreelancerID) pr ON pr.FreelancerID = f.FreelancerID
LEFT JOIN (SELECT p.FreelancerID,
                  SUM(CASE WHEN a.AssignmentStatus = N'Active'    THEN 1 ELSE 0 END) AS ActiveProjects,
                  SUM(CASE WHEN a.AssignmentStatus = N'Completed' THEN 1 ELSE 0 END) AS CompletedProjects,
                  SUM(CASE WHEN a.AssignmentStatus <> N'Terminated' THEN a.AgreedAmount ELSE 0 END) AS TotalContractValue
           FROM dbo.ProjectAssignment a JOIN dbo.Proposal p ON p.ProposalID = a.ProposalID
           GROUP BY p.FreelancerID) asg ON asg.FreelancerID = f.FreelancerID
LEFT JOIN (SELECT p.FreelancerID,
                  SUM(py.Amount)           AS GrossEarnings,
                  SUM(py.PlatformFee)      AS PlatformFees,
                  SUM(py.FreelancerPayout) AS NetEarnings
           FROM dbo.Payment py
           JOIN dbo.ProjectAssignment a ON a.AssignmentID = py.AssignmentID
           JOIN dbo.Proposal p          ON p.ProposalID = a.ProposalID
           WHERE py.PaymentStatus = N'Completed'
           GROUP BY p.FreelancerID) pay ON pay.FreelancerID = f.FreelancerID
LEFT JOIN (SELECT p.FreelancerID, COUNT(*) AS ReviewCount
           FROM dbo.Review r
           JOIN dbo.ProjectAssignment a ON a.AssignmentID = r.AssignmentID
           JOIN dbo.Proposal p          ON p.ProposalID = a.ProposalID
           WHERE r.ReviewerRole = N'Client'
           GROUP BY p.FreelancerID) rv ON rv.FreelancerID = f.FreelancerID
LEFT JOIN (SELECT fs.FreelancerID,
                  COUNT(*) AS SkillCount,
                  STRING_AGG(s.SkillName, N', ') WITHIN GROUP (
                      ORDER BY CASE fs.ProficiencyLevel WHEN N'Expert' THEN 1 WHEN N'Advanced' THEN 2
                                                         WHEN N'Intermediate' THEN 3 ELSE 4 END, s.SkillName) AS SkillList
           FROM dbo.FreelancerSkill fs JOIN dbo.AISkill s ON s.SkillID = fs.SkillID
           GROUP BY fs.FreelancerID) sk ON sk.FreelancerID = f.FreelancerID
LEFT JOIN (SELECT FreelancerID, COUNT(*) AS ActiveServices
           FROM dbo.AIService WHERE IsActive = 1 GROUP BY FreelancerID) sv ON sv.FreelancerID = f.FreelancerID;
GO

-- ---------------------------------------------------------------------------
-- VIEW 2: vw_ClientProjectSummary
-- ---------------------------------------------------------------------------
CREATE OR ALTER VIEW dbo.vw_ClientProjectSummary
AS
SELECT  c.ClientID,
        c.UserID,
        c.DisplayName                                AS ClientName,
        c.ClientType,
        c.ContactPerson,
        c.Industry,
        c.Country,
        c.CompanySize,
        c.Website,
        c.AvatarURL,
        c.Description,
        u.Email,
        u.AccountStatus,
        u.CreatedAt                                  AS MemberSince,
        ISNULL(pj.TotalProjects, 0)                  AS TotalProjects,
        ISNULL(pj.OpenProjects, 0)                   AS OpenProjects,
        ISNULL(pj.InProgressProjects, 0)             AS InProgressProjects,
        ISNULL(pj.CompletedProjects, 0)              AS CompletedProjects,
        ISNULL(pj.CancelledProjects, 0)              AS CancelledProjects,
        ISNULL(pj.TotalBudgetPosted, 0)              AS TotalBudgetPosted,
        ISNULL(pay.TotalSpent, 0)                    AS TotalSpent,
        ISNULL(pay.FeesPaid, 0)                      AS PlatformFeesGenerated,
        ISNULL(bal.OutstandingBalance, 0)            AS OutstandingBalance,
        dbo.fn_GetClientAvgRating(c.ClientID)        AS AvgRatingReceived
FROM dbo.Client c
JOIN dbo.PlatformUser u ON u.UserID = c.UserID
LEFT JOIN (SELECT ClientID,
                  COUNT(*) AS TotalProjects,
                  SUM(CASE WHEN ProjectStatus = N'Open'        THEN 1 ELSE 0 END) AS OpenProjects,
                  SUM(CASE WHEN ProjectStatus = N'In Progress' THEN 1 ELSE 0 END) AS InProgressProjects,
                  SUM(CASE WHEN ProjectStatus = N'Completed'   THEN 1 ELSE 0 END) AS CompletedProjects,
                  SUM(CASE WHEN ProjectStatus = N'Cancelled'   THEN 1 ELSE 0 END) AS CancelledProjects,
                  SUM(BudgetMax) AS TotalBudgetPosted
           FROM dbo.Project GROUP BY ClientID) pj ON pj.ClientID = c.ClientID
LEFT JOIN (SELECT prj.ClientID, SUM(py.Amount) AS TotalSpent, SUM(py.PlatformFee) AS FeesPaid
           FROM dbo.Payment py
           JOIN dbo.ProjectAssignment a ON a.AssignmentID = py.AssignmentID
           JOIN dbo.Proposal p          ON p.ProposalID = a.ProposalID
           JOIN dbo.Project prj         ON prj.ProjectID = p.ProjectID
           WHERE py.PaymentStatus = N'Completed'
           GROUP BY prj.ClientID) pay ON pay.ClientID = c.ClientID
LEFT JOIN (SELECT prj.ClientID, SUM(a.OutstandingAmount) AS OutstandingBalance
           FROM dbo.ProjectAssignment a
           JOIN dbo.Proposal p  ON p.ProposalID = a.ProposalID
           JOIN dbo.Project prj ON prj.ProjectID = p.ProjectID
           WHERE a.AssignmentStatus <> N'Terminated'
           GROUP BY prj.ClientID) bal ON bal.ClientID = c.ClientID;
GO

-- ---------------------------------------------------------------------------
-- VIEW 3: vw_ProjectPaymentSummary  (one row per assignment)
-- ---------------------------------------------------------------------------
CREATE OR ALTER VIEW dbo.vw_ProjectPaymentSummary
AS
SELECT  pj.ProjectID,
        pj.Title                                  AS ProjectTitle,
        pj.ProjectStatus,
        cat.CategoryID,
        cat.CategoryName,
        c.ClientID,
        c.DisplayName                             AS ClientName,
        f.FreelancerID,
        f.FirstName + N' ' + f.LastName           AS FreelancerName,
        a.AssignmentID,
        a.ProposalID,
        a.AssignmentStatus,
        a.StartDate,
        a.DueDate,
        a.CompletedDate,
        a.ProgressPercent,
        a.AgreedAmount,
        a.AmountPaid,
        a.OutstandingAmount,
        a.PaymentStatus,
        ISNULL(py.TotalFees, 0)                   AS TotalPlatformFees,
        ISNULL(py.FreelancerNet, 0)               AS FreelancerNetReceived,
        ISNULL(py.PaymentCount, 0)                AS CompletedPayments,
        py.LastPaymentDate
FROM dbo.ProjectAssignment a
JOIN dbo.Proposal p      ON p.ProposalID   = a.ProposalID
JOIN dbo.Project pj      ON pj.ProjectID   = p.ProjectID
JOIN dbo.Client c        ON c.ClientID     = pj.ClientID
JOIN dbo.Freelancer f    ON f.FreelancerID = p.FreelancerID
JOIN dbo.AICategory cat  ON cat.CategoryID = pj.CategoryID
LEFT JOIN (SELECT AssignmentID,
                  SUM(PlatformFee)      AS TotalFees,
                  SUM(FreelancerPayout) AS FreelancerNet,
                  COUNT(*)              AS PaymentCount,
                  MAX(PaymentDate)      AS LastPaymentDate
           FROM dbo.Payment
           WHERE PaymentStatus = N'Completed'
           GROUP BY AssignmentID) py ON py.AssignmentID = a.AssignmentID;
GO

-- ---------------------------------------------------------------------------
-- VIEW 4: vw_AIServiceCatalog  (AI service report / marketplace listing)
-- ---------------------------------------------------------------------------
CREATE OR ALTER VIEW dbo.vw_AIServiceCatalog
AS
SELECT  s.ServiceID,
        s.ServiceTitle,
        s.Description,
        s.PricingModel,
        s.BasePrice,
        s.DeliveryDays,
        s.IsActive,
        s.CreatedAt,
        cat.CategoryID,
        cat.CategoryName,
        cat.IconKey,
        f.FreelancerID,
        f.FirstName + N' ' + f.LastName              AS FreelancerName,
        f.ProfessionalTitle,
        f.Country,
        f.IsVerified,
        f.AvatarURL                                  AS FreelancerAvatarURL,
        u.AccountStatus,
        dbo.fn_GetFreelancerAvgRating(f.FreelancerID) AS FreelancerRating,
        (SELECT COUNT(*) FROM dbo.Review r
         JOIN dbo.ProjectAssignment a ON a.AssignmentID = r.AssignmentID
         JOIN dbo.Proposal p          ON p.ProposalID = a.ProposalID
         WHERE p.FreelancerID = f.FreelancerID AND r.ReviewerRole = N'Client') AS FreelancerReviewCount
FROM dbo.AIService s
JOIN dbo.AICategory cat  ON cat.CategoryID = s.CategoryID
JOIN dbo.Freelancer f    ON f.FreelancerID = s.FreelancerID
JOIN dbo.PlatformUser u  ON u.UserID = f.UserID;
GO

-- ---------------------------------------------------------------------------
-- VIEW 5: vw_ProjectBoard  (AI project report / job board listing)
-- ---------------------------------------------------------------------------
CREATE OR ALTER VIEW dbo.vw_ProjectBoard
AS
SELECT  pj.ProjectID,
        pj.Title,
        pj.Description,
        pj.BudgetType,
        pj.BudgetMin,
        pj.BudgetMax,
        pj.ExperienceLevel,
        pj.Deadline,
        pj.ProjectStatus,
        pj.PostedAt,
        pj.CompletedAt,
        cat.CategoryID,
        cat.CategoryName,
        cat.IconKey,
        c.ClientID,
        c.DisplayName                    AS ClientName,
        c.ClientType,
        c.Country                        AS ClientCountry,
        c.AvatarURL                      AS ClientAvatarURL,
        ISNULL(pr.ProposalCount, 0)      AS ProposalCount,
        pr.AvgBid,
        sk.RequiredSkills,
        sk.SkillIDs,
        ISNULL(rq.RequirementCount, 0)   AS RequirementCount,
        asg.AssignmentID,
        asg.FreelancerID                 AS AssignedFreelancerID,
        asg.FreelancerName               AS AssignedFreelancerName
FROM dbo.Project pj
JOIN dbo.AICategory cat ON cat.CategoryID = pj.CategoryID
JOIN dbo.Client c       ON c.ClientID = pj.ClientID
LEFT JOIN (SELECT ProjectID, COUNT(*) AS ProposalCount, CAST(AVG(BidAmount) AS DECIMAL(12,2)) AS AvgBid
           FROM dbo.Proposal WHERE ProposalStatus <> N'Withdrawn' GROUP BY ProjectID) pr ON pr.ProjectID = pj.ProjectID
LEFT JOIN (SELECT ps.ProjectID,
                  STRING_AGG(s.SkillName, N', ') WITHIN GROUP (ORDER BY ps.ImportanceLevel DESC, s.SkillName) AS RequiredSkills,
                  STRING_AGG(CAST(s.SkillID AS NVARCHAR(10)), N',') AS SkillIDs
           FROM dbo.ProjectSkill ps JOIN dbo.AISkill s ON s.SkillID = ps.SkillID
           GROUP BY ps.ProjectID) sk ON sk.ProjectID = pj.ProjectID
LEFT JOIN (SELECT ProjectID, COUNT(*) AS RequirementCount
           FROM dbo.ProjectRequirement GROUP BY ProjectID) rq ON rq.ProjectID = pj.ProjectID
LEFT JOIN (SELECT p.ProjectID, a.AssignmentID, p.FreelancerID, f.FirstName + N' ' + f.LastName AS FreelancerName
           FROM dbo.ProjectAssignment a
           JOIN dbo.Proposal p   ON p.ProposalID = a.ProposalID
           JOIN dbo.Freelancer f ON f.FreelancerID = p.FreelancerID
           WHERE a.AssignmentStatus <> N'Terminated') asg ON asg.ProjectID = pj.ProjectID;
GO

-- ---------------------------------------------------------------------------
-- VIEW 6: vw_MonthlyRevenue  (revenue trend analysis)
-- ---------------------------------------------------------------------------
CREATE OR ALTER VIEW dbo.vw_MonthlyRevenue
AS
SELECT  YEAR(py.PaymentDate)                      AS PaymentYear,
        MONTH(py.PaymentDate)                     AS PaymentMonth,
        CONVERT(CHAR(7), py.PaymentDate, 126)     AS YearMonth,       -- 'yyyy-mm'
        COUNT(*)                                  AS PaymentCount,
        SUM(py.Amount)                            AS GrossVolume,
        SUM(py.PlatformFee)                       AS PlatformRevenue,
        SUM(py.FreelancerPayout)                  AS FreelancerPayouts,
        COUNT(DISTINCT py.AssignmentID)           AS ProjectsPaid
FROM dbo.Payment py
WHERE py.PaymentStatus = N'Completed'
GROUP BY YEAR(py.PaymentDate), MONTH(py.PaymentDate), CONVERT(CHAR(7), py.PaymentDate, 126);
GO

/* ============================================================================
   SECTION 6 - STORED PROCEDURES
   All write procedures use explicit transactions with TRY / CATCH and
   XACT_STATE() checks so partial writes are never committed on error.
   ============================================================================ */

-- ---------------------------------------------------------------------------
-- SP 1: sp_AuthenticateUser
-- Verifies email & password against salted SHA2_256 hash and returns profile.
-- ---------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.sp_AuthenticateUser
    @Email    NVARCHAR(150),
    @Password NVARCHAR(128)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @UserID INT, @Status NVARCHAR(20), @Salt NVARCHAR(36), @Hash VARBINARY(32);

    SELECT @UserID = UserID, @Status = AccountStatus, @Salt = PasswordSalt, @Hash = PasswordHash
    FROM dbo.PlatformUser
    WHERE Email = LOWER(LTRIM(RTRIM(@Email)));

    IF @UserID IS NULL OR @Hash <> dbo.fn_HashPassword(@Password, @Salt)
        THROW 50100, N'Invalid email address or password.', 1;

    IF @Status <> N'Active'
        THROW 50101, N'This account is currently suspended or deactivated.', 1;

    UPDATE dbo.PlatformUser SET LastLoginAt = SYSDATETIME() WHERE UserID = @UserID;

    SELECT  u.UserID,
            u.Email,
            u.UserRole,
            u.AccountStatus,
            u.PhoneNumber,
            u.CreatedAt,
            u.LastLoginAt,
            f.FreelancerID,
            c.ClientID,
            s.StaffID,
            COALESCE(f.FirstName + N' ' + f.LastName, c.DisplayName, s.FullName) AS DisplayName,
            COALESCE(f.ProfessionalTitle, c.Industry, s.JobTitle)                AS Subtitle,
            COALESCE(f.AvatarURL, c.AvatarURL)                                   AS AvatarURL
    FROM dbo.PlatformUser u
    LEFT JOIN dbo.Freelancer f ON f.UserID = u.UserID
    LEFT JOIN dbo.Client c     ON c.UserID = u.UserID
    LEFT JOIN dbo.Staff s      ON s.UserID = u.UserID
    WHERE u.UserID = @UserID;
END;
GO

-- ---------------------------------------------------------------------------
-- SP 2: sp_RegisterFreelancer
-- Atomically creates PlatformUser + Freelancer profile (+ optional skills JSON).
-- ---------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.sp_RegisterFreelancer
    @Email             NVARCHAR(150),
    @Password          NVARCHAR(128),
    @PhoneNumber       NVARCHAR(20)   = NULL,
    @FirstName         NVARCHAR(50),
    @LastName          NVARCHAR(50),
    @ProfessionalTitle NVARCHAR(120),
    @Bio               NVARCHAR(1000) = NULL,
    @HourlyRate        DECIMAL(10,2),
    @ExperienceYears   TINYINT        = 0,
    @Country           NVARCHAR(60),
    @PortfolioURL      NVARCHAR(255)  = NULL,
    @SkillsJson        NVARCHAR(MAX)  = NULL    -- [{"skillId":1,"proficiencyLevel":"Expert","yearsOfExperience":4}]
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRAN;

        DECLARE @CleanEmail NVARCHAR(150) = LOWER(LTRIM(RTRIM(@Email)));
        IF EXISTS (SELECT 1 FROM dbo.PlatformUser WHERE Email = @CleanEmail)
            THROW 50102, N'An account with this email address already exists.', 1;

        DECLARE @Salt NVARCHAR(36) = CONVERT(NVARCHAR(36), NEWID());
        DECLARE @UserID INT, @FreelancerID INT;

        INSERT INTO dbo.PlatformUser (Email, PasswordHash, PasswordSalt, UserRole, PhoneNumber)
        VALUES (@CleanEmail, dbo.fn_HashPassword(@Password, @Salt), @Salt, N'Freelancer', @PhoneNumber);
        SET @UserID = SCOPE_IDENTITY();

        INSERT INTO dbo.Freelancer (UserID, FirstName, LastName, ProfessionalTitle, Bio, HourlyRate, ExperienceYears, Country, PortfolioURL)
        VALUES (@UserID, @FirstName, @LastName, @ProfessionalTitle, @Bio, @HourlyRate, @ExperienceYears, @Country, @PortfolioURL);
        SET @FreelancerID = SCOPE_IDENTITY();

        IF @SkillsJson IS NOT NULL AND ISJSON(@SkillsJson) = 1
        BEGIN
            INSERT INTO dbo.FreelancerSkill (FreelancerID, SkillID, ProficiencyLevel, YearsOfExperience)
            SELECT @FreelancerID, SkillID, ISNULL(ProficiencyLevel, N'Intermediate'), ISNULL(YearsOfExperience, 0)
            FROM OPENJSON(@SkillsJson)
            WITH (
                SkillID           INT           '$.skillId',
                ProficiencyLevel  NVARCHAR(20)  '$.proficiencyLevel',
                YearsOfExperience DECIMAL(4,1)  '$.yearsOfExperience'
            );
        END

        COMMIT TRAN;

        SELECT * FROM dbo.vw_FreelancerProjectSummary WHERE FreelancerID = @FreelancerID;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRAN;
        THROW;
    END CATCH
END;
GO

-- ---------------------------------------------------------------------------
-- SP 3: sp_RegisterClient
-- Atomically creates PlatformUser + Client/Organization profile.
-- ---------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.sp_RegisterClient
    @Email         NVARCHAR(150),
    @Password      NVARCHAR(128),
    @PhoneNumber   NVARCHAR(20)   = NULL,
    @ClientType    NVARCHAR(20)   = N'Organization',
    @DisplayName   NVARCHAR(120),
    @ContactPerson NVARCHAR(100),
    @Industry      NVARCHAR(60),
    @Country       NVARCHAR(60),
    @CompanySize   NVARCHAR(20)   = NULL,
    @Website       NVARCHAR(255)  = NULL,
    @Description   NVARCHAR(1000) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRAN;

        DECLARE @CleanEmail NVARCHAR(150) = LOWER(LTRIM(RTRIM(@Email)));
        IF EXISTS (SELECT 1 FROM dbo.PlatformUser WHERE Email = @CleanEmail)
            THROW 50102, N'An account with this email address already exists.', 1;

        DECLARE @Salt NVARCHAR(36) = CONVERT(NVARCHAR(36), NEWID());
        DECLARE @UserID INT, @ClientID INT;

        INSERT INTO dbo.PlatformUser (Email, PasswordHash, PasswordSalt, UserRole, PhoneNumber)
        VALUES (@CleanEmail, dbo.fn_HashPassword(@Password, @Salt), @Salt, N'Client', @PhoneNumber);
        SET @UserID = SCOPE_IDENTITY();

        INSERT INTO dbo.Client (UserID, ClientType, DisplayName, ContactPerson, Industry, Country, CompanySize, Website, Description)
        VALUES (@UserID, @ClientType, @DisplayName, @ContactPerson, @Industry, @Country, @CompanySize, @Website, @Description);
        SET @ClientID = SCOPE_IDENTITY();

        COMMIT TRAN;

        SELECT * FROM dbo.vw_ClientProjectSummary WHERE ClientID = @ClientID;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRAN;
        THROW;
    END CATCH
END;
GO

-- ---------------------------------------------------------------------------
-- SP 4: sp_CreateProject
-- Creates a new AI project along with its required AI skills and structured
-- project requirements in one atomic transaction.
-- ---------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.sp_CreateProject
    @ClientID         INT,
    @CategoryID       INT,
    @Title            NVARCHAR(150),
    @Description      NVARCHAR(2000),
    @BudgetType       NVARCHAR(10)   = N'Fixed',
    @BudgetMin        DECIMAL(12,2),
    @BudgetMax        DECIMAL(12,2),
    @ExperienceLevel  NVARCHAR(20)   = N'Intermediate',
    @Deadline         DATE           = NULL,
    @SkillIDsCsv      NVARCHAR(500)  = NULL,   -- e.g. '1,4,7'
    @RequirementsJson NVARCHAR(MAX)  = NULL    -- [{"requirementType":"Technical","description":"...","priority":"High","isMandatory":true}]
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRAN;

        IF NOT EXISTS (SELECT 1 FROM dbo.Client c JOIN dbo.PlatformUser u ON u.UserID = c.UserID
                       WHERE c.ClientID = @ClientID AND u.AccountStatus = N'Active')
            THROW 50110, N'Client account not found or inactive.', 1;

        IF NOT EXISTS (SELECT 1 FROM dbo.AICategory WHERE CategoryID = @CategoryID AND IsActive = 1)
            THROW 50111, N'Selected AI category does not exist or is inactive.', 1;

        IF @BudgetMax < @BudgetMin
            THROW 50112, N'Maximum budget must be greater than or equal to minimum budget.', 1;

        DECLARE @ProjectID INT;

        INSERT INTO dbo.Project (ClientID, CategoryID, Title, Description, BudgetType, BudgetMin, BudgetMax, ExperienceLevel, Deadline)
        VALUES (@ClientID, @CategoryID, @Title, @Description, @BudgetType, @BudgetMin, @BudgetMax, @ExperienceLevel, @Deadline);
        SET @ProjectID = SCOPE_IDENTITY();

        -- Attach required skills from CSV list.
        IF @SkillIDsCsv IS NOT NULL AND LEN(LTRIM(RTRIM(@SkillIDsCsv))) > 0
        BEGIN
            INSERT INTO dbo.ProjectSkill (ProjectID, SkillID, ImportanceLevel)
            SELECT DISTINCT @ProjectID, TRY_CAST(LTRIM(RTRIM(value)) AS INT), N'Required'
            FROM STRING_SPLIT(@SkillIDsCsv, N',')
            WHERE TRY_CAST(LTRIM(RTRIM(value)) AS INT) IS NOT NULL
              AND EXISTS (SELECT 1 FROM dbo.AISkill s WHERE s.SkillID = TRY_CAST(LTRIM(RTRIM(value)) AS INT));
        END

        -- Attach structured project requirements from JSON array.
        IF @RequirementsJson IS NOT NULL AND ISJSON(@RequirementsJson) = 1
        BEGIN
            INSERT INTO dbo.ProjectRequirement (ProjectID, RequirementType, Description, Priority, IsMandatory)
            SELECT @ProjectID,
                   ISNULL(RequirementType, N'Functional'),
                   Description,
                   ISNULL(Priority, N'Medium'),
                   ISNULL(IsMandatory, 1)
            FROM OPENJSON(@RequirementsJson)
            WITH (
                RequirementType NVARCHAR(20)  '$.requirementType',
                Description     NVARCHAR(500) '$.description',
                Priority        NVARCHAR(10)  '$.priority',
                IsMandatory     BIT           '$.isMandatory'
            )
            WHERE Description IS NOT NULL AND LEN(LTRIM(RTRIM(Description))) > 0;
        END

        COMMIT TRAN;

        SELECT * FROM dbo.vw_ProjectBoard WHERE ProjectID = @ProjectID;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRAN;
        THROW;
    END CATCH
END;
GO

-- ---------------------------------------------------------------------------
-- SP 5: sp_SubmitProposal
-- Allows an active freelancer to bid on an Open AI project.
-- ---------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.sp_SubmitProposal
    @ProjectID     INT,
    @FreelancerID  INT,
    @CoverLetter   NVARCHAR(2000),
    @BidAmount     DECIMAL(12,2),
    @EstimatedDays SMALLINT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRAN;

        IF NOT EXISTS (SELECT 1 FROM dbo.Project WHERE ProjectID = @ProjectID AND ProjectStatus = N'Open')
            THROW 50120, N'Proposals can only be submitted for Open projects.', 1;

        IF NOT EXISTS (SELECT 1 FROM dbo.Freelancer f JOIN dbo.PlatformUser u ON u.UserID = f.UserID
                       WHERE f.FreelancerID = @FreelancerID AND u.AccountStatus = N'Active')
            THROW 50121, N'Freelancer account not found or inactive.', 1;

        IF EXISTS (SELECT 1 FROM dbo.Proposal WHERE ProjectID = @ProjectID AND FreelancerID = @FreelancerID)
            THROW 50122, N'You have already submitted a proposal for this project.', 1;

        DECLARE @ProposalID INT;

        INSERT INTO dbo.Proposal (ProjectID, FreelancerID, CoverLetter, BidAmount, EstimatedDays)
        VALUES (@ProjectID, @FreelancerID, @CoverLetter, @BidAmount, @EstimatedDays);
        SET @ProposalID = SCOPE_IDENTITY();

        COMMIT TRAN;

        SELECT  p.*,
                pj.Title AS ProjectTitle,
                f.FirstName + N' ' + f.LastName AS FreelancerName,
                dbo.fn_GetFreelancerSkillMatch(@FreelancerID, @ProjectID) AS SkillMatchPercent
        FROM dbo.Proposal p
        JOIN dbo.Project pj   ON pj.ProjectID = p.ProjectID
        JOIN dbo.Freelancer f ON f.FreelancerID = p.FreelancerID
        WHERE p.ProposalID = @ProposalID;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRAN;
        THROW;
    END CATCH
END;
GO

-- ---------------------------------------------------------------------------
-- SP 6: sp_AssignFreelancer
-- Client selects a proposal and assigns the freelancer.
-- Fires trg_Assignment_AfterInsert -> updates Proposal & Project statuses.
-- ---------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.sp_AssignFreelancer
    @ProposalID    INT,
    @AgreedAmount  DECIMAL(12,2) = NULL,
    @DueDate       DATE          = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRAN;

        DECLARE @BidAmount DECIMAL(12,2), @EstDays SMALLINT, @ProjectDeadline DATE;

        SELECT @BidAmount = p.BidAmount, @EstDays = p.EstimatedDays, @ProjectDeadline = pj.Deadline
        FROM dbo.Proposal p
        JOIN dbo.Project pj ON pj.ProjectID = p.ProjectID
        WHERE p.ProposalID = @ProposalID;

        IF @BidAmount IS NULL
            THROW 50130, N'Proposal not found.', 1;

        DECLARE @FinalAmount DECIMAL(12,2) = ISNULL(@AgreedAmount, @BidAmount);
        DECLARE @StartDate   DATE          = CAST(SYSDATETIME() AS DATE);
        DECLARE @FinalDue    DATE          = COALESCE(@DueDate, @ProjectDeadline, DATEADD(DAY, @EstDays, @StartDate));
        IF @FinalDue < @StartDate SET @FinalDue = DATEADD(DAY, @EstDays, @StartDate);

        DECLARE @AssignmentID INT;

        INSERT INTO dbo.ProjectAssignment (ProposalID, AgreedAmount, StartDate, DueDate)
        VALUES (@ProposalID, @FinalAmount, @StartDate, @FinalDue);
        SET @AssignmentID = SCOPE_IDENTITY();

        COMMIT TRAN;

        SELECT * FROM dbo.vw_ProjectPaymentSummary WHERE AssignmentID = @AssignmentID;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRAN;
        THROW;
    END CATCH
END;
GO

-- ---------------------------------------------------------------------------
-- SP 7: sp_UpdateAssignmentProgress
-- Updates progress percentage or transitions assignment status (Completed /
-- Terminated), firing trg_Assignment_AfterUpdate to keep Project in sync.
-- ---------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.sp_UpdateAssignmentProgress
    @AssignmentID     INT,
    @ProgressPercent  TINYINT      = NULL,
    @AssignmentStatus NVARCHAR(20) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRAN;

        IF NOT EXISTS (SELECT 1 FROM dbo.ProjectAssignment WHERE AssignmentID = @AssignmentID)
            THROW 50135, N'Assignment not found.', 1;

        UPDATE dbo.ProjectAssignment
        SET    ProgressPercent  = ISNULL(@ProgressPercent, ProgressPercent),
               AssignmentStatus = ISNULL(@AssignmentStatus, AssignmentStatus)
        WHERE  AssignmentID = @AssignmentID;

        COMMIT TRAN;

        SELECT * FROM dbo.vw_ProjectPaymentSummary WHERE AssignmentID = @AssignmentID;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRAN;
        THROW;
    END CATCH
END;
GO

-- ---------------------------------------------------------------------------
-- SP 8: sp_RecordPayment
-- Records a client payment against an assignment.
-- Fires trg_Payment_SyncAssignmentBalance -> calculates PlatformFee via UDF
-- and automatically recalculates AmountPaid, OutstandingAmount & PaymentStatus.
-- ---------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.sp_RecordPayment
    @AssignmentID   INT,
    @Amount         DECIMAL(12,2),
    @PaymentMethod  NVARCHAR(20),
    @TransactionRef NVARCHAR(50)  = NULL,
    @PaymentStatus  NVARCHAR(20)  = N'Completed',
    @Notes          NVARCHAR(255) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRAN;

        IF NOT EXISTS (SELECT 1 FROM dbo.ProjectAssignment WHERE AssignmentID = @AssignmentID)
            THROW 50140, N'Project assignment not found.', 1;

        DECLARE @Ref NVARCHAR(50) = ISNULL(NULLIF(LTRIM(RTRIM(@TransactionRef)), N''),
                                           N'TXN-' + CONVERT(NVARCHAR(8), SYSDATETIME(), 112) + N'-' + UPPER(LEFT(CONVERT(NVARCHAR(36), NEWID()), 8)));

        DECLARE @PaymentID INT;

        INSERT INTO dbo.Payment (AssignmentID, Amount, PaymentMethod, TransactionRef, PaymentStatus, Notes)
        VALUES (@AssignmentID, @Amount, @PaymentMethod, @Ref, @PaymentStatus, @Notes);
        SET @PaymentID = SCOPE_IDENTITY();

        COMMIT TRAN;

        SELECT  py.PaymentID,
                py.AssignmentID,
                py.Amount,
                py.PlatformFee,
                py.FreelancerPayout,
                py.PaymentMethod,
                py.TransactionRef,
                py.PaymentStatus,
                py.PaymentDate,
                py.Notes,
                a.AgreedAmount,
                a.AmountPaid        AS AssignmentAmountPaid,
                a.OutstandingAmount AS AssignmentOutstanding,
                a.PaymentStatus     AS AssignmentPaymentStatus
        FROM dbo.Payment py
        JOIN dbo.ProjectAssignment a ON a.AssignmentID = py.AssignmentID
        WHERE py.PaymentID = @PaymentID;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRAN;
        THROW;
    END CATCH
END;
GO

-- ---------------------------------------------------------------------------
-- SP 9: sp_SubmitReview
-- Records a mutual review (Client -> Freelancer or Freelancer -> Client).
-- Fires trg_Review_ValidateAssignment to guarantee the assignment is Completed.
-- ---------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.sp_SubmitReview
    @AssignmentID INT,
    @ReviewerRole NVARCHAR(20),
    @Rating       TINYINT,
    @Comment      NVARCHAR(1000) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRAN;

        IF EXISTS (SELECT 1 FROM dbo.Review WHERE AssignmentID = @AssignmentID AND ReviewerRole = @ReviewerRole)
            THROW 50150, N'A review from this role has already been submitted for this assignment.', 1;

        DECLARE @ReviewID INT;

        INSERT INTO dbo.Review (AssignmentID, ReviewerRole, Rating, Comment)
        VALUES (@AssignmentID, @ReviewerRole, @Rating, @Comment);
        SET @ReviewID = SCOPE_IDENTITY();

        COMMIT TRAN;

        SELECT * FROM dbo.Review WHERE ReviewID = @ReviewID;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRAN;
        THROW;
    END CATCH
END;
GO

-- ---------------------------------------------------------------------------
-- SP 10: sp_FindFreelancersBySkills
-- Retrieves active freelancers filtered by required AI skills (CSV of IDs or
-- names), category, availability, max hourly rate, min rating, or search text.
-- Ranks results by skill match percentage, then average rating.
-- ---------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.sp_FindFreelancersBySkills
    @SkillIDsCsv        NVARCHAR(500) = NULL,   -- e.g. '1,2,5'
    @CategoryID         INT           = NULL,
    @Search             NVARCHAR(100) = NULL,
    @AvailabilityStatus NVARCHAR(20)  = NULL,
    @MaxHourlyRate      DECIMAL(10,2) = NULL,
    @MinRating          DECIMAL(3,2)  = NULL,
    @RequireAllSkills   BIT           = 0
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @ReqSkills TABLE (SkillID INT PRIMARY KEY);

    IF @SkillIDsCsv IS NOT NULL AND LEN(LTRIM(RTRIM(@SkillIDsCsv))) > 0
    BEGIN
        INSERT INTO @ReqSkills (SkillID)
        SELECT DISTINCT TRY_CAST(LTRIM(RTRIM(value)) AS INT)
        FROM STRING_SPLIT(@SkillIDsCsv, N',')
        WHERE TRY_CAST(LTRIM(RTRIM(value)) AS INT) IS NOT NULL;
    END

    DECLARE @ReqCount INT = (SELECT COUNT(*) FROM @ReqSkills);

    SELECT  v.*,
            ISNULL(m.MatchedCount, 0) AS MatchedSkillCount,
            @ReqCount                 AS RequestedSkillCount,
            CASE WHEN @ReqCount = 0 THEN 100.0
                 ELSE CAST(100.0 * ISNULL(m.MatchedCount, 0) / @ReqCount AS DECIMAL(5,1))
            END                       AS SkillMatchPercent
    FROM dbo.vw_FreelancerProjectSummary v
    LEFT JOIN (
        SELECT fs.FreelancerID, COUNT(*) AS MatchedCount
        FROM dbo.FreelancerSkill fs
        JOIN @ReqSkills rs ON rs.SkillID = fs.SkillID
        GROUP BY fs.FreelancerID
    ) m ON m.FreelancerID = v.FreelancerID
    WHERE v.AccountStatus = N'Active'
      AND (@ReqCount = 0 OR (@RequireAllSkills = 0 AND ISNULL(m.MatchedCount, 0) > 0)
                         OR (@RequireAllSkills = 1 AND ISNULL(m.MatchedCount, 0) = @ReqCount))
      AND (@CategoryID IS NULL OR EXISTS (
            SELECT 1 FROM dbo.FreelancerSkill fs2
            JOIN dbo.AISkill s2 ON s2.SkillID = fs2.SkillID
            WHERE fs2.FreelancerID = v.FreelancerID AND s2.CategoryID = @CategoryID))
      AND (@AvailabilityStatus IS NULL OR v.AvailabilityStatus = @AvailabilityStatus)
      AND (@MaxHourlyRate IS NULL OR v.HourlyRate <= @MaxHourlyRate)
      AND (@MinRating IS NULL OR v.AvgRating >= @MinRating)
      AND (@Search IS NULL OR LEN(LTRIM(RTRIM(@Search))) = 0
           OR v.FreelancerName    LIKE N'%' + @Search + N'%'
           OR v.ProfessionalTitle LIKE N'%' + @Search + N'%'
           OR ISNULL(v.Bio, N'')  LIKE N'%' + @Search + N'%'
           OR ISNULL(v.SkillList, N'') LIKE N'%' + @Search + N'%')
    ORDER BY
        CASE WHEN @ReqCount > 0 THEN ISNULL(m.MatchedCount, 0) ELSE 0 END DESC,
        v.IsVerified DESC,
        v.AvgRating DESC,
        v.CompletedProjects DESC;
END;
GO

-- ---------------------------------------------------------------------------
-- SP 11: sp_ResolveComplaint
-- Lets administrative staff triage, assign, resolve, or dismiss disputes.
-- ---------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.sp_ResolveComplaint
    @ComplaintID     INT,
    @StaffID         INT,
    @ComplaintStatus NVARCHAR(20),
    @Resolution      NVARCHAR(1000) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRAN;

        IF NOT EXISTS (SELECT 1 FROM dbo.Complaint WHERE ComplaintID = @ComplaintID)
            THROW 50160, N'Complaint not found.', 1;

        UPDATE dbo.Complaint
        SET    AssignedStaffID = @StaffID,
               ComplaintStatus = @ComplaintStatus,
               Resolution      = ISNULL(@Resolution, Resolution),
               ResolvedAt      = CASE WHEN @ComplaintStatus IN (N'Resolved', N'Dismissed') THEN ISNULL(ResolvedAt, SYSDATETIME()) ELSE NULL END
        WHERE  ComplaintID = @ComplaintID;

        COMMIT TRAN;

        SELECT * FROM dbo.Complaint WHERE ComplaintID = @ComplaintID;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRAN;
        THROW;
    END CATCH
END;
GO

-- ---------------------------------------------------------------------------
-- SP 12: sp_GeneratePlatformDashboardReport
-- Executive / Manager multi-resultset analytics report.
-- ---------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.sp_GeneratePlatformDashboardReport
AS
BEGIN
    SET NOCOUNT ON;

    -- Result Set 1: High-level Platform KPIs
    SELECT
        (SELECT COUNT(*) FROM dbo.Freelancer f JOIN dbo.PlatformUser u ON u.UserID = f.UserID WHERE u.AccountStatus = N'Active') AS ActiveFreelancers,
        (SELECT COUNT(*) FROM dbo.Client c     JOIN dbo.PlatformUser u ON u.UserID = c.UserID WHERE u.AccountStatus = N'Active') AS ActiveClients,
        (SELECT COUNT(*) FROM dbo.AIService WHERE IsActive = 1)                                                                  AS ActiveServices,
        (SELECT COUNT(*) FROM dbo.Project)                                                                                       AS TotalProjects,
        (SELECT COUNT(*) FROM dbo.Project WHERE ProjectStatus = N'Open')                                                         AS OpenProjects,
        (SELECT COUNT(*) FROM dbo.Project WHERE ProjectStatus = N'In Progress')                                                  AS InProgressProjects,
        (SELECT COUNT(*) FROM dbo.Project WHERE ProjectStatus = N'Completed')                                                    AS CompletedProjects,
        (SELECT COUNT(*) FROM dbo.Proposal)                                                                                      AS TotalProposals,
        ISNULL((SELECT SUM(Amount)      FROM dbo.Payment WHERE PaymentStatus = N'Completed'), 0)                                 AS GrossPaymentVolume,
        ISNULL((SELECT SUM(PlatformFee) FROM dbo.Payment WHERE PaymentStatus = N'Completed'), 0)                                 AS TotalPlatformRevenue,
        ISNULL((SELECT SUM(OutstandingAmount) FROM dbo.ProjectAssignment WHERE AssignmentStatus <> N'Terminated'), 0)            AS TotalOutstanding,
        ISNULL((SELECT CAST(AVG(CAST(Rating AS DECIMAL(4,2))) AS DECIMAL(3,2)) FROM dbo.Review), 0)                              AS AvgPlatformRating,
        (SELECT COUNT(*) FROM dbo.Complaint WHERE ComplaintStatus IN (N'Open', N'Under Review'))                                 AS OpenComplaints;

    -- Result Set 2: Domain / AI Category Performance Breakdown
    SELECT  cat.CategoryID,
            cat.CategoryName,
            ISNULL(pj.ProjectCount, 0)       AS ProjectCount,
            ISNULL(pj.OpenCount, 0)          AS OpenCount,
            ISNULL(pj.CompletedCount, 0)     AS CompletedCount,
            ISNULL(sv.ServiceCount, 0)       AS ServiceCount,
            ISNULL(sk.SkillCount, 0)         AS SkillCount,
            ISNULL(rev.GrossVolume, 0)       AS GrossVolume,
            ISNULL(rev.PlatformRevenue, 0)   AS PlatformRevenue
    FROM dbo.AICategory cat
    LEFT JOIN (SELECT CategoryID, COUNT(*) AS ProjectCount,
                      SUM(CASE WHEN ProjectStatus = N'Open' THEN 1 ELSE 0 END) AS OpenCount,
                      SUM(CASE WHEN ProjectStatus = N'Completed' THEN 1 ELSE 0 END) AS CompletedCount
               FROM dbo.Project GROUP BY CategoryID) pj ON pj.CategoryID = cat.CategoryID
    LEFT JOIN (SELECT CategoryID, COUNT(*) AS ServiceCount FROM dbo.AIService WHERE IsActive = 1 GROUP BY CategoryID) sv ON sv.CategoryID = cat.CategoryID
    LEFT JOIN (SELECT CategoryID, COUNT(*) AS SkillCount   FROM dbo.AISkill   WHERE IsActive = 1 GROUP BY CategoryID) sk ON sk.CategoryID = cat.CategoryID
    LEFT JOIN (SELECT prj.CategoryID, SUM(py.Amount) AS GrossVolume, SUM(py.PlatformFee) AS PlatformRevenue
               FROM dbo.Payment py
               JOIN dbo.ProjectAssignment a ON a.AssignmentID = py.AssignmentID
               JOIN dbo.Proposal p          ON p.ProposalID = a.ProposalID
               JOIN dbo.Project prj         ON prj.ProjectID = p.ProjectID
               WHERE py.PaymentStatus = N'Completed'
               GROUP BY prj.CategoryID) rev ON rev.CategoryID = cat.CategoryID
    ORDER BY GrossVolume DESC, ProjectCount DESC;

    -- Result Set 3: Monthly Revenue & Volume Trends
    SELECT * FROM dbo.vw_MonthlyRevenue ORDER BY PaymentYear, PaymentMonth;

    -- Result Set 4: Top Freelancers by Earnings & Rating
    SELECT TOP (8)
            FreelancerID, FreelancerName, ProfessionalTitle, Country, IsVerified,
            CompletedProjects, ActiveProjects, GrossEarnings, NetEarnings, AvgRating, ReviewCount, ActiveServices
    FROM dbo.vw_FreelancerProjectSummary
    ORDER BY GrossEarnings DESC, AvgRating DESC;

    -- Result Set 5: Top Clients by Spend
    SELECT TOP (8)
            ClientID, ClientName, ClientType, Industry, Country,
            TotalProjects, CompletedProjects, TotalSpent, OutstandingBalance, AvgRatingReceived
    FROM dbo.vw_ClientProjectSummary
    ORDER BY TotalSpent DESC, TotalProjects DESC;
END;
GO

-- ---------------------------------------------------------------------------
-- SP 13: sp_GenerateRevenueReport
-- Detailed payment & platform commission report filterable by date & category.
-- ---------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.sp_GenerateRevenueReport
    @StartDate  DATE = NULL,
    @EndDate    DATE = NULL,
    @CategoryID INT  = NULL
AS
BEGIN
    SET NOCOUNT ON;

    -- Result Set 1: Summary totals
    SELECT  COUNT(*)                                                                  AS TransactionCount,
            ISNULL(SUM(CASE WHEN py.PaymentStatus = N'Completed' THEN py.Amount END), 0)           AS GrossVolume,
            ISNULL(SUM(CASE WHEN py.PaymentStatus = N'Completed' THEN py.PlatformFee END), 0)      AS PlatformRevenue,
            ISNULL(SUM(CASE WHEN py.PaymentStatus = N'Completed' THEN py.FreelancerPayout END), 0) AS FreelancerPayouts,
            ISNULL(SUM(CASE WHEN py.PaymentStatus = N'Pending'   THEN py.Amount END), 0)           AS PendingVolume,
            ISNULL(SUM(CASE WHEN py.PaymentStatus = N'Refunded'  THEN py.Amount END), 0)           AS RefundedVolume
    FROM dbo.Payment py
    JOIN dbo.ProjectAssignment a ON a.AssignmentID = py.AssignmentID
    JOIN dbo.Proposal p          ON p.ProposalID = a.ProposalID
    JOIN dbo.Project pj          ON pj.ProjectID = p.ProjectID
    WHERE (@StartDate  IS NULL OR CAST(py.PaymentDate AS DATE) >= @StartDate)
      AND (@EndDate    IS NULL OR CAST(py.PaymentDate AS DATE) <= @EndDate)
      AND (@CategoryID IS NULL OR pj.CategoryID = @CategoryID);

    -- Result Set 2: Itemised payment ledger
    SELECT  py.PaymentID,
            py.TransactionRef,
            py.PaymentDate,
            py.Amount,
            py.PlatformFee,
            py.FreelancerPayout,
            py.PaymentMethod,
            py.PaymentStatus,
            py.Notes,
            pj.ProjectID,
            pj.Title                          AS ProjectTitle,
            cat.CategoryName,
            c.DisplayName                     AS ClientName,
            f.FirstName + N' ' + f.LastName   AS FreelancerName,
            a.AssignmentID,
            a.PaymentStatus                   AS AssignmentPaymentStatus
    FROM dbo.Payment py
    JOIN dbo.ProjectAssignment a ON a.AssignmentID = py.AssignmentID
    JOIN dbo.Proposal p          ON p.ProposalID = a.ProposalID
    JOIN dbo.Project pj          ON pj.ProjectID = p.ProjectID
    JOIN dbo.AICategory cat      ON cat.CategoryID = pj.CategoryID
    JOIN dbo.Client c            ON c.ClientID = pj.ClientID
    JOIN dbo.Freelancer f        ON f.FreelancerID = p.FreelancerID
    WHERE (@StartDate  IS NULL OR CAST(py.PaymentDate AS DATE) >= @StartDate)
      AND (@EndDate    IS NULL OR CAST(py.PaymentDate AS DATE) <= @EndDate)
      AND (@CategoryID IS NULL OR pj.CategoryID = @CategoryID)
    ORDER BY py.PaymentDate DESC;
END;
GO

-- ---------------------------------------------------------------------------
-- SP 14: sp_GenerateProjectReport
-- Filtered report of projects, proposals, assignment progress & financials.
-- ---------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.sp_GenerateProjectReport
    @ProjectStatus NVARCHAR(20) = NULL,
    @CategoryID    INT          = NULL,
    @ClientID      INT          = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SELECT  b.ProjectID,
            b.Title,
            b.CategoryName,
            b.ClientName,
            b.BudgetType,
            b.BudgetMin,
            b.BudgetMax,
            b.ExperienceLevel,
            b.ProjectStatus,
            b.PostedAt,
            b.Deadline,
            b.ProposalCount,
            b.AvgBid,
            b.RequiredSkills,
            b.AssignedFreelancerName,
            ISNULL(ps.AgreedAmount, 0)       AS AgreedAmount,
            ISNULL(ps.AmountPaid, 0)         AS AmountPaid,
            ISNULL(ps.OutstandingAmount, 0)  AS OutstandingAmount,
            ISNULL(ps.PaymentStatus, N'N/A') AS PaymentStatus,
            ISNULL(ps.ProgressPercent, 0)    AS ProgressPercent
    FROM dbo.vw_ProjectBoard b
    LEFT JOIN dbo.vw_ProjectPaymentSummary ps ON ps.AssignmentID = b.AssignmentID
    WHERE (@ProjectStatus IS NULL OR b.ProjectStatus = @ProjectStatus)
      AND (@CategoryID    IS NULL OR b.CategoryID = @CategoryID)
      AND (@ClientID      IS NULL OR b.ClientID = @ClientID)
    ORDER BY b.PostedAt DESC;
END;
GO

-- ---------------------------------------------------------------------------
-- SP 15: sp_OrderAIService
-- Direct checkout / purchase of a productised AI Service by a Client.
-- Atomically creates the scoped Project, ProjectRequirement, accepted Proposal,
-- and ProjectAssignment (firing trg_Assignment_AfterInsert -> 'In Progress'),
-- plus an optional immediate Payment (firing trg_Payment_SyncAssignmentBalance).
-- ---------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE dbo.sp_OrderAIService
    @ClientID       INT,
    @ServiceID      INT,
    @OrderNotes     NVARCHAR(1000) = NULL,
    @PayNow         BIT            = 1,
    @PaymentMethod  NVARCHAR(20)   = N'Stripe'
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    BEGIN TRY
        BEGIN TRAN;

        -- Validate active client
        IF NOT EXISTS (SELECT 1 FROM dbo.Client c JOIN dbo.PlatformUser u ON u.UserID = c.UserID
                       WHERE c.ClientID = @ClientID AND u.AccountStatus = N'Active')
            THROW 50170, N'Client account not found or inactive.', 1;

        -- Load service + active freelancer details
        DECLARE @FreelancerID INT, @CategoryID INT, @Title NVARCHAR(150), @Desc NVARCHAR(1000),
                @PricingModel NVARCHAR(10), @BasePrice DECIMAL(12,2), @DeliveryDays SMALLINT;

        SELECT  @FreelancerID = s.FreelancerID,
                @CategoryID   = s.CategoryID,
                @Title        = s.ServiceTitle,
                @Desc         = s.Description,
                @PricingModel = s.PricingModel,
                @BasePrice    = s.BasePrice,
                @DeliveryDays = s.DeliveryDays
        FROM dbo.AIService s
        JOIN dbo.Freelancer f   ON f.FreelancerID = s.FreelancerID
        JOIN dbo.PlatformUser u ON u.UserID = f.UserID
        WHERE s.ServiceID = @ServiceID AND s.IsActive = 1 AND u.AccountStatus = N'Active';

        IF @FreelancerID IS NULL
            THROW 50171, N'Selected AI service is not available or inactive.', 1;

        DECLARE @StartDate DATE = CAST(SYSDATETIME() AS DATE);
        DECLARE @DueDate   DATE = DATEADD(DAY, @DeliveryDays, @StartDate);
        DECLARE @FullDesc  NVARCHAR(2000) = LEFT(
            N'[Direct Service Order #' + CAST(@ServiceID AS NVARCHAR(10)) + N'] ' + @Desc
            + CASE WHEN NULLIF(LTRIM(RTRIM(@OrderNotes)), N'') IS NOT NULL
                   THEN N' | Client Notes: ' + LTRIM(RTRIM(@OrderNotes))
                   ELSE N'' END,
            2000);

        -- 1. Create scoped Project
        DECLARE @ProjectID INT;
        INSERT INTO dbo.Project (ClientID, CategoryID, Title, Description, BudgetType, BudgetMin, BudgetMax, ExperienceLevel, Deadline)
        VALUES (@ClientID, @CategoryID, @Title, @FullDesc, @PricingModel, @BasePrice, @BasePrice, N'Expert', @DueDate);
        SET @ProjectID = SCOPE_IDENTITY();

        -- 2. Attach structured deliverable requirement
        INSERT INTO dbo.ProjectRequirement (ProjectID, RequirementType, Description, Priority, IsMandatory)
        VALUES (@ProjectID, N'Deliverable',
                LEFT(N'Deliver service package "' + @Title + N'" within ' + CAST(@DeliveryDays AS NVARCHAR(10)) + N' days.'
                     + CASE WHEN NULLIF(LTRIM(RTRIM(@OrderNotes)), N'') IS NOT NULL
                            THEN N' Notes: ' + LTRIM(RTRIM(@OrderNotes)) ELSE N'' END, 500),
                N'High', 1);

        -- 3. Create matching Proposal for the service provider
        DECLARE @ProposalID INT;
        INSERT INTO dbo.Proposal (ProjectID, FreelancerID, CoverLetter, BidAmount, EstimatedDays)
        VALUES (@ProjectID, @FreelancerID,
                N'Direct AI Service package order accepted automatically at listed service rate.',
                @BasePrice, @DeliveryDays);
        SET @ProposalID = SCOPE_IDENTITY();

        -- 4. Create ProjectAssignment (fires trg_Assignment_AfterInsert -> Project='In Progress', Proposal='Accepted')
        DECLARE @AssignmentID INT;
        INSERT INTO dbo.ProjectAssignment (ProposalID, AgreedAmount, StartDate, DueDate)
        VALUES (@ProposalID, @BasePrice, @StartDate, @DueDate);
        SET @AssignmentID = SCOPE_IDENTITY();

        -- 5. Optional immediate full payment (fires trg_Payment_SyncAssignmentBalance -> 'Fully Paid' + UDF fee)
        DECLARE @TxnRef NVARCHAR(50) = NULL;
        IF @PayNow = 1
        BEGIN
            SET @TxnRef = N'SVC-' + CONVERT(NVARCHAR(8), SYSDATETIME(), 112) + N'-' + UPPER(LEFT(CONVERT(NVARCHAR(36), NEWID()), 8));
            INSERT INTO dbo.Payment (AssignmentID, Amount, PaymentMethod, TransactionRef, PaymentStatus, Notes)
            VALUES (@AssignmentID, @BasePrice, ISNULL(@PaymentMethod, N'Stripe'), @TxnRef, N'Completed',
                    N'Upfront purchase of AI Service #' + CAST(@ServiceID AS NVARCHAR(10)));
        END

        COMMIT TRAN;

        SELECT v.*, @TxnRef AS TransactionRef
        FROM dbo.vw_ProjectPaymentSummary v
        WHERE v.AssignmentID = @AssignmentID;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRAN;
        THROW;
    END CATCH
END;
GO

/* ============================================================================
   SECTION 7 - SAMPLE DATA (DML)
   All seeded user accounts share the demo password:  Password@123
   Triggers remain ENABLED during seeding so every workflow is proven live.
   ============================================================================ */

-- ---------------------------------------------------------------------------
-- 7.1 Platform Settings (read dynamically by fn_CalculatePlatformFee)
-- ---------------------------------------------------------------------------
INSERT INTO dbo.PlatformSetting (SettingKey, SettingValue, Description) VALUES
(N'PLATFORM_NAME',        N'Promptly',   N'Public marketplace brand name'),
(N'PLATFORM_FEE_PERCENT', N'10',         N'Standard commission percentage for payments below threshold'),
(N'DISCOUNT_FEE_PERCENT', N'7',          N'Reduced commission percentage for high-value milestone payments'),
(N'DISCOUNT_THRESHOLD',   N'5000',       N'USD amount at or above which the discounted commission applies'),
(N'ESCROW_HOLD_DAYS',     N'5',          N'Standard payout clearance period after milestone approval'),
(N'SUPPORT_EMAIL',        N'support@promptly.ai', N'Primary administrative support email');
GO

-- ---------------------------------------------------------------------------
-- 7.2 AI Categories (10 records)
-- ---------------------------------------------------------------------------
INSERT INTO dbo.AICategory (CategoryName, Description, IconKey) VALUES
(N'Generative AI',               N'LLM applications, RAG pipelines, AI agents, fine-tuning, and multimodal generation.',    N'sparkles'),
(N'Machine Learning',            N'Predictive modelling, tabular classification, forecasting, and recommendation engines.',  N'cpu'),
(N'Natural Language Processing', N'Text extraction, entity recognition, sentiment analysis, and multilingual search.',       N'message'),
(N'Computer Vision',             N'Object detection, image segmentation, OCR, medical imaging, and video analytics.',      N'eye'),
(N'Deep Learning',               N'Custom neural architectures, PyTorch/TensorFlow research, and transformer training.',   N'layers'),
(N'Data Analytics',              N'BI dashboards, statistical modelling, ETL pipelines, and executive decision support.',  N'chart'),
(N'MLOps & AI Infrastructure',   N'Model serving, GPU orchestration, evaluation harnesses, and CI/CD for ML systems.',     N'server'),
(N'Speech & Audio AI',           N'Automatic speech recognition, voice cloning, diarization, and real-time voice agents.', N'mic'),
(N'Reinforcement Learning',      N'Autonomous control policies, simulation environments, and dynamic optimization.',       N'compass'),
(N'AI Strategy & Governance',    N'AI readiness audits, EU AI Act compliance, red-teaming, and safety frameworks.',        N'shield');
GO

-- ---------------------------------------------------------------------------
-- 7.3 AI Skills (24 records across categories)
-- ---------------------------------------------------------------------------
INSERT INTO dbo.AISkill (SkillName, CategoryID, Description) VALUES
(N'LLM Fine-Tuning (LoRA/PEFT)', 1, N'Parameter-efficient fine-tuning of open-weight LLMs on domain corpora.'),
(N'RAG Architecture',            1, N'Retrieval-Augmented Generation with hybrid vector/BM25 search and reranking.'),
(N'AI Agents & LangGraph',       1, N'Tool-calling autonomous multi-agent workflows with state persistence.'),
(N'Prompt Engineering & Evals',  1, N'Systematic prompt optimization and automated LLM evaluation benchmarks.'),
(N'Scikit-Learn',                2, N'Classical supervised and unsupervised ML pipelines in Python.'),
(N'XGBoost & LightGBM',          2, N'Gradient boosted decision trees for high-accuracy tabular prediction.'),
(N'Time-Series Forecasting',     2, N'Demand, financial, and telemetry forecasting using Prophet and neural models.'),
(N'Recommendation Systems',      2, N'Collaborative filtering, two-tower retrieval, and ranking engines.'),
(N'Hugging Face Transformers',   3, N'Training and deploying encoder/decoder transformer models.'),
(N'spaCy & Named Entity Recog.', 3, N'Production NLP extraction, tokenization, and custom NER pipelines.'),
(N'Semantic Search & Embeddings',3, N'Dense vector indexing with Pinecone, Qdrant, pgvector, or FAISS.'),
(N'OpenCV & Image Processing',   4, N'Classical and hybrid computer vision preprocessing and geometry.'),
(N'YOLO Object Detection',       4, N'Real-time object detection and tracking on edge or cloud GPUs.'),
(N'Document OCR & Vision LLMs',  4, N'Extracting structured tables and forms from scanned PDFs and receipts.'),
(N'PyTorch',                     5, N'End-to-end deep neural network authoring, distributed DDP/FSDP training.'),
(N'TensorFlow & Keras',          5, N'Production deep learning training and TFLite/ONNX deployment.'),
(N'SQL & Data Warehousing',      6, N'Analytical SQL, star schemas, Snowflake, BigQuery, and SQL Server.'),
(N'Power BI & Tableau',          6, N'Interactive executive dashboards and self-service analytics.'),
(N'Apache Spark & PySpark',      6, N'Large-scale distributed feature engineering and batch ETL.'),
(N'Kubernetes & vLLM Serving',   7, N'High-throughput GPU model serving, autoscaling, and latency tuning.'),
(N'MLflow & Weights & Biases',   7, N'Experiment tracking, model registry, and drift monitoring.'),
(N'Whisper & Voice Agents',      8, N'Low-latency ASR, TTS, and real-time telephony AI assistants.'),
(N'Ray RLlib & Simulation',      9, N'Distributed reinforcement learning policy training and gym environments.'),
(N'AI Safety & Red-Teaming',    10, N'Guardrails, PII redaction, bias audits, and adversarial robustness.');
GO

-- ---------------------------------------------------------------------------
-- 7.4 Platform Users (26 accounts: 12 Freelancers, 10 Clients, 4 Staff)
--     All accounts use password: Password@123
-- ---------------------------------------------------------------------------
DECLARE @DemoPwd NVARCHAR(128) = N'Password@123';

-- Freelancers (UserID 1..12)
INSERT INTO dbo.PlatformUser (Email, PasswordHash, PasswordSalt, UserRole, PhoneNumber, CreatedAt) VALUES
(N'maya.patel@neuralhire.ai',      dbo.fn_HashPassword(@DemoPwd, N'SALT-F01'), N'SALT-F01', N'Freelancer', N'+44-7700-900101', '2026-01-12 09:15:00'),
(N'liam.oconnor@neuralhire.ai',    dbo.fn_HashPassword(@DemoPwd, N'SALT-F02'), N'SALT-F02', N'Freelancer', N'+1-415-555-0102', '2026-01-19 11:30:00'),
(N'kavindi.perera@neuralhire.ai',  dbo.fn_HashPassword(@DemoPwd, N'SALT-F03'), N'SALT-F03', N'Freelancer', N'+94-77-555-0103', '2026-02-02 08:40:00'),
(N'kenji.takahashi@neuralhire.ai', dbo.fn_HashPassword(@DemoPwd, N'SALT-F04'), N'SALT-F04', N'Freelancer', N'+81-90-5555-0104','2026-02-11 14:20:00'),
(N'sofia.mendes@neuralhire.ai',    dbo.fn_HashPassword(@DemoPwd, N'SALT-F05'), N'SALT-F05', N'Freelancer', N'+351-91-555-0105','2026-02-20 10:05:00'),
(N'omar.farooq@neuralhire.ai',     dbo.fn_HashPassword(@DemoPwd, N'SALT-F06'), N'SALT-F06', N'Freelancer', N'+971-50-555-0106','2026-03-01 16:45:00'),
(N'elena.rossi@neuralhire.ai',     dbo.fn_HashPassword(@DemoPwd, N'SALT-F07'), N'SALT-F07', N'Freelancer', N'+39-333-555-0107','2026-03-10 12:10:00'),
(N'daniel.kim@neuralhire.ai',      dbo.fn_HashPassword(@DemoPwd, N'SALT-F08'), N'SALT-F08', N'Freelancer', N'+82-10-5555-0108','2026-03-18 09:50:00'),
(N'amara.okafor@neuralhire.ai',    dbo.fn_HashPassword(@DemoPwd, N'SALT-F09'), N'SALT-F09', N'Freelancer', N'+44-7700-900109', '2026-04-04 15:00:00'),
(N'lucas.schmidt@neuralhire.ai',   dbo.fn_HashPassword(@DemoPwd, N'SALT-F10'), N'SALT-F10', N'Freelancer', N'+49-170-555-0110','2026-04-15 11:25:00'),
(N'priya.nair@neuralhire.ai',      dbo.fn_HashPassword(@DemoPwd, N'SALT-F11'), N'SALT-F11', N'Freelancer', N'+65-9123-0111',   '2026-05-01 07:45:00'),
(N'ethan.brooks@neuralhire.ai',    dbo.fn_HashPassword(@DemoPwd, N'SALT-F12'), N'SALT-F12', N'Freelancer', N'+1-646-555-0112', '2026-05-14 13:30:00');

-- Clients / Organizations (UserID 13..22)
INSERT INTO dbo.PlatformUser (Email, PasswordHash, PasswordSalt, UserRole, PhoneNumber, CreatedAt) VALUES
(N'cto@finpulse.io',            dbo.fn_HashPassword(@DemoPwd, N'SALT-C01'), N'SALT-C01', N'Client', N'+44-20-7946-0201', '2026-01-25 10:00:00'),
(N'ai-ops@medisight.health',    dbo.fn_HashPassword(@DemoPwd, N'SALT-C02'), N'SALT-C02', N'Client', N'+1-617-555-0202',  '2026-02-05 14:10:00'),
(N'vp.data@cartflow.com',       dbo.fn_HashPassword(@DemoPwd, N'SALT-C03'), N'SALT-C03', N'Client', N'+1-206-555-0203',  '2026-02-18 09:30:00'),
(N'product@lexbridge.legal',    dbo.fn_HashPassword(@DemoPwd, N'SALT-C04'), N'SALT-C04', N'Client', N'+44-20-7946-0204', '2026-03-03 11:15:00'),
(N'eng@freightnova.logistics',  dbo.fn_HashPassword(@DemoPwd, N'SALT-C05'), N'SALT-C05', N'Client', N'+31-20-555-0205',  '2026-03-14 16:00:00'),
(N'founder@luminaed.io',        dbo.fn_HashPassword(@DemoPwd, N'SALT-C06'), N'SALT-C06', N'Client', N'+94-11-555-0206',  '2026-04-01 08:20:00'),
(N'head.ai@verdantharvest.ag',  dbo.fn_HashPassword(@DemoPwd, N'SALT-C07'), N'SALT-C07', N'Client', N'+61-2-5550-0207',  '2026-04-18 12:40:00'),
(N'director@voxstream.media',   dbo.fn_HashPassword(@DemoPwd, N'SALT-C08'), N'SALT-C08', N'Client', N'+1-310-555-0208',  '2026-05-06 15:10:00'),
(N'research@quantumlattice.org',dbo.fn_HashPassword(@DemoPwd, N'SALT-C09'), N'SALT-C09', N'Client', N'+41-44-555-0209',  '2026-05-22 10:50:00'),
(N'nina.alvarez@soloventures.co',dbo.fn_HashPassword(@DemoPwd,N'SALT-C10'), N'SALT-C10', N'Client', N'+34-91-555-0210',  '2026-06-02 17:05:00');

-- Administrative Staff & Managers (UserID 23..26)
INSERT INTO dbo.PlatformUser (Email, PasswordHash, PasswordSalt, UserRole, PhoneNumber, CreatedAt) VALUES
(N'admin@neuralhire.ai',        dbo.fn_HashPassword(@DemoPwd, N'SALT-S01'), N'SALT-S01', N'Admin',   N'+44-20-7946-0901', '2026-01-01 08:00:00'),
(N'ops.admin@neuralhire.ai',    dbo.fn_HashPassword(@DemoPwd, N'SALT-S02'), N'SALT-S02', N'Admin',   N'+94-11-555-0902',  '2026-01-05 08:00:00'),
(N'manager@neuralhire.ai',      dbo.fn_HashPassword(@DemoPwd, N'SALT-S03'), N'SALT-S03', N'Manager', N'+44-20-7946-0903', '2026-01-01 08:00:00'),
(N'vp.analytics@neuralhire.ai', dbo.fn_HashPassword(@DemoPwd, N'SALT-S04'), N'SALT-S04', N'Manager', N'+1-415-555-0904',  '2026-01-10 08:00:00');
GO

-- ---------------------------------------------------------------------------
-- 7.5 Freelancer Profiles (12 records with profile pictures)
-- ---------------------------------------------------------------------------
INSERT INTO dbo.Freelancer (UserID, FirstName, LastName, ProfessionalTitle, Bio, HourlyRate, ExperienceYears, Country, AvailabilityStatus, PortfolioURL, AvatarURL, IsVerified) VALUES
(1,  N'Maya',    N'Patel',     N'Principal Generative AI & RAG Architect',      N'Ex-DeepMind applied AI engineer building low-hallucination enterprise RAG systems, LangGraph agents, and automated eval suites.',         145.00, 8,  N'United Kingdom', N'Available', N'https://github.com/mayapatel-ai',      N'https://randomuser.me/api/portraits/women/44.jpg', 1),
(2,  N'Liam',    N'O''Connor', N'Senior Machine Learning Engineer',             N'Specializes in fraud detection, churn prediction, and real-time recommendation engines using XGBoost, PyTorch, and Spark.',                130.00, 7,  N'United States',  N'Available', N'https://github.com/liam-ml',           N'https://randomuser.me/api/portraits/men/32.jpg',   1),
(3,  N'Kavindi', N'Perera',    N'NLP & Document Intelligence Specialist',       N'Builds multilingual NER pipelines, contract review assistants, and hybrid vector search engines with Hugging Face and spaCy.',              95.00, 5,  N'Sri Lanka',      N'Available', N'https://github.com/kavindi-nlp',       N'https://randomuser.me/api/portraits/women/68.jpg', 1),
(4,  N'Kenji',   N'Takahashi', N'Computer Vision & Edge AI Engineer',           N'Delivers real-time YOLO inspection pipelines, medical imaging segmentation, and TensorRT edge deployments for manufacturing.',            140.00, 9,  N'Japan',          N'Busy',      N'https://github.com/kenji-vision',      N'https://randomuser.me/api/portraits/men/46.jpg',   1),
(5,  N'Sofia',   N'Mendes',    N'Lead Data Scientist & Analytics Consultant',   N'Transforms messy enterprise warehouses into executive Power BI dashboards, causal uplift models, and accurate demand forecasts.',          105.00, 6,  N'Portugal',       N'Available', N'https://github.com/sofiamendes-data',  N'https://randomuser.me/api/portraits/women/65.jpg', 1),
(6,  N'Omar',    N'Farooq',    N'MLOps & GPU Infrastructure Architect',         N'Architects high-throughput vLLM clusters on Kubernetes, MLflow registries, and sub-200ms model serving pipelines.',                        155.00, 8,  N'UAE',            N'Available', N'https://github.com/omar-mlops',        N'https://randomuser.me/api/portraits/men/22.jpg',   1),
(7,  N'Elena',   N'Rossi',     N'Deep Learning Researcher & Fine-Tuning Lead',  N'PhD in Machine Learning focusing on LoRA/QLoRA fine-tuning, vision-language models, and custom PyTorch training loops.',                  165.00, 10, N'Italy',          N'Busy',      N'https://github.com/elenarossi-dl',     N'https://randomuser.me/api/portraits/women/33.jpg', 1),
(8,  N'Daniel',  N'Kim',       N'Speech & Real-Time Voice AI Engineer',         N'Creates low-latency conversational voice agents, Whisper transcription workflows, and multilingual call-center QA automation.',           120.00, 6,  N'South Korea',    N'Available', N'https://github.com/danielkim-voice',   N'https://randomuser.me/api/portraits/men/64.jpg',   1),
(9,  N'Amara',   N'Okafor',    N'AI Governance, Red-Teaming & Safety Lead',     N'Helps regulated enterprises ship compliant AI systems with automated PII guardrails, bias audits, and adversarial testing.',              150.00, 7,  N'United Kingdom', N'Available', N'https://github.com/amara-aisafety',    N'https://randomuser.me/api/portraits/women/79.jpg', 1),
(10, N'Lucas',   N'Schmidt',   N'Reinforcement Learning & Optimization Expert', N'Applies Ray RLlib and simulation-based optimization to warehouse routing, dynamic pricing, and robotics control policies.',               160.00, 8,  N'Germany',        N'Available', N'https://github.com/lucasschmidt-rl',   N'https://randomuser.me/api/portraits/men/52.jpg',   1),
(11, N'Priya',   N'Nair',      N'Applied GenAI & Full-Stack AI Engineer',       N'Rapidly ships production AI copilots, structured extraction APIs, and semantic search portals for high-growth SaaS teams.',               110.00, 4,  N'Singapore',      N'Available', N'https://github.com/priyanair-ai',      N'https://randomuser.me/api/portraits/women/26.jpg', 1),
(12, N'Ethan',   N'Brooks',    N'Data Engineering & ML Pipeline Developer',     N'Builds resilient PySpark feature stores, SQL data marts, and automated forecasting workflows for retail and FinTech teams.',                88.00, 4,  N'United States',  N'Available', N'https://github.com/ethanbrooks-de',    N'https://randomuser.me/api/portraits/men/75.jpg',   0);
GO

-- ---------------------------------------------------------------------------
-- 7.6 Client / Organization Profiles (10 records with profile pictures)
-- ---------------------------------------------------------------------------
INSERT INTO dbo.Client (UserID, ClientType, DisplayName, ContactPerson, Industry, Country, CompanySize, Website, AvatarURL, Description) VALUES
(13, N'Organization', N'FinPulse Technologies',   N'Marcus Vance',    N'FinTech',            N'United Kingdom', N'51-200',  N'https://finpulse.io',          N'/avatars/client-1.svg', N'Real-time cross-border payments and AI fraud intelligence platform.'),
(14, N'Organization', N'MediSight Diagnostics',   N'Dr. Hannah Cole', N'HealthTech',         N'United States',  N'201-1000',N'https://medisight.health',     N'/avatars/client-2.svg', N'Clinical radiology and pathology decision-support software provider.'),
(15, N'Organization', N'CartFlow Commerce',       N'Devon Brooks',    N'E-Commerce',         N'United States',  N'51-200',  N'https://cartflow.com',         N'/avatars/client-3.svg', N'Headless retail platform powering 400+ direct-to-consumer brands.'),
(16, N'Organization', N'LexBridge Partners',      N'Claire Sterling', N'LegalTech',          N'United Kingdom', N'11-50',   N'https://lexbridge.legal',      N'/avatars/client-4.svg', N'Commercial contract intelligence and M&A due-diligence firm.'),
(17, N'Organization', N'FreightNova Logistics',   N'Hendrik Visser',  N'Supply Chain',       N'Netherlands',    N'201-1000',N'https://freightnova.logistics',N'/avatars/client-5.svg', N'European cold-chain and port logistics automation operator.'),
(18, N'Organization', N'LuminaEd Labs',           N'Nadeesha Silva',  N'EdTech',             N'Sri Lanka',      N'11-50',   N'https://luminaed.io',          N'/avatars/client-6.svg', N'Adaptive AI tutoring and automated assessment platform for universities.'),
(19, N'Organization', N'VerdantHarvest AgriTech', N'Lachlan Reid',    N'AgriTech',           N'Australia',      N'11-50',   N'https://verdantharvest.ag',    N'/avatars/client-7.svg', N'Drone imagery and precision crop-health analytics for commercial farms.'),
(20, N'Organization', N'VoxStream Media',         N'Rachel Chen',     N'Media & Broadcast',  N'United States',  N'51-200',  N'https://voxstream.media',      N'/avatars/client-8.svg', N'Podcast hosting, live captioning, and multilingual dubbing studio.'),
(21, N'Organization', N'QuantumLattice Research', N'Prof. Lukas Weber',N'Scientific Research',N'Switzerland',   N'51-200',  N'https://quantumlattice.org',   N'/avatars/client-9.svg', N'Applied materials and simulation research consortium.'),
(22, N'Individual',   N'Nina Alvarez Ventures',   N'Nina Alvarez',    N'SaaS Advisory',      N'Spain',          N'1',       N'https://soloventures.co',      N'https://randomuser.me/api/portraits/women/63.jpg', N'Independent AI product founder launching vertical B2B copilots.');
GO

-- ---------------------------------------------------------------------------
-- 7.7 Staff Profiles (4 records: 2 Admins, 2 Managers)
-- ---------------------------------------------------------------------------
INSERT INTO dbo.Staff (UserID, FullName, JobTitle, Department, HireDate) VALUES
(23, N'Thaveesha Bandara', N'Lead Platform Administrator',     N'Trust & Operations',   '2025-06-01'),
(24, N'Dilshan Fernando',  N'Marketplace Operations Officer',  N'Trust & Operations',   '2025-09-15'),
(25, N'Eleanor Vance',     N'Head of Marketplace Strategy',    N'Executive Leadership', '2025-05-01'),
(26, N'Rohan Jayasinghe',  N'Director of Revenue & Analytics', N'Business Intelligence','2025-07-10');
GO

-- ---------------------------------------------------------------------------
-- 7.8 Freelancer Skills (48 records - multiple skills per freelancer)
-- ---------------------------------------------------------------------------
INSERT INTO dbo.FreelancerSkill (FreelancerID, SkillID, ProficiencyLevel, YearsOfExperience) VALUES
-- Maya Patel (GenAI / RAG)
(1, 2, N'Expert', 5.0), (1, 3, N'Expert', 4.0), (1, 4, N'Expert', 5.5), (1, 11, N'Advanced', 4.5), (1, 15, N'Advanced', 6.0),
-- Liam O'Connor (ML)
(2, 5, N'Expert', 7.0), (2, 6, N'Expert', 6.5), (2, 7, N'Advanced', 5.0), (2, 8, N'Expert', 5.5), (2, 19, N'Advanced', 4.0),
-- Kavindi Perera (NLP)
(3, 9, N'Expert', 5.0), (3, 10, N'Expert', 5.0), (3, 11, N'Advanced', 3.5), (3, 14, N'Advanced', 3.0),
-- Kenji Takahashi (CV)
(4, 12, N'Expert', 9.0), (4, 13, N'Expert', 7.0), (4, 14, N'Advanced', 4.5), (4, 15, N'Expert', 8.0),
-- Sofia Mendes (Data Analytics)
(5, 17, N'Expert', 6.0), (5, 18, N'Expert', 6.0), (5, 7, N'Advanced', 4.5), (5, 5, N'Advanced', 4.0),
-- Omar Farooq (MLOps)
(6, 20, N'Expert', 6.0), (6, 21, N'Expert', 7.0), (6, 15, N'Advanced', 5.0), (6, 2, N'Intermediate', 2.5),
-- Elena Rossi (Deep Learning)
(7, 1, N'Expert', 4.5), (7, 15, N'Expert', 9.0), (7, 16, N'Expert', 8.0), (7, 9, N'Expert', 6.5),
-- Daniel Kim (Speech / Audio)
(8, 22, N'Expert', 5.0), (8, 3, N'Advanced', 3.0), (8, 15, N'Advanced', 5.5), (8, 9, N'Intermediate', 3.0),
-- Amara Okafor (AI Safety / Governance)
(9, 24, N'Expert', 6.0), (9, 4, N'Expert', 4.0), (9, 2, N'Advanced', 3.0), (9, 10, N'Intermediate', 3.5),
-- Lucas Schmidt (RL)
(10, 23, N'Expert', 7.0), (10, 15, N'Expert', 7.5), (10, 6, N'Advanced', 5.0), (10, 19, N'Intermediate', 3.0),
-- Priya Nair (Applied GenAI)
(11, 2, N'Advanced', 3.5), (11, 3, N'Advanced', 3.0), (11, 14, N'Advanced', 3.0), (11, 11, N'Advanced', 3.5),
-- Ethan Brooks (Data Eng / ML)
(12, 17, N'Advanced', 4.0), (12, 19, N'Advanced', 3.5), (12, 6, N'Intermediate', 2.5), (12, 18, N'Intermediate', 2.5);
GO

-- ---------------------------------------------------------------------------
-- 7.9 AI Services (16 records - multiple productised services per freelancer)
-- ---------------------------------------------------------------------------
INSERT INTO dbo.AIService (FreelancerID, CategoryID, ServiceTitle, Description, PricingModel, BasePrice, DeliveryDays) VALUES
(1,  1, N'Production Enterprise RAG Blueprint & Deployment',    N'End-to-end hybrid vector + BM25 RAG architecture with citation verification, latency tuning, and automated Golden-set evals.', N'Fixed',  4800.00, 14),
(1,  1, N'Multi-Agent LangGraph Workflow Engineering',        N'Design and ship stateful tool-calling AI agents with human-in-the-loop approvals, memory persistence, and observability.',        N'Fixed',  6500.00, 21),
(2,  2, N'Real-Time Fraud & Risk Scoring Model',              N'Feature engineering, XGBoost/LightGBM ensemble training, SHAP explainability, and FastAPI scoring service.',                      N'Fixed',  5400.00, 18),
(2,  2, N'Personalized E-Commerce Recommendation Engine',     N'Two-tower neural retrieval and ranking model built on clickstream and purchase history with A/B test telemetry.',               N'Fixed',  6200.00, 21),
(3,  3, N'Legal & Financial Document NER Extraction API',     N'Custom spaCy + Transformer pipeline extracting clauses, entities, and risk flags from PDFs at 96%+ F1 accuracy.',                 N'Fixed',  3600.00, 12),
(3,  3, N'Multilingual Semantic Search & Knowledge Graph',    N'Dense embedding pipeline with Qdrant/pgvector indexing and cross-lingual reranking for enterprise wikis.',                      N'Fixed',  4200.00, 15),
(4,  4, N'Real-Time YOLO Quality Inspection Pipeline',        N'Custom-trained YOLOv11 defect detection optimized with ONNX/TensorRT for factory camera feeds at 60 FPS.',                      N'Fixed',  7200.00, 25),
(4,  4, N'High-Accuracy Invoice & Lab Report Vision OCR',     N'Hybrid Vision-LLM + layout-aware OCR parser converting complex tables into validated JSON schemas.',                            N'Fixed',  3900.00, 14),
(5,  6, N'Executive Revenue & Churn Analytics Suite',         N'SQL data warehouse modeling paired with interactive Power BI dashboards and automated anomaly alerts.',                         N'Fixed',  3200.00, 10),
(5,  2, N'SKU-Level Demand & Inventory Forecasting',          N'Hierarchical time-series forecasting with seasonality, promo uplift, and confidence intervals.',                                  N'Fixed',  4500.00, 16),
(6,  7, N'High-Throughput vLLM GPU Cluster Setup',            N'Production Kubernetes deployment of open-weight LLMs with autoscaling, Prometheus metrics, and 60% cost reduction.',            N'Fixed',  5800.00, 14),
(6,  7, N'MLOps CI/CD & Drift Monitoring Audit',              N'MLflow model registry, automated retraining triggers, and feature drift dashboards on AWS or Azure.',                           N'Hourly',  155.00,  7),
(7,  5, N'Custom Domain LLM Fine-Tuning (LoRA / DPO)',        N'Dataset curation, QLoRA/DPO preference alignment on Llama/Mistral checkpoints, and blind evaluation report.',                     N'Fixed',  7800.00, 21),
(8,  8, N'Low-Latency AI Voice Receptionist & QA Agent',      N'Sub-500ms Whisper + LLM + neural TTS telephony assistant with CRM webhook integration and call summaries.',                     N'Fixed',  5200.00, 18),
(9, 10, N'Enterprise AI Red-Teaming & EU AI Act Readiness',   N'Prompt-injection stress testing, PII leakage guardrails, bias benchmarking, and executive compliance dossier.',                 N'Fixed',  4900.00, 12),
(10, 9, N'RL Simulation & Dynamic Routing Optimizer',         N'Custom Gymnasium environment and Ray RLlib policy training for fleet dispatch or warehouse scheduling.',                        N'Fixed',  8400.00, 28);
GO

-- ---------------------------------------------------------------------------
-- 7.10 AI Projects (16 records across all 10 clients)
--       Inserted as 'Open' first; triggers will transition 1..11 cleanly.
-- ---------------------------------------------------------------------------
INSERT INTO dbo.Project (ClientID, CategoryID, Title, Description, BudgetType, BudgetMin, BudgetMax, ExperienceLevel, Deadline, PostedAt) VALUES
-- Projects 1..6 (will become Completed)
(1,  2, N'Real-Time Payment Fraud Scoring Engine',           N'Build a sub-50ms fraud detection classifier with SHAP explanations for cross-border card transactions.',                          N'Fixed',  6000.00,  8500.00, N'Expert',       '2026-09-10', '2026-06-12 09:00:00'),
(2,  4, N'Chest X-Ray Anomaly Triage Vision Model',          N'Develop a PyTorch segmentation and triage classifier to flag critical thoracic findings for radiologists.',                       N'Fixed',  8000.00, 11500.00, N'Expert',       '2026-09-30', '2026-06-20 11:30:00'),
(3,  6, N'Customer Lifetime Value & Churn BI Platform',      N'Consolidate Shopify and Stripe data into a star schema with automated churn risk scoring and Power BI dashboards.',               N'Fixed',  4000.00,  5800.00, N'Intermediate', '2026-09-15', '2026-07-02 10:15:00'),
(4,  3, N'Automated NDA & MSA Clause Risk Extractor',        N'NLP pipeline to parse uploaded legal PDFs, highlight non-standard indemnity clauses, and suggest redlines.',                     N'Fixed',  4500.00,  6500.00, N'Intermediate', '2026-10-12', '2026-07-18 14:00:00'),
(6,  1, N'University Course Syllabus RAG AI Tutor',          N'Citation-backed conversational tutor trained on lecture slides and past papers with strict hallucination guardrails.',            N'Fixed',  5500.00,  7500.00, N'Expert',       '2026-10-25', '2026-08-03 08:45:00'),
(8,  8, N'Multilingual Podcast Transcription & Chaptering',  N'High-accuracy Whisper pipeline generating speaker-diarized transcripts, chapter timestamps, and SEO show notes.',                  N'Fixed',  4200.00,  6000.00, N'Intermediate', '2026-11-10', '2026-08-19 16:20:00'),

-- Projects 7..11 (will become In Progress)
(1, 10, N'LLM Guardrails & Red-Teaming Security Audit',      N'Comprehensive adversarial security audit, PII redaction layer, and EU AI Act technical documentation for our support copilot.',   N'Fixed',  5000.00,  7000.00, N'Expert',       '2027-01-15', '2026-09-25 10:00:00'),
(5,  9, N'Cold-Chain Fleet Dynamic Route Optimizer',         N'Reinforcement learning dispatch model minimizing refrigerated fuel burn and late-delivery penalties across 120 trucks.',          N'Fixed',  9000.00, 12500.00, N'Expert',       '2027-02-01', '2026-10-05 13:10:00'),
(7,  4, N'Drone Crop Stress & Weed Detection Pipeline',      N'Computer vision model processing multispectral drone tiles to map nitrogen deficiency and invasive weeds.',                       N'Fixed',  6500.00,  9000.00, N'Expert',       '2027-01-25', '2026-10-14 09:30:00'),
(9,  7, N'Private vLLM Inference Cluster on Kubernetes',     N'Deploy a high-throughput multi-GPU inference gateway serving fine-tuned 70B models with Prometheus/Grafana observability.',       N'Fixed',  6000.00,  8200.00, N'Expert',       '2027-01-20', '2026-10-28 11:00:00'),
(3,  1, N'Autonomous Merchant Support Agent (LangGraph)',    N'Tool-calling AI agent integrated with order APIs to resolve refunds, shipping queries, and catalog edits autonomously.',          N'Fixed',  5500.00,  7800.00, N'Intermediate', '2027-01-30', '2026-11-08 15:40:00'),

-- Projects 12..15 (remain Open with active proposals ready for live hiring!)
(2,  5, N'Domain Fine-Tuning of Clinical Summary LLM',       N'QLoRA fine-tuning of Llama-3.1-8B on de-identified discharge summaries with clinician-in-the-loop evaluation metrics.',           N'Fixed',  7500.00, 10500.00, N'Expert',       '2027-02-20', '2026-11-18 10:20:00'),
(4,  1, N'Semantic Case-Law Search & Citation Assistant',    N'Hybrid dense + lexical legal research engine over 250k UK court judgments with inline paragraph citations.',                     N'Fixed',  5000.00,  7200.00, N'Intermediate', '2027-02-28', '2026-11-24 12:00:00'),
(5,  2, N'Port Congestion & ETA Forecasting Model',          N'Gradient-boosted and temporal fusion forecasting pipeline predicting container dwell times across 14 European ports.',            N'Fixed',  4800.00,  6800.00, N'Intermediate', '2027-03-10', '2026-11-29 09:15:00'),
(10, 8, N'Real-Time Spanish/English AI Sales Voice Bot',     N'Conversational outbound qualification voice agent with sub-600ms turn latency and HubSpot CRM sync.',                             N'Hourly',   95.00,   140.00, N'Intermediate', '2027-03-05', '2026-12-03 14:30:00'),

-- Project 16 (will be transitioned to Cancelled)
(10, 6, N'Legacy Spreadsheet KPI Migration Prototype',       N'Initial exploratory prototype to migrate ad-hoc investor spreadsheets into an automated BI workspace.',                           N'Fixed',  1800.00,  2500.00, N'Entry',        '2026-12-20', '2026-10-01 10:00:00');
GO

-- ---------------------------------------------------------------------------
-- 7.11 Project Requirements (34 structured requirements across projects)
-- ---------------------------------------------------------------------------
INSERT INTO dbo.ProjectRequirement (ProjectID, RequirementType, Description, Priority, IsMandatory) VALUES
(1,  N'Technical',   N'P99 inference latency must stay below 50ms at 500 requests/second.',                       N'Critical', 1),
(1,  N'Compliance',  N'Provide per-transaction SHAP feature attributions for regulatory auditability.',           N'High',     1),
(1,  N'Deliverable', N'Dockerized FastAPI microservice with unit and load-test suite.',                           N'High',     1),
(2,  N'Technical',   N'Achieve minimum 0.94 AUROC on holdout thoracic triage validation split.',                  N'Critical', 1),
(2,  N'Compliance',  N'Zero PHI stored outside encrypted DICOM processing enclave (HIPAA compliant).',            N'Critical', 1),
(3,  N'Data',        N'Unify Stripe billing events and Shopify orders into a normalized SQL Server mart.',        N'High',     1),
(3,  N'Deliverable', N'Publish 4 interactive Power BI views covering cohort retention and LTV.',                  N'Medium',   1),
(4,  N'Functional',  N'Flag 18 standard commercial risk clauses with exact page and line coordinates.',           N'High',     1),
(4,  N'Technical',   N'Support scanned and native PDFs up to 120 pages via OCR fallback.',                        N'High',     1),
(5,  N'Functional',  N'Every student answer must link directly to the verified lecture slide paragraph.',         N'Critical', 1),
(5,  N'Technical',   N'Automated RAGAS faithfulness score >= 0.90 across 200 golden Q&A pairs.',                  N'High',     1),
(6,  N'Technical',   N'Word Error Rate (WER) under 5% across English, Spanish, and French audio feeds.',          N'High',     1),
(6,  N'Deliverable', N'Webhook worker emitting JSON transcripts, speaker labels, and chapters.',                  N'Medium',   1),
(7,  N'Compliance',  N'Map findings to EU AI Act transparency and risk-management obligations.',                  N'Critical', 1),
(7,  N'Technical',   N'Automated red-team suite covering 150+ jailbreak and prompt-injection vectors.',           N'High',     1),
(8,  N'Technical',   N'Reduce empty-mile routing cost by at least 12% against current heuristic baseline.',       N'High',     1),
(8,  N'Deliverable', N'Reproducible Gymnasium environment and containerized inference policy.',                   N'High',     1),
(9,  N'Data',        N'Process 5-band multispectral GeoTIFF drone tiles up to 4GB per flight.',                   N'High',     1),
(9,  N'Deliverable', N'Export GeoJSON polygon overlays compatible with QGIS and John Deere Ops Center.',          N'Medium',   1),
(10, N'Technical',   N'Support 120 concurrent streaming tokens/sec/user on 4x A100 Kubernetes nodes.',            N'Critical', 1),
(10, N'Deliverable', N'Terraform + Helm charts with Grafana GPU utilization and TTFT dashboards.',                N'High',     1),
(11, N'Functional',  N'Escalate refunds above $250 to human review via structured approval queue.',               N'Critical', 1),
(11, N'Technical',   N'Maintain stateful LangGraph conversation checkpoints in relational storage.',              N'High',     1),
(12, N'Technical',   N'Fine-tune open-weight 8B model with QLoRA achieving >= 88% clinician preference.',         N'Critical', 1),
(12, N'Compliance',  N'All training pipelines must execute strictly within private VPC without external APIs.',   N'Critical', 1),
(12, N'Deliverable', N'Quantized GGUF/AWQ weights plus reproducible evaluation notebook.',                        N'High',     1),
(13, N'Functional',  N'Filter search by jurisdiction, year, judge, and cited precedent status.',                  N'High',     1),
(13, N'Technical',   N'Hybrid BM25 + dense vector reranking with sub-400ms search response time.',                N'High',     1),
(14, N'Data',        N'Ingest AIS vessel feeds, weather APIs, and historical terminal throughput logs.',          N'High',     1),
(14, N'Deliverable', N'Daily automated batch predictions with 80% and 95% confidence intervals.',                 N'Medium',   1),
(15, N'Technical',   N'End-to-end voice turn latency under 600ms with graceful barge-in handling.',               N'Critical', 1),
(15, N'Functional',  N'Log call disposition, transcript, and lead score into HubSpot automatically.',             N'High',     1),
(16, N'Data',        N'Import 18 legacy Excel workbooks into centralized analytical tables.',                     N'Low',      0),
(16, N'Deliverable', N'Basic monthly KPI summary dashboard.',                                                     N'Low',      0);
GO

-- ---------------------------------------------------------------------------
-- 7.12 Project Required Skills (42 records)
-- ---------------------------------------------------------------------------
INSERT INTO dbo.ProjectSkill (ProjectID, SkillID, ImportanceLevel) VALUES
(1, 6, N'Required'),  (1, 5, N'Required'),  (1, 19, N'Preferred'),
(2, 15, N'Required'), (2, 12, N'Required'), (2, 13, N'Preferred'),
(3, 17, N'Required'), (3, 18, N'Required'), (3, 5, N'Preferred'),
(4, 9, N'Required'),  (4, 10, N'Required'), (4, 14, N'Required'),
(5, 2, N'Required'),  (5, 4, N'Required'),  (5, 11, N'Required'),
(6, 22, N'Required'), (6, 15, N'Preferred'),
(7, 24, N'Required'), (7, 4, N'Required'),  (7, 2, N'Preferred'),
(8, 23, N'Required'), (8, 15, N'Required'), (8, 6, N'Preferred'),
(9, 13, N'Required'), (9, 12, N'Required'), (9, 15, N'Required'),
(10, 20, N'Required'),(10, 21, N'Required'),(10, 15, N'Preferred'),
(11, 3, N'Required'), (11, 2, N'Required'), (11, 4, N'Preferred'),
(12, 1, N'Required'), (12, 15, N'Required'),(12, 9, N'Required'),
(13, 2, N'Required'), (13, 11, N'Required'),(13, 10, N'Preferred'),
(14, 6, N'Required'), (14, 7, N'Required'), (14, 17, N'Preferred'),
(15, 22, N'Required'),(15, 3, N'Required'),
(16, 17, N'Required'),(16, 18, N'Required');
GO

-- ---------------------------------------------------------------------------
-- 7.13 Proposals (30 records across projects 1..16)
-- ---------------------------------------------------------------------------
INSERT INTO dbo.Proposal (ProjectID, FreelancerID, CoverLetter, BidAmount, EstimatedDays, SubmittedAt) VALUES
-- Project 1 (Winner: Proposal 1 -> Liam O'Connor)
(1,  2,  N'I have shipped 3 sub-40ms FinTech fraud engines using LightGBM + SHAP with FastAPI. Happy to share benchmark architecture.', 7600.00, 35, '2026-06-14 10:00:00'),
(1,  12, N'Experienced in tabular ML and Spark feature pipelines; can build a clean XGBoost baseline and scoring API.',                   6400.00, 42, '2026-06-15 14:20:00'),
-- Project 2 (Winner: Proposal 3 -> Kenji Takahashi)
(2,  4,  N'Nine years in medical & industrial computer vision. I will deliver a HIPAA-ready PyTorch segmentation + triage pipeline.',    10200.00, 48, '2026-06-22 09:30:00'),
(2,  7,  N'Deep learning PhD with multiple published radiology segmentation papers in PyTorch and MONAI.',                             11000.00, 45, '2026-06-23 11:00:00'),
-- Project 3 (Winner: Proposal 5 -> Sofia Mendes)
(3,  5,  N'I specialize in SQL Server star schemas + Power BI executive suites paired with calibrated churn propensity models.',         5200.00, 28, '2026-07-04 12:00:00'),
(3,  12, N'Can construct the ETL pipeline and churn scoring tables in SQL Server with weekly Power BI refresh.',                        4400.00, 32, '2026-07-05 15:10:00'),
-- Project 4 (Winner: Proposal 7 -> Kavindi Perera)
(4,  3,  N'I built custom legal NER extractors for two UK firms using spaCy + DeBERTa with layout-aware PDF OCR fallback.',              5800.00, 30, '2026-07-20 09:45:00'),
(4,  11, N'Can deliver a Vision-LLM + vector extraction pipeline for NDA/MSA clause detection with structured JSON outputs.',            5400.00, 28, '2026-07-21 16:00:00'),
-- Project 5 (Winner: Proposal 9 -> Maya Patel)
(5,  1,  N'Enterprise RAG with verifiable slide citations and RAGAS automated faithfulness gates is my core specialty.',                 6800.00, 30, '2026-08-05 10:30:00'),
(5,  11, N'Have shipped two university study copilots using hybrid pgvector search and strict citation prompts.',                        5900.00, 32, '2026-08-06 11:15:00'),
-- Project 6 (Winner: Proposal 11 -> Daniel Kim)
(6,  8,  N'I run production Whisper-large-v3 + pyannote diarization workers processing 2,000+ podcast hours monthly.',                   5400.00, 25, '2026-08-21 08:50:00'),
(6,  3,  N'Can combine Whisper ASR with custom multilingual NLP chapter summarization and SEO metadata extraction.',                     4900.00, 28, '2026-08-22 13:40:00'),
-- Project 7 (Winner: Proposal 13 -> Amara Okafor)
(7,  9,  N'I lead EU AI Act compliance assessments and automated LLM red-teaming engagements for UK FinTech teams.',                     6400.00, 28, '2026-09-27 11:00:00'),
(7,  1,  N'Can pair automated prompt-injection red-teaming with NeMo Guardrails PII filtering.',                                         6800.00, 25, '2026-09-28 09:20:00'),
-- Project 8 (Winner: Proposal 15 -> Lucas Schmidt)
(8,  10, N'Built Ray RLlib fleet routing optimizers that cut logistics mileage by 15% in European cold-chain trials.',                  11200.00, 60, '2026-10-07 14:15:00'),
(8,  2,  N'Can combine gradient-boosted travel-time predictors with OR-Tools and RL dispatch heuristics.',                                9800.00, 55, '2026-10-08 10:30:00'),
-- Project 9 (Winner: Proposal 17 -> Kenji Takahashi)
(9,  4,  N'Experienced in multispectral GeoTIFF tiling, YOLOv11 weed segmentation, and GeoJSON export for AgriTech drones.',             8200.00, 45, '2026-10-16 12:10:00'),
(9,  7,  N'Can train custom 5-channel PyTorch vision encoders with active-learning annotation workflows.',                               8600.00, 50, '2026-10-17 15:00:00'),
-- Project 10 (Winner: Proposal 19 -> Omar Farooq)
(10, 6,  N'I architect multi-node vLLM clusters on Kubernetes with PagedAttention tuning, Helm charts, and Grafana TTFT alerts.',        7500.00, 30, '2026-10-30 09:00:00'),
(10, 12, N'Can set up containerized GPU inference endpoints and MLflow tracking pipelines.',                                             6300.00, 35, '2026-10-31 11:45:00'),
-- Project 11 (Winner: Proposal 21 -> Priya Nair)
(11, 11, N'I build production LangGraph customer-ops agents with deterministic refund guardrails and PostgreSQL/SQL checkpointing.',     6900.00, 32, '2026-11-10 10:00:00'),
(11, 1,  N'Happy to architect the LangGraph agent workflow with full tool-calling eval coverage and human escalation.',                  7600.00, 28, '2026-11-11 13:20:00'),
-- Project 12 (OPEN - 2 active proposals)
(12, 7,  N'I have fine-tuned 8B and 70B clinical LLMs with QLoRA + DPO inside air-gapped HIPAA VPCs with full clinician rubrics.',       9400.00, 40, '2026-11-20 11:00:00'),
(12, 6,  N'Can manage the private VPC GPU fine-tuning infrastructure and deliver quantized AWQ checkpoints with vLLM benchmarks.',       8800.00, 38, '2026-11-21 14:30:00'),
-- Project 13 (OPEN - 2 active proposals)
(13, 3,  N'Specialized in UK legal NLP: I will build a hybrid BM25 + BGE-reranker search engine over 250k judgments with citations.',    6200.00, 35, '2026-11-26 09:15:00'),
(13, 1,  N'Can architect the end-to-end semantic case-law RAG platform with sub-300ms retrieval and automated precision benchmarks.',    6900.00, 30, '2026-11-27 16:00:00'),
-- Project 14 (OPEN - 2 active proposals)
(14, 2,  N'Strong track record in maritime ETA and supply-chain forecasting using LightGBM and quantile regression intervals.',          5900.00, 34, '2026-12-01 10:10:00'),
(14, 5,  N'I can unify AIS and weather data in SQL and deliver calibrated port-dwell forecasts with executive dashboards.',              5500.00, 32, '2026-12-02 12:30:00'),
-- Project 15 (OPEN - 1 active proposal)
(15, 8,  N'Bilingual Spanish/English low-latency voice agents with barge-in handling and HubSpot webhooks are my flagship build.',        120.00, 24, '2026-12-04 15:00:00'),
-- Project 16 (will be auto-rejected when Project 16 is Cancelled)
(16, 12, N'Can quickly clean and load your 18 Excel workbooks into a structured reporting database.',                                    2100.00, 14, '2026-10-03 09:00:00');
GO

-- Shortlist one standout proposal on open projects 12 and 13
UPDATE dbo.Proposal SET ProposalStatus = N'Shortlisted' WHERE ProposalID IN (23, 25);
GO

-- ---------------------------------------------------------------------------
-- 7.14 Project Assignments (11 records -> triggers fire automatically!)
-- ---------------------------------------------------------------------------
-- Assignments 1..6 (will be marked Completed)
INSERT INTO dbo.ProjectAssignment (ProposalID, AgreedAmount, StartDate, DueDate) VALUES
(1,   7600.00, '2026-06-18', '2026-08-15'),
(3,  10200.00, '2026-06-28', '2026-09-10'),
(5,   5200.00, '2026-07-08', '2026-08-25'),
(7,   5800.00, '2026-07-24', '2026-09-20'),
(9,   6800.00, '2026-08-10', '2026-10-05'),
(11,  5400.00, '2026-08-25', '2026-10-20');

-- Assignments 7..11 (remain Active / In Progress)
INSERT INTO dbo.ProjectAssignment (ProposalID, AgreedAmount, StartDate, DueDate, ProgressPercent) VALUES
(13,  6400.00, '2026-10-01', '2027-01-10', 75),
(15, 11200.00, '2026-10-12', '2027-01-28', 50),
(17,  8200.00, '2026-10-20', '2027-01-20', 60),
(19,  7500.00, '2026-11-03', '2027-01-18', 40),
(21,  6900.00, '2026-11-15', '2027-01-25', 30);
GO

-- Complete Assignments 1..6 (fires trg_Assignment_AfterUpdate -> Projects 1..6 become Completed!)
UPDATE dbo.ProjectAssignment SET AssignmentStatus = N'Completed', CompletedDate = '2026-08-12' WHERE AssignmentID = 1;
UPDATE dbo.ProjectAssignment SET AssignmentStatus = N'Completed', CompletedDate = '2026-09-05' WHERE AssignmentID = 2;
UPDATE dbo.ProjectAssignment SET AssignmentStatus = N'Completed', CompletedDate = '2026-08-22' WHERE AssignmentID = 3;
UPDATE dbo.ProjectAssignment SET AssignmentStatus = N'Completed', CompletedDate = '2026-09-18' WHERE AssignmentID = 4;
UPDATE dbo.ProjectAssignment SET AssignmentStatus = N'Completed', CompletedDate = '2026-10-03' WHERE AssignmentID = 5;
UPDATE dbo.ProjectAssignment SET AssignmentStatus = N'Completed', CompletedDate = '2026-10-18' WHERE AssignmentID = 6;
GO

-- Cancel Project 16 (fires trg_Project_StatusAudit -> auto-rejects Proposal 30 and logs history!)
UPDATE dbo.Project SET ProjectStatus = N'Cancelled' WHERE ProjectID = 16;
GO

-- ---------------------------------------------------------------------------
-- 7.15 Payments (18 records across 6 months -> triggers auto-compute fees & balances!)
-- ---------------------------------------------------------------------------
INSERT INTO dbo.Payment (AssignmentID, Amount, PaymentMethod, TransactionRef, PaymentStatus, PaymentDate, Notes) VALUES
-- Assignment 1 (Agreed 7600 -> Fully Paid across 2 milestones)
(1,  3800.00, N'Bank Transfer', N'TXN-202607-FP001', N'Completed', '2026-07-08 10:15:00', N'Milestone 1: Feature pipeline & offline XGBoost model'),
(1,  3800.00, N'Bank Transfer', N'TXN-202608-FP002', N'Completed', '2026-08-14 15:30:00', N'Final Milestone: Sub-50ms FastAPI + SHAP production sign-off'),
-- Assignment 2 (Agreed 10200 -> Fully Paid across 2 milestones; >= 5000 triggers 7% discounted fee!)
(2,  5200.00, N'Bank Transfer', N'TXN-202607-MS003', N'Completed', '2026-07-24 14:00:00', N'Milestone 1: DICOM preprocessing & baseline segmentation'),
(2,  5000.00, N'Bank Transfer', N'TXN-202609-MS004', N'Completed', '2026-09-07 16:45:00', N'Final Milestone: 0.96 AUROC triage model handoff'),
-- Assignment 3 (Agreed 5200 -> Fully Paid single milestone, 7% fee tier)
(3,  5200.00, N'Stripe',        N'TXN-202608-CF005', N'Completed', '2026-08-24 11:20:00', N'Full delivery of SQL star schema & 4 Power BI dashboards'),
-- Assignment 4 (Agreed 5800 -> Fully Paid across 2 milestones)
(4,  2900.00, N'Credit Card',   N'TXN-202608-LB006', N'Completed', '2026-08-18 09:50:00', N'Milestone 1: Clause taxonomy & OCR parser'),
(4,  2900.00, N'Credit Card',   N'TXN-202609-LB007', N'Completed', '2026-09-20 13:10:00', N'Final Milestone: Production NDA/MSA risk extractor API'),
-- Assignment 5 (Agreed 6800 -> Fully Paid across 2 milestones)
(5,  3400.00, N'PayPal',        N'TXN-202609-LE008', N'Completed', '2026-09-02 10:05:00', N'Milestone 1: Hybrid RAG indexing & citation retriever'),
(5,  3400.00, N'PayPal',        N'TXN-202610-LE009', N'Completed', '2026-10-05 17:00:00', N'Final Milestone: 0.93 RAGAS faithfulness evaluation & launch'),
-- Assignment 6 (Agreed 5400 -> Fully Paid single milestone, 7% fee tier)
(6,  5400.00, N'Stripe',        N'TXN-202610-VS010', N'Completed', '2026-10-20 12:30:00', N'Full delivery: Whisper diarization & SEO chaptering worker'),
-- Assignment 7 (Agreed 6400 -> Partially Paid: 3200 paid, 3200 outstanding)
(7,  3200.00, N'Bank Transfer', N'TXN-202610-FP011', N'Completed', '2026-10-22 11:00:00', N'Milestone 1: Threat model & prompt-injection benchmark report'),
-- Assignment 8 (Agreed 11200 -> Partially Paid: 5600 paid, 5600 outstanding)
(8,  5600.00, N'Bank Transfer', N'TXN-202611-FN012', N'Completed', '2026-11-05 14:20:00', N'Milestone 1: Cold-chain Gymnasium simulation environment'),
-- Assignment 9 (Agreed 8200 -> Partially Paid: 4100 paid, 4100 outstanding)
(9,  4100.00, N'Stripe',        N'TXN-202611-VH013', N'Completed', '2026-11-16 09:40:00', N'Milestone 1: Multispectral tile ingestion & weed detector v1'),
-- Assignment 10 (Agreed 7500 -> Partially Paid: 3500 paid + 2000 Pending escrow)
(10, 3500.00, N'Bank Transfer', N'TXN-202611-QL014', N'Completed', '2026-11-25 16:15:00', N'Milestone 1: Kubernetes GPU node pools & vLLM base deployment'),
(10, 2000.00, N'Bank Transfer', N'TXN-202612-QL015', N'Pending',   '2026-12-05 10:00:00', N'Milestone 2: Autoscaling & Grafana dashboards (awaiting clearance)'),
-- Assignment 11 (Agreed 6900 -> Partially Paid: 2300 deposit, 4600 outstanding)
(11, 2300.00, N'Credit Card',   N'TXN-202612-CF016', N'Completed', '2026-12-01 13:50:00', N'Kickoff milestone: LangGraph state schema & order API tools'),
-- Additional historical refunded/failed edge-case records for reporting richness
(7,  1000.00, N'Credit Card',   N'TXN-202611-FP017', N'Refunded',  '2026-11-02 09:10:00', N'Duplicate test charge refunded immediately'),
(9,   900.00, N'Credit Card',   N'TXN-202611-VH018', N'Failed',    '2026-11-14 18:05:00', N'Card authorization declined; retried via Stripe');
GO

-- ---------------------------------------------------------------------------
-- 7.16 Reviews (12 records - mutual reviews on all 6 Completed assignments)
-- ---------------------------------------------------------------------------
INSERT INTO dbo.Review (AssignmentID, ReviewerRole, Rating, Comment, ReviewDate) VALUES
(1, N'Client',     5, N'Liam delivered a rock-solid fraud engine hitting 31ms P99 latency and clear SHAP audit explanations.',         '2026-08-15 11:00:00'),
(1, N'Freelancer', 5, N'FinPulse provided spotless anonymized training data and rapid engineering feedback throughout.',             '2026-08-16 09:30:00'),
(2, N'Client',     5, N'Kenji exceeded our clinical AUROC target and respected every HIPAA boundary without friction.',              '2026-09-08 14:15:00'),
(2, N'Freelancer', 5, N'MediSight''s radiology leads were collaborative and responsive during every validation review.',             '2026-09-09 10:00:00'),
(3, N'Client',     5, N'Sofia turned fragmented billing tables into an executive Power BI suite our board uses weekly.',             '2026-08-26 16:00:00'),
(3, N'Freelancer', 4, N'Great e-commerce team; schema requirements evolved mid-sprint but payments were prompt.',                    '2026-08-27 11:20:00'),
(4, N'Client',     5, N'Kavindi''s legal NER model caught risky indemnity language our manual reviewers missed. Outstanding work.',  '2026-09-21 10:40:00'),
(4, N'Freelancer', 5, N'LexBridge supplied well-annotated contract samples and clear acceptance criteria.',                          '2026-09-22 08:50:00'),
(5, N'Client',     5, N'Maya''s RAG tutor achieved 94% faithfulness with exact slide citations. Students love it.',                  '2026-10-06 12:10:00'),
(5, N'Freelancer', 5, N'LuminaEd had a clear product vision and smooth milestone approvals from start to finish.',                   '2026-10-07 14:00:00'),
(6, N'Client',     4, N'Daniel delivered accurate multilingual diarization and fast webhooks; minor polish needed on French slang.', '2026-10-21 15:30:00'),
(6, N'Freelancer', 5, N'VoxStream shared great audio test fixtures and settled the milestone immediately on delivery.',              '2026-10-22 09:45:00');
GO

-- ---------------------------------------------------------------------------
-- 7.17 Complaints / Disputes (10 records for Administrative Staff handling)
-- ---------------------------------------------------------------------------
INSERT INTO dbo.Complaint (RaisedByUserID, AgainstUserID, ProjectID, Category, Subject, Description, Priority, ComplaintStatus, AssignedStaffID, Resolution, CreatedAt, ResolvedAt) VALUES
(15, 5,  3,  N'Deadline',      N'Power BI refresh schedule delayed by 2 days',      N'Final scheduled refresh configuration slipped by 48 hours due to Azure gateway permissions.',     N'Low',      N'Resolved',     1, N'Verified Azure gateway delay was on client tenant; freelancer configured script at no extra cost.', '2026-08-21 09:00:00', '2026-08-23 14:30:00'),
(20, 8,  6,  N'Quality',       N'French speaker diarization overlap artifacts',      N'Overlapping speakers in 3 French episodes caused merged speaker tags.',                           N'Medium',   N'Resolved',     2, N'Freelancer tuned pyannote VAD threshold and re-ran affected episodes within 24 hours.',            '2026-10-19 11:00:00', '2026-10-20 17:15:00'),
(13, NULL,7, N'Payment',       N'Duplicate $1,000 card authorization on invoice',    N'A retry click triggered a duplicate pending card payment for Milestone 1.',                       N'High',     N'Resolved',     1, N'Confirmed duplicate record TXN-202611-FP017 and processed full refund.',                           '2026-11-02 09:30:00', '2026-11-02 15:00:00'),
(19, NULL,9, N'Payment',       N'Failed Stripe card charge clarification',           N'Initial corporate card payment declined; needed confirmation balance was unaffected.',            N'Low',      N'Dismissed',    2, N'Confirmed failed payment did not alter assignment balance; subsequent Stripe charge succeeded.',   '2026-11-15 08:20:00', '2026-11-15 12:10:00'),
(17, 10, 8,  N'Communication', N'Weekly RL training telemetry digest missed',        N'Client requested automated Friday W&B metrics summary for logistics stakeholders.',               N'Medium',   N'Under Review', 1, N'Coordinating recurring Friday sync and shared W&B dashboard access.',                              '2026-11-28 10:15:00', NULL),
(6,  21, 10, N'Payment',       N'Milestone 2 wire clearance delay (TXN-QL015)',      N'Bank wire of $2,000 has remained Pending for 48 hours after Kubernetes autoscaling demo.',        N'High',     N'Open',         1, NULL,                                                                                                '2026-12-06 09:00:00', NULL),
(11, 15, 11, N'Other',         N'Scope expansion request for returns portal UI',     N'Client requested an additional merchant frontend panel outside the original LangGraph API scope.',N'Medium',   N'Open',         2, NULL,                                                                                                '2026-12-05 16:40:00', NULL),
(16, NULL,13,N'Other',         N'Clarification on proposal shortlist notifications', N'Client asked whether shortlisted freelancers receive automated interview calendar links.',        N'Low',      N'Under Review', 2, N'Product support verifying notification delivery logs.',                                            '2026-12-04 11:25:00', NULL),
(22, 12, 16, N'Deadline',      N'Project cancellation after requirement pivot',      N'Client paused legacy spreadsheet migration prior to contract award and cancelled listing.',       N'Low',      N'Resolved',     1, N'Confirmed no assignment existed; project cleanly cancelled and pending bid notified.',             '2026-10-05 14:00:00', '2026-10-06 10:00:00'),
(14, NULL,12,N'Fraud',         N'Suspicious off-platform solicitation check',        N'Client requested verification of freelancer identity badge before sharing HIPAA NDA.',            N'Critical', N'Under Review', 1, N'Verified Elena Rossi and Omar Farooq KYC badges; preparing signed platform NDA template.',         '2026-12-06 14:10:00', NULL);
GO

/* ============================================================================
   SECTION 8 - VERIFICATION SUMMARY (printed cleanly in SSMS Messages/Results)
   ============================================================================ */
SELECT  TableName, RowCountVal AS [RowCount]
FROM (
    SELECT N'PlatformUser'         AS TableName, COUNT(*) AS RowCountVal FROM dbo.PlatformUser         UNION ALL
    SELECT N'Freelancer',                        COUNT(*) FROM dbo.Freelancer                          UNION ALL
    SELECT N'Client',                            COUNT(*) FROM dbo.Client                              UNION ALL
    SELECT N'Staff',                             COUNT(*) FROM dbo.Staff                               UNION ALL
    SELECT N'AICategory',                        COUNT(*) FROM dbo.AICategory                          UNION ALL
    SELECT N'AISkill',                           COUNT(*) FROM dbo.AISkill                             UNION ALL
    SELECT N'FreelancerSkill',                   COUNT(*) FROM dbo.FreelancerSkill                     UNION ALL
    SELECT N'AIService',                         COUNT(*) FROM dbo.AIService                           UNION ALL
    SELECT N'Project',                           COUNT(*) FROM dbo.Project                             UNION ALL
    SELECT N'ProjectRequirement',                COUNT(*) FROM dbo.ProjectRequirement                  UNION ALL
    SELECT N'ProjectSkill',                      COUNT(*) FROM dbo.ProjectSkill                        UNION ALL
    SELECT N'Proposal',                          COUNT(*) FROM dbo.Proposal                            UNION ALL
    SELECT N'ProjectAssignment',                 COUNT(*) FROM dbo.ProjectAssignment                   UNION ALL
    SELECT N'Payment',                           COUNT(*) FROM dbo.Payment                             UNION ALL
    SELECT N'Review',                            COUNT(*) FROM dbo.Review                              UNION ALL
    SELECT N'Complaint',                         COUNT(*) FROM dbo.Complaint                           UNION ALL
    SELECT N'PlatformSetting',                   COUNT(*) FROM dbo.PlatformSetting                     UNION ALL
    SELECT N'ProjectStatusHistory',              COUNT(*) FROM dbo.ProjectStatusHistory
) t
ORDER BY TableName;
GO

PRINT N'=== AIFreelancePlatformDB setup completed successfully! ===';
GO
