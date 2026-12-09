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
