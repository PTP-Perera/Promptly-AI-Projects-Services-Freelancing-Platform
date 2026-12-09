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
