# Promptly — AI Projects & Services Freelancing Platform

A full-stack web application and 3NF Microsoft SQL Server (T-SQL) database solution connecting organizations and clients with vetted AI specialists across Generative AI, Machine Learning, Deep Learning, Natural Language Processing, Computer Vision, Data Analytics, MLOps, Speech AI, Reinforcement Learning, and AI Governance.

---

## Repository Structure

```text
Promptly/
├── database/
│   ├── setup_ai_freelance_db.sql       # Single-click SSMS script: DB, 18 3NF tables, constraints,
│   │                                   # indexes, 6 UDFs, 5 triggers, 6 views, 15 stored procedures,
│   │                                   # and >=10 meaningful seed records per core table
│   └── ssms_verification_queries.sql   # Ready-to-run SSMS queries for verification & screenshots
├── backend/
│   ├── .env.example                    # Environment configuration template (Windows Auth & SQL Auth)
│   ├── package.json
│   └── src/
│       ├── server.js                   # Express API + static frontend host + SQL error handler
│       ├── config/db.js                # SQL Server connection pool (msnodesqlv8 / tedious)
│       ├── middleware/auth.js          # Stateless HMAC-SHA256 session tokens & role guards
│       └── routes/
│           ├── auth.js                 # Login & atomic Freelancer/Client registration SPs
│           ├── marketplace.js          # Freelancers, AI Services, AI Projects & Requirements
│           ├── workflows.js            # Proposals, Assignments, Payments, Reviews & Service Orders
│           ├── profiles.js             # Freelancer/Client profiles & M:N AI Skills
│           ├── admin.js                # Account governance, taxonomy, settings & complaints
│           └── reports.js              # Manager analytics, revenue/project reports & SQL catalog
├── frontend/
│   ├── index.html
│   ├── vite.config.js
│   ├── package.json
│   ├── public/                         # Brand logo, favicons, client avatars, hero images & bg video
│   └── src/
│       ├── App.jsx
│       ├── api/client.js
│       ├── styles/index.css            # Responsive dark SaaS design system
│       └── components/
│           ├── Navbar.jsx
│           ├── HeroShowcaseSlider.jsx
│           ├── MarketplaceView.jsx
│           ├── Avatar.jsx
│           ├── AuthModal.jsx
│           ├── FreelancerDetailModal.jsx
│           ├── ProjectDetailModal.jsx
│           ├── OrderServiceModal.jsx
│           ├── DemoPaymentGateway.jsx
│           ├── FreelancerWorkspace.jsx
│           ├── ClientWorkspace.jsx
│           ├── AdminWorkspace.jsx
│           ├── ManagerWorkspace.jsx
│           └── Footer.jsx
├── WEBSITE_REPORT.md                   # Detailed architecture, security & technical report
└── README.md
```

---

## 1. Setup Instructions

### Prerequisites
- **Microsoft SQL Server** (2017+ / 2022 / 2025 Express or Developer Edition)
- **SQL Server Management Studio (SSMS)** (or `sqlcmd` CLI)
- **ODBC Driver 17 or 18 for SQL Server** (when using Windows Integrated Authentication)
- **Node.js 18+** and `npm`

### Step A — Database Setup in SSMS
1. Open **Microsoft SQL Server Management Studio (SSMS)** and connect to your local SQL Server instance (e.g., `localhost` or `.\SQLEXPRESS`).
2. Click **File → Open → File...** and select `database/setup_ai_freelance_db.sql`.
3. Press **F5** (or click **Execute**).
   - Creates `AIFreelancePlatformDB`, all **18 normalized (3NF) tables**, constraints, indexes, **6 UDFs**, **5 triggers**, **6 views**, **15 stored procedures**, and sample data, printing a row-count verification table at completion.
   - *(CLI alternative)*:
     ```powershell
     sqlcmd -S . -E -b -i ".\database\setup_ai_freelance_db.sql"
     ```

### Step B — Configure Backend Environment
Copy the example environment file (never commit `.env` to Git):

```powershell
cd backend
Copy-Item .env.example .env
```

Update `backend/.env` for your local SQL Server setup:
- **Windows Integrated Authentication (default on Windows):**
  ```env
  PORT=5000
  DB_AUTH_MODE=windows
  DB_SERVER=localhost
  DB_DATABASE=AIFreelancePlatformDB
  DB_ODBC_DRIVER=ODBC Driver 18 for SQL Server
  ```
- **SQL Server Authentication (`sa` / custom login):**
  ```env
  PORT=5000
  DB_AUTH_MODE=sql
  DB_SERVER=localhost
  DB_PORT=1433
  DB_DATABASE=AIFreelancePlatformDB
  DB_USER=sa
  DB_PASSWORD=YourStrongPassword123!
  ```

### Step C — Install Dependencies & Run Locally

#### Option 1: Single-Port Mode (Express serves both API & built Frontend on port `5000`)
```powershell
cd backend
npm install

cd ../frontend
npm install
npm run build

cd ../backend
npm start
```
Open **`http://localhost:5000`** in your browser.

#### Option 2: Two-Terminal Development Mode (with Vite Hot Reload)
```powershell
# Terminal 1 — Backend REST API (http://localhost:5000)
cd backend
npm install
npm run dev

# Terminal 2 — Vite React Dev Server (http://localhost:5173, proxies /api -> :5000)
cd frontend
npm install
npm run dev
```

---

## 2. Seeded Demo Accounts & Sandbox Test Cards

All seeded demo accounts use password **`Password@123`** (also accessible in one click from **Demo Roles** in the top navigation bar):

| Role | Email | Persona |
|---|---|---|
| **Freelancer** | `maya.patel@neuralhire.ai` | Maya Patel — Principal Generative AI & RAG Architect |
| **Freelancer** | `liam.oconnor@neuralhire.ai` | Liam O'Connor — Senior Machine Learning Engineer |
| **Client** | `cto@finpulse.io` | FinPulse Technologies |
| **Client** | `ai-ops@medisight.health` | MediSight Diagnostics |
| **Admin** | `admin@neuralhire.ai` | Thaveesha Bandara — Lead Platform Administrator |
| **Manager** | `manager@neuralhire.ai` | Eleanor Vance — Head of Marketplace Strategy |

**Sandbox Payment Test Cards:**
- `4242 4242 4242 4242` — Visa (Instant `Completed` Approval)
- `5555 5555 5555 4444` — Mastercard (Instant `Completed` Approval)
- `3782 8224 6310 005` — Amex (`Pending` Escrow Hold)
- `4000 0000 0000 0002` — Visa (Simulated `Failed` Issuer Decline)

---

## 3. Team Branching Rules (6-Person Team Workflow)

> **Golden Rule: NO ONE pushes directly to `main`.**  
> The `main` branch must remain stable, buildable, and demo-ready at all times. Every change—no matter how small—must go through a dedicated branch and a Pull Request (PR).

### 1. Branch Naming Convention
Create a descriptive branch off `main` for every task using one of these prefixes:
- `feature/<area>-<short-description>` — New UI views, API endpoints, or SQL procedures (e.g., `feature/client-project-filters`, `feature/db-revenue-sp`)
- `fix/<area>-<short-description>` — Bug fixes or layout fixes (e.g., `fix/payment-trigger-validation`)
- `docs/<short-description>` — Report, schema docs, or README updates (e.g., `docs/er-diagram-notes`)

### 2. Standard Contributor Workflow (All 6 Team Members)
```bash
# 1. Start from the latest main branch
git checkout main
git pull origin main

# 2. Create your own feature/fix branch
git checkout -b feature/your-task-name

# 3. Stage & commit atomic, well-described changes
git status          # Verify no .env, dist/, or node_modules/ appear!
git add .
git commit -m "feat(workflows): add milestone progress validation"

# 4. Sync with latest main before opening a PR
git fetch origin
git rebase origin/main   # (or: git merge origin/main)

# 5. Push YOUR branch (never main!) and open a Pull Request on GitHub
git push -u origin feature/your-task-name
```

### 3. Pull Request & Review Checklist
- **Peer Review Required:** At least **1 other team member** must review and approve every PR before merging into `main`.
- **Pre-Merge Verification:**
  1. If `database/setup_ai_freelance_db.sql` was modified, re-run the full script in SSMS (**F5**) and confirm it executes with `0` errors.
  2. If `frontend/` was modified, run `npm run build` inside `frontend/` and verify `0` build errors.
  3. Confirm no secrets (`.env`), build artifacts (`dist/`), or `node_modules/` are included in the diff.
- **Clean History:** Delete merged feature branches on GitHub after the PR is merged, then run `git checkout main && git pull origin main` locally before starting your next task.
