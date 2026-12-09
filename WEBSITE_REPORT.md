# Promptly — Comprehensive Website & Database Technical Report

**Platform:** Promptly — AI Projects & Services Freelancing Platform  
**Database Engine:** Microsoft SQL Server (T-SQL, 3NF Relational Schema — `AIFreelancePlatformDB`)  
**Application Architecture:** React 18 (Vite) Single-Page Frontend + Node.js / Express REST API + SQL Server

---

## 1. Project Overview & Purpose

**Promptly** is a full-stack AI Projects and Services Freelancing Marketplace engineered to connect clients and organizations with vetted Artificial Intelligence specialists across **10 specialized AI domains**: Generative AI, Machine Learning, Natural Language Processing (NLP), Computer Vision, Deep Learning, Data Analytics, MLOps & AI Infrastructure, Speech & Audio AI, Reinforcement Learning, and AI Strategy & Governance.

### Core Objectives
- **End-to-End AI Talent & Project Marketplace:** Enables organizations to post scoped AI projects with structured requirements and required AI skills, evaluate skill-matched freelancer proposals, award contracts, and purchase fixed-scope AI service packages directly.
- **Role-Based Multi-Stakeholder Workflows:** Supports four distinct user roles—**Freelancers**, **Clients / Organizations**, **Administrative Staff**, and **Managers / Decision Makers**—each with dedicated operational dashboards and strict role-based access control (RBAC).
- **Database-Centric Integrity (3NF T-SQL):** Centralizes business rules, fee calculations, audit logging, and contract balance synchronization inside **Microsoft SQL Server** using **18 normalized (3NF) tables**, **5 set-based triggers**, **6 user-defined functions (UDFs)**, **6 reporting/catalog views**, and **15 transactional stored procedures**.
- **Modern Dark SaaS Experience:** Features a responsive dark UI (`#0B0B0F` / `#19191D` surfaces with `#FF7900` / `rgb(255, 115, 0)` accents and `Plus Jakarta Sans` typography), a fixed ambient looping background video, an interactive 2-slide top showcase banner, profile avatars for all clients and freelancers, and a sandbox **Demonstration Payment Gateway** with one-click test cards.

---

## 2. Tech Stack & Dependencies

### Layer Summary

| Layer | Technology | Role in System |
|---|---|---|
| **Database** | Microsoft SQL Server 2017+ / 2025 Express (T-SQL) | 3NF data storage, constraints, triggers, UDFs, views, and transactional stored procedures |
| **DB Management** | SQL Server Management Studio (SSMS) & `sqlcmd` | Single-script database provisioning and verification |
| **Backend Runtime** | Node.js (v18+ / v26) & Express 4 | REST API server, static production bundle hosting, and SQL error translation |
| **SQL Connectivity** | `mssql` + `msnodesqlv8` (ODBC Driver 17/18) | Dual-mode connection pooling supporting both Windows Integrated Auth and SQL Login Auth |
| **Authentication** | Node `crypto` (HMAC-SHA256) + T-SQL `SHA2_256` | Stateless signed Bearer tokens + salted password hashing inside SQL Server |
| **Frontend UI** | React 18 + Vite 6 | Component-driven SPA with dev API proxy and optimized production asset bundling |
| **Styling & Icons** | Custom CSS Design System (`index.css`) + `lucide-react` | Responsive CSS Grid/Flexbox dark SaaS theme, glassmorphic cards, and crisp vector icons |
| **Typography** | Google Fonts (`Plus Jakarta Sans`, `Inter`, `JetBrains Mono`) | Clean geometric headings/UI copy and tabular monospace financial/SQL figures |

### Backend Dependencies (`backend/package.json`)

| Package | Version | Purpose |
|---|---|---|
| `express` | `^4.21.2` | HTTP server, routing, JSON body parsing, and static SPA serving |
| `mssql` | `^11.0.1` | SQL Server client, connection pooling, and parameterized query/procedure execution |
| `msnodesqlv8` | `^6.3.0` | Native Windows ODBC driver bridge enabling passwordless Windows Integrated Authentication |
| `cors` | `^2.8.5` | Cross-Origin Resource Sharing middleware for local Vite dev server communication |
| `dotenv` | `^16.4.7` | Loads environment configuration from `backend/.env` |
| `morgan` | `^1.10.0` | HTTP request logging for development and API auditing |

### Frontend Dependencies (`frontend/package.json`)

| Package | Version | Purpose |
|---|---|---|
| `react` / `react-dom` | `^18.3.1` | Declarative UI components, hooks, and modal/workspace state management |
| `lucide-react` | `^0.468.0` | Clean, consistent SVG iconography across navigation, cards, modals, and dashboards |
| `vite` | `^6.0.3` | Fast HMR dev server (`/api` proxy to port `5000`) and production bundler (`frontend/dist`) |
| `@vitejs/plugin-react` | `^4.3.4` | React Fast Refresh and JSX compilation |

---

## 3. Folder Structure

```text
IMR_Project/
├── database/
│   ├── setup_ai_freelance_db.sql       # Single-run SSMS script: creates DB, 18 3NF tables, indexes,
│   │                                   # 6 UDFs, 5 triggers, 6 views, 15 stored procedures & seed data
│   └── ssms_verification_queries.sql   # Ready-to-execute SSMS queries for testing & report screenshots
│
├── backend/
│   ├── .env                            # Active local SQL Server configuration (gitignored)
│   ├── .env.example                    # Documented environment template (Windows Auth & SQL Auth)
│   ├── package.json                    # Backend scripts (start, dev) & dependencies
│   └── src/
│       ├── server.js                   # Express app entry, /api/health, static dist host & error handler
│       ├── config/
│       │   └── db.js                   # Singleton SQL Server connection pool & T-SQL error mapper
│       ├── middleware/
│       │   └── auth.js                 # HMAC-SHA256 token signer/verifier & requireAuth(...roles) guard
│       └── routes/
│           ├── auth.js                 # Login, Freelancer/Client registration SPs, /me & demo personas
│           ├── marketplace.js          # Categories/skills meta, freelancers, AI services & AI projects
│           ├── workflows.js            # Proposals, assignments, payments, reviews & direct service orders
│           ├── profiles.js             # Freelancer/Client profile editors & M:N FreelancerSkill CRUD
│           ├── admin.js                # User status/verification, taxonomy, settings & complaint resolution
│           └── reports.js              # Manager KPIs, revenue/project reports & live sys.* SQL inspector
│
├── frontend/
│   ├── index.html                      # App shell, Promptly title/favicons & Google Fonts imports
│   ├── vite.config.js                  # Vite build config & /api -> http://localhost:5000 dev proxy
│   ├── package.json                    # Frontend scripts (dev, build, preview) & dependencies
│   ├── public/
│   │   ├── promptly-logo.png           # Transparent brushstroke "P" brand logo mark (256x256)
│   │   ├── favicon.png / favicon.ico   # Browser tab header icons (64x64)
│   │   ├── avatars/client-1..9.svg     # Custom circular SVG brand emblems for client organizations
│   │   ├── images/hero-slide-1..2.jpg  # Top interactive hero showcase photography
│   │   └── videos/bg-loop.mp4          # Ambient fixed background video loop
│   └── src/
│       ├── main.jsx                    # React root mount
│       ├── App.jsx                     # Global state, fixed video stage, routing tabs, modals & toasts
│       ├── api/
│       │   └── client.js               # Fetch wrapper (Bearer token injection) & currency/date formatters
│       ├── styles/
│       │   └── index.css               # Centralized CSS custom properties, dark SaaS theme & breakpoints
│       └── components/
│           ├── Navbar.jsx              # Combined [P]romptly wordmark, nav tabs, Quick Role Switch & mobile drawer
│           ├── HeroShowcaseSlider.jsx  # Top 2-slide interactive banner (cursor sweep, drag, Hire/Work toggle)
│           ├── MarketplaceView.jsx     # Hero search, Live SQL Fee Calculator, KPI stats & 3 catalog views
│           ├── Avatar.jsx              # Circular profile image component with automatic initials fallback
│           ├── AuthModal.jsx           # Tabbed Sign In, Join as Freelancer, and Join as Client modal
│           ├── FreelancerDetailModal.jsx # Specialist dossier (bio, M:N skills, AI services & client reviews)
│           ├── ProjectDetailModal.jsx  # Project brief, requirements, UDF financials, proposals & audit log
│           ├── OrderServiceModal.jsx   # Direct AI Service purchase modal with live fee breakdown
│           ├── DemoPaymentGateway.jsx  # Sandbox checkout with virtual card preview & 4 1-click test cards
│           ├── FreelancerWorkspace.jsx # Freelancer dashboard (contracts, proposals, services, skills, payouts)
│           ├── ClientWorkspace.jsx     # Client dashboard (post project, hire proposals, milestone payments)
│           ├── AdminWorkspace.jsx      # Admin console (disputes, user accounts, taxonomy, payments, settings)
│           ├── ManagerWorkspace.jsx    # Executive analytics (trends, CSV reports, live SQL objects inspector)
│           └── Footer.jsx              # 4-column SaaS footer with clickable social icons & live DB status pill
│
├── .gitignore
├── README.md
└── WEBSITE_REPORT.md
```

---

## 4. Key Features & Pages

### A. Public Marketplace & Discovery Views
1. **Interactive Top Showcase Banner (`HeroShowcaseSlider.jsx`):**
   - Sits over the fixed full-viewport background video loop (`bg-loop.mp4`).
   - Transitions smoothly right-to-left between two AI collaboration slides via **right-to-left cursor sweep**, **pointer/touch drag**, the **`Hire` / `Work`** frosted pill toggle, or slide arrow/dot controls.
2. **Hero Search, Transparent SQL Fee Engine & Live KPI Strip (`MarketplaceView.jsx`):**
   - Full-text keyword search + 10-domain AI category filter pills.
   - **Live SQL Fee Calculator:** Queries `dbo.fn_CalculatePlatformFee` in real time as users adjust milestone amounts, showing the `10%` standard tier vs. automatic `7%` enterprise discount tier (`>= $5,000`) and net freelancer payout.
   - **4 Equal-Height Live KPI Cards:** Displays active vetted AI talent, open/in-progress project counts, settled gross payment volume, and average platform rating directly from SQL Server.
3. **AI Talent Directory (`mode="freelancers"`):**
   - Multi-skill filter bar executing `dbo.sp_FindFreelancersBySkills` with optional *"Must match ALL selected skills"* toggle, availability filter, max hourly rate filter, and dynamic **Skill Match %** badges.
   - Upwork-inspired talent cards with circular portrait photos, verified badges, 3-line clamped bios, pill skill tags, and aligned full-width **"See profile"** buttons opening `FreelancerDetailModal`.
4. **Fixed-Scope AI Services Catalog (`mode="services"`):**
   - Displays productised AI packages from `dbo.vw_AIServiceCatalog` with turnaround days, pricing model (`Fixed` / `Hourly`), provider rating, and direct **"Buy / Order Service"** checkout via `OrderServiceModal`.
5. **AI Projects Board (`mode="projects"`):**
   - Displays client briefs from `dbo.vw_ProjectBoard` with status badges (`Open`, `In Progress`, `Completed`, `Cancelled`), budget ranges, required skills, client avatars, and proposal counts. Clicking opens `ProjectDetailModal` with structured requirements, live `fn_GetProjectFinancials` metrics, proposals, and the trigger-maintained `ProjectStatusHistory` audit trail.

### B. Role-Based Workspaces (All 4 User Types)
1. **Freelancer Workspace (`FreelancerWorkspace.jsx`):**
   - **Accepted Projects:** Update delivery progress (`25%` → `100%`), mark contracts `Completed` (triggering parent project closure), and submit client reviews.
   - **My Proposals:** Track submitted bids with live Skill Match % and withdraw pending proposals.
   - **My AI Services:** Publish new fixed/hourly AI service packages, pause/activate listings, or delete services.
   - **Earnings & Payouts:** View gross payments, platform fees deducted by UDF, and net payouts.
   - **Profile & AI Skills:** Update bio, hourly rate, availability, **Profile Picture URL** (with live preview), and add/remove M:N `FreelancerSkill` records with proficiency and years of experience.
   - **Support & Disputes:** File and track dispute tickets.
2. **Client / Organization Workspace (`ClientWorkspace.jsx`):**
   - **My Projects & Incoming Proposals:** Inspect incoming bids ranked by `fn_GetFreelancerSkillMatch` and click **Accept & Assign** (`sp_AssignFreelancer`) to award contracts in one click.
   - **Post New AI Project:** Multi-part form executing `sp_CreateProject` to create a project, attach required M:N AI skills, and add multiple typed/prioritized `ProjectRequirement` rows in a single atomic SQL transaction.
   - **Contracts & Milestone Payments:** Approve/complete or terminate contracts, review freelancers, and pay milestones through the **Demonstration Payment Gateway** (`DemoPaymentGateway.jsx`).
   - **Organization Profile & Disputes:** Update organization details, logo/avatar URL, and support tickets.
3. **Administrative Staff Console (`AdminWorkspace.jsx`):**
   - **Complaints & Disputes Queue:** Triage, assign, resolve, or dismiss platform disputes via `sp_ResolveComplaint`.
   - **User Accounts Governance:** Activate, suspend, or deactivate user accounts and grant/revoke Freelancer **Verified** badges.
   - **AI Categories & Skills Taxonomy:** Add new AI categories and skills to `dbo.AICategory` and `dbo.AISkill`.
   - **Payments Control:** Settle `Pending` escrow holds or `Refund` completed payments (automatically firing `trg_Payment_SyncAssignmentBalance` to recalculate contract balances).
   - **Platform Settings:** Dynamically edit `dbo.PlatformSetting` values (such as `PLATFORM_FEE_PERCENT`, `DISCOUNT_FEE_PERCENT`, and `DISCOUNT_THRESHOLD`), immediately updating live SQL fee calculations across the site.
4. **Managers & Decision Makers Console (`ManagerWorkspace.jsx`):**
   - **Executive Trends:** Visualizes KPIs, a **Monthly Gross Volume vs. Platform Commission Bar Chart** (`vw_MonthlyRevenue`), AI Domain demand/revenue bars, Top Freelancers, and Top Clients (`sp_GeneratePlatformDashboardReport`).
   - **Revenue & Payment Report:** Date-range and category filtered ledger (`sp_GenerateRevenueReport`) with one-click **Export CSV**.
   - **Project Portfolio Report:** Status and category filtered portfolio (`sp_GenerateProjectReport`) with one-click **Export CSV**.
   - **SQL Server Objects Inspector:** Live introspection of `sys.tables`, `sys.views`, `sys.triggers`, `sys.objects` (UDFs), and `sys.procedures` directly from `AIFreelancePlatformDB`.

### C. Demonstration Payment Gateway (`DemoPaymentGateway.jsx`)
- Provides a sandbox checkout supporting **Stripe**, **Credit Card**, **Bank Transfer** (demo IBAN/SWIFT), **PayPal** (sandbox buyer), and **Crypto** (demo USDC escrow address).
- Includes a live **Virtual Credit Card Preview** and four one-click **Demo Test Cards** simulating `Completed` approval (`4242...4242`, `5555...4444`), `Pending` escrow hold (`3782...0005`), and `Failed` issuer decline (`4000...0002`).

---

## 5. Database & API Architecture

### System Architecture Flow

```mermaid
flowchart LR
    UI["React 18 SPA (Vite)\nMarketplace + 4 Role Workspaces"]
    API["Node.js / Express REST API\nAuth + Validation + SQL Error Mapper"]
    DB[("Microsoft SQL Server\nAIFreelancePlatformDB (3NF)")]

    UI <-->|"JSON over HTTP + Bearer Token"| API
    API <-->|"Parameterized Queries & Stored Procs\n(msnodesqlv8 / tedious Pool)"| DB
```

### Normalized Relational Schema (18 Tables in 3NF)

- **Role Subtyping (Eliminates Partial/Transitive Null Dependencies):** `PlatformUser` stores shared authentication/status attributes (`UserID`, `Email`, `PasswordHash`, `PasswordSalt`, `UserRole`, `AccountStatus`), while `Freelancer`, `Client`, and `Staff` hold 1:1 role-specific attributes.
- **Taxonomy & M:N Resolution:** `AICategory` → `AISkill` (1:N); `FreelancerSkill` resolves Freelancer ↔ Skill (M:N) with `ProficiencyLevel` and `YearsOfExperience`; `ProjectSkill` resolves Project ↔ Skill (M:N) with `ImportanceLevel`.
- **Marketplace Offerings & Demand:** `AIService` (1:N per Freelancer); `Project` (1:N per Client); `ProjectRequirement` (1:N structured requirements per Project).
- **Contract Lifecycle & Governance:** `Proposal` (unique per `(ProjectID, FreelancerID)`), `ProjectAssignment` (1:1 with accepted `Proposal`, computed `OutstandingAmount`), `Payment` (1:N per Assignment, computed `FreelancerPayout`), `Review` (unique per `(AssignmentID, ReviewerRole)`), `Complaint`, `PlatformSetting`, and `ProjectStatusHistory`.

### Programmable T-SQL Objects Inventory

| Category | Object Name | Purpose |
|---|---|---|
| **Trigger (1)** | `trg_Assignment_AfterInsert` | Validates open project & active freelancer; sets chosen proposal `Accepted`, auto-rejects competing bids, and moves project to `In Progress`. |
| **Trigger (2)** | `trg_Assignment_AfterUpdate` | Syncs parent `Project` to `Completed` (stamping dates & `100%` progress) or re-opens it to `Open` when an assignment is `Terminated`. |
| **Trigger (3)** | `trg_Payment_SyncAssignmentBalance` | Snapshots tiered commission via `fn_CalculatePlatformFee`, blocks overpayments/terminated contracts, and recalculates `AmountPaid` & `PaymentStatus`. |
| **Trigger (4)** | `trg_Project_StatusAudit` | Logs every project status transition into `ProjectStatusHistory` and blocks cancelling projects that have an active assignment. |
| **Trigger (5)** | `trg_Review_ValidateAssignment` | Enforces that reviews can only be submitted once an assignment's status is `Completed`. |
| **UDF (1)** | `fn_HashPassword` | Scalar function returning `HASHBYTES('SHA2_256', CONCAT(@Salt, '|', @Password))`. |
| **UDF (2)** | `fn_CalculatePlatformFee` | Scalar function computing tiered platform commission (`10%` standard / `7%` at or above `$5,000` threshold) dynamically from `PlatformSetting`. |
| **UDF (3)** | `fn_GetFreelancerAvgRating` | Scalar function returning a freelancer's average client rating (`DECIMAL(3,2)`). |
| **UDF (4)** | `fn_GetClientAvgRating` | Scalar function returning a client's average rating from freelancers. |
| **UDF (5)** | `fn_GetFreelancerSkillMatch` | Scalar function calculating the percentage of a project's required skills held by a freelancer. |
| **UDF (6)** | `fn_GetProjectFinancials` | Inline table-valued function returning agreed total, paid, outstanding, fees, net payout, and pending escrow for a project. |
| **View (1–6)** | `vw_FreelancerProjectSummary`, `vw_ClientProjectSummary`, `vw_ProjectPaymentSummary`, `vw_AIServiceCatalog`, `vw_ProjectBoard`, `vw_MonthlyRevenue` | Pre-aggregated, fan-out-safe views powering marketplace listings, financial summaries, and monthly revenue charts. |
| **Stored Procs (1–15)** | `sp_AuthenticateUser`, `sp_RegisterFreelancer`, `sp_RegisterClient`, `sp_CreateProject`, `sp_SubmitProposal`, `sp_AssignFreelancer`, `sp_UpdateAssignmentProgress`, `sp_RecordPayment`, `sp_SubmitReview`, `sp_FindFreelancersBySkills`, `sp_ResolveComplaint`, `sp_GeneratePlatformDashboardReport`, `sp_GenerateRevenueReport`, `sp_GenerateProjectReport`, `sp_OrderAIService` | Encapsulate multi-table transactions (`XACT_ABORT ON`, `TRY/CATCH`), skill-match ranking, direct AI service checkout, and executive reporting. |

### REST API Endpoint Map

| Prefix | Endpoints | Backed By |
|---|---|---|
| `/api/health` | `GET /` | Live SQL Server connectivity check (`DB_NAME()`, `@@SERVERNAME`) |
| `/api/auth` | `POST /login`, `POST /register/freelancer`, `POST /register/client`, `GET /me`, `GET /demo-accounts` | `sp_AuthenticateUser`, `sp_RegisterFreelancer`, `sp_RegisterClient` |
| `/api/marketplace` | `GET /meta`, `GET /freelancers`, `GET /freelancers/:id`, `GET/POST/PATCH/DELETE /services`, `GET/POST /projects`, `GET /projects/:id`, `PATCH /projects/:id/status` | `sp_FindFreelancersBySkills`, `vw_AIServiceCatalog`, `vw_ProjectBoard`, `sp_CreateProject`, `fn_GetProjectFinancials` |
| `/api/workflows` | `GET/POST /proposals`, `PATCH /proposals/:id/status`, `GET/POST /assignments`, `PATCH /assignments/:id`, `GET /payments/fee-preview`, `GET/POST /payments`, `PATCH /payments/:id/status`, `GET/POST /reviews`, `POST /services/:id/order` | `sp_SubmitProposal`, `sp_AssignFreelancer`, `sp_UpdateAssignmentProgress`, `fn_CalculatePlatformFee`, `sp_RecordPayment`, `sp_SubmitReview`, `sp_OrderAIService` |
| `/api/profiles` | `GET /clients`, `GET /me`, `PUT /freelancer`, `POST/DELETE /freelancer/skills`, `PUT /client` | `vw_FreelancerProjectSummary`, `vw_ClientProjectSummary`, `MERGE FreelancerSkill` |
| `/api/admin` | `GET /users`, `PATCH /users/:id/status`, `PATCH /freelancers/:id/verify`, `POST/PATCH /categories`, `POST /skills`, `GET/PUT /settings/:key`, `GET/POST /complaints`, `PATCH /complaints/:id` | `PlatformUser`, `AICategory`, `AISkill`, `PlatformSetting`, `sp_ResolveComplaint` |
| `/api/reports` | `GET /public-stats`, `GET /dashboard`, `GET /revenue`, `GET /projects`, `GET /sql-objects` | `sp_GeneratePlatformDashboardReport`, `sp_GenerateRevenueReport`, `sp_GenerateProjectReport`, `sys.*` |

---

## 6. Security & Error Handling

1. **Salted Password Hashing in SQL Server:** Plaintext passwords are never stored. Every user record gets a unique UUID `PasswordSalt`, and credentials are hashed via `HASHBYTES('SHA2_256', CONCAT(@Salt, '|', @Password))` inside `dbo.fn_HashPassword`.
2. **Stateless HMAC-SHA256 Session Tokens & Timing-Safe Verification:** `backend/src/middleware/auth.js` signs 24-hour session payloads with `AUTH_SECRET` and verifies signatures using `crypto.timingSafeEqual` to prevent timing attacks.
3. **Strict Role-Based Access Control (RBAC) & Ownership Checks:** `requireAuth(...allowedRoles)` enforces role permissions on protected endpoints, and route handlers verify resource ownership (e.g., a client can only accept proposals, record payments, or review assignments belonging to their own `ClientID`; admins are prevented from self-suspension).
4. **100% Parameterized SQL Execution (SQL Injection Prevention):** Every query and stored procedure call binds typed parameters via `request.input('Param', sql.Type, value)`—user input is never interpolated into SQL strings.
5. **Multi-Layer Data Integrity & Atomic Rollbacks:**
   - All write stored procedures run with `SET XACT_ABORT ON` inside `BEGIN TRY / BEGIN TRAN ... COMMIT TRAN / END TRY` blocks with `IF XACT_STATE() <> 0 ROLLBACK TRAN` in `CATCH` so failed multi-table writes never leave partial data.
   - Database `CHECK`, `UNIQUE`, and `FOREIGN KEY` constraints enforce valid budgets (`BudgetMax >= BudgetMin`), valid ratings (`1`–`5`), non-negative payouts, and prevent overpaying beyond `AgreedAmount`.
6. **Centralized SQL-to-HTTP Error Translation (`formatSqlError` in `db.js`):**
   - Custom T-SQL `THROW 50000–50999` business-rule errors map cleanly to HTTP `400` (`401` for `50100` invalid login, `403` for `50101` suspended account) with ODBC driver prefixes stripped.
   - SQL Server duplicate key errors (`2627`, `2601`) map to HTTP `409 Conflict`, and constraint violations (`547`) map to HTTP `400 Bad Request` without leaking internal stack traces to the client.

---

## 7. Setup Instructions

### Prerequisites
- **Microsoft SQL Server** (2017+ / 2022 / 2025 Express or Developer Edition)
- **SQL Server Management Studio (SSMS)** (or `sqlcmd` CLI)
- **ODBC Driver 17 or 18 for SQL Server** (required on Windows when using `DB_AUTH_MODE=windows`)
- **Node.js 18+** and `npm`

### Step 1 — Provision the Database in SSMS
1. Open **SQL Server Management Studio (SSMS)** and connect to your local SQL Server instance (e.g., `localhost` or `.\SQLEXPRESS`).
2. Open `database/setup_ai_freelance_db.sql`.
3. Press **F5 (Execute)**.
   - The script automatically creates `AIFreelancePlatformDB`, all 18 tables, constraints, indexes, 6 UDFs, 5 triggers, 6 views, 15 stored procedures, and ≥10 meaningful sample records per core table, printing a row-count verification table upon completion.
   - *(CLI alternative)*: `sqlcmd -S . -E -b -i ".\database\setup_ai_freelance_db.sql"`

### Step 2 — Configure Backend Environment
```powershell
cd backend
Copy-Item .env.example .env
```
Review `backend/.env`:
- **Windows Integrated Authentication (default):**
  ```env
  PORT=5000
  DB_AUTH_MODE=windows
  DB_SERVER=localhost
  DB_DATABASE=AIFreelancePlatformDB
  DB_ODBC_DRIVER=ODBC Driver 18 for SQL Server
  AUTH_SECRET=change-this-secret-in-production
  ```
- **SQL Server Login Authentication (`sa` / password):** Set `DB_AUTH_MODE=sql` and populate `DB_USER` and `DB_PASSWORD`.

### Step 3 — Install, Build & Run (Single-Port Production Mode)
```powershell
# 1. Install backend packages
cd backend
npm install

# 2. Install frontend packages & compile production bundle into frontend/dist
cd ../frontend
npm install
npm run build

# 3. Start Express server (serves both REST API and compiled frontend on port 5000)
cd ../backend
npm start
```
Open **`http://localhost:5000`** in your browser and confirm the green **`Connected to SQL Server (AIFreelancePlatformDB)`** status pill in the footer.

### Optional — Two-Terminal Hot-Reload Development Mode
```powershell
# Terminal 1: Backend API on http://localhost:5000
cd backend
npm run dev

# Terminal 2: Vite React Dev Server on http://localhost:5173 (proxies /api -> :5000)
cd frontend
npm run dev
```

### Seeded Demo Credentials & Sandbox Test Cards
All seeded accounts use password **`Password@123`** (also accessible in one click via the **Demo Roles** menu in the top navbar):
- **Client:** `cto@finpulse.io` (FinPulse Technologies) or `ai-ops@medisight.health` (MediSight Diagnostics)
- **Freelancer:** `maya.patel@neuralhire.ai` (Maya Patel) or `liam.oconnor@neuralhire.ai` (Liam O'Connor)
- **Admin Staff:** `admin@neuralhire.ai` (Thaveesha Bandara)
- **Manager / Analytics:** `manager@neuralhire.ai` (Eleanor Vance)

**Sandbox Test Cards (in Milestone Payments & Service Checkout):**
- `4242 4242 4242 4242` (Visa — Instant `Completed` Approval)
- `5555 5555 5555 4444` (Mastercard — Instant `Completed` Approval)
- `3782 8224 6310 005` (Amex — `Pending` Escrow Hold for Admin Settlement)
- `4000 0000 0000 0002` (Visa — Simulated `Failed` Issuer Decline)
