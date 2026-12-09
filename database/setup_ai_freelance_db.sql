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
