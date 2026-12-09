/**
 * Core Marketplace routes:
 *  - AI Categories & Skills taxonomy
 *  - Freelancer discovery via `sp_FindFreelancersBySkills`
 *  - AI Services catalog via `vw_AIServiceCatalog` + Freelancer service CRUD
 *  - AI Projects board via `vw_ProjectBoard` + Project posting via `sp_CreateProject`
 *    + Project detail combining requirements, skills, proposals, audit history,
 *      and live financials via `fn_GetProjectFinancials`
 */

const express = require('express');
const { sql, getPool } = require('../config/db');
const { requireAuth } = require('../middleware/auth');

const router = express.Router();

// GET /api/marketplace/meta - categories, skills, and public fee settings
router.get('/meta', async (_req, res, next) => {
  try {
    const pool = await getPool();
    const [categories, skills, settings] = await Promise.all([
      pool.request().query(`
        SELECT c.CategoryID, c.CategoryName, c.Description, c.IconKey, c.IsActive,
               (SELECT COUNT(*) FROM dbo.Project p   WHERE p.CategoryID = c.CategoryID) AS ProjectCount,
               (SELECT COUNT(*) FROM dbo.AIService s WHERE s.CategoryID = c.CategoryID AND s.IsActive = 1) AS ServiceCount,
               (SELECT COUNT(*) FROM dbo.AISkill k   WHERE k.CategoryID = c.CategoryID AND k.IsActive = 1) AS SkillCount
        FROM dbo.AICategory c
        ORDER BY c.CategoryID
      `),
      pool.request().query(`
        SELECT s.SkillID, s.SkillName, s.CategoryID, c.CategoryName, s.Description, s.IsActive
        FROM dbo.AISkill s
        JOIN dbo.AICategory c ON c.CategoryID = s.CategoryID
        ORDER BY c.CategoryName, s.SkillName
      `),
      pool.request().query(`SELECT SettingKey, SettingValue, Description FROM dbo.PlatformSetting`),
    ]);

    const settingsMap = {};
    for (const row of settings.recordset) {
      settingsMap[row.SettingKey] = row.SettingValue;
    }

    res.json({
      categories: categories.recordset,
      skills: skills.recordset,
      settings: settingsMap,
    });
  } catch (err) {
    next(err);
  }
});

// GET /api/marketplace/freelancers - executes sp_FindFreelancersBySkills
router.get('/freelancers', async (req, res, next) => {
  try {
    const { skills, categoryId, search, availability, maxRate, minRating, requireAll } = req.query;
    const pool = await getPool();

    const result = await pool
      .request()
      .input('SkillIDsCsv', sql.NVarChar(500), skills ? String(skills) : null)
      .input('CategoryID', sql.Int, categoryId ? Number(categoryId) : null)
      .input('Search', sql.NVarChar(100), search ? String(search).trim() : null)
      .input('AvailabilityStatus', sql.NVarChar(20), availability ? String(availability) : null)
      .input('MaxHourlyRate', sql.Decimal(10, 2), maxRate ? Number(maxRate) : null)
      .input('MinRating', sql.Decimal(3, 2), minRating ? Number(minRating) : null)
      .input('RequireAllSkills', sql.Bit, requireAll === 'true' || requireAll === '1' ? 1 : 0)
      .execute('dbo.sp_FindFreelancersBySkills');

    res.json({ freelancers: result.recordset });
  } catch (err) {
    next(err);
  }
});

// GET /api/marketplace/freelancers/:id - full freelancer dossier (profile, skills, services, reviews)
router.get('/freelancers/:id', async (req, res, next) => {
  try {
    const id = Number(req.params.id);
    if (!Number.isInteger(id) || id <= 0) {
      return res.status(400).json({ error: 'Invalid freelancer ID.' });
    }

    const pool = await getPool();
    const [profileRes, skillsRes, servicesRes, reviewsRes] = await Promise.all([
      pool.request().input('ID', sql.Int, id).query(`
        SELECT * FROM dbo.vw_FreelancerProjectSummary WHERE FreelancerID = @ID
      `),
      pool.request().input('ID', sql.Int, id).query(`
        SELECT fs.SkillID, s.SkillName, c.CategoryName, fs.ProficiencyLevel, fs.YearsOfExperience
        FROM dbo.FreelancerSkill fs
        JOIN dbo.AISkill s    ON s.SkillID = fs.SkillID
        JOIN dbo.AICategory c ON c.CategoryID = s.CategoryID
        WHERE fs.FreelancerID = @ID
        ORDER BY fs.YearsOfExperience DESC, s.SkillName
      `),
      pool.request().input('ID', sql.Int, id).query(`
        SELECT * FROM dbo.vw_AIServiceCatalog WHERE FreelancerID = @ID ORDER BY IsActive DESC, ServiceID DESC
      `),
      pool.request().input('ID', sql.Int, id).query(`
        SELECT r.ReviewID, r.Rating, r.Comment, r.ReviewDate,
               pj.Title AS ProjectTitle, c.DisplayName AS ClientName
        FROM dbo.Review r
        JOIN dbo.ProjectAssignment a ON a.AssignmentID = r.AssignmentID
        JOIN dbo.Proposal p          ON p.ProposalID = a.ProposalID
        JOIN dbo.Project pj          ON pj.ProjectID = p.ProjectID
        JOIN dbo.Client c            ON c.ClientID = pj.ClientID
        WHERE p.FreelancerID = @ID AND r.ReviewerRole = N'Client'
        ORDER BY r.ReviewDate DESC
      `),
    ]);

    if (!profileRes.recordset[0]) {
      return res.status(404).json({ error: 'Freelancer not found.' });
    }

    res.json({
      freelancer: profileRes.recordset[0],
      skills: skillsRes.recordset,
      services: servicesRes.recordset,
      reviews: reviewsRes.recordset,
    });
  } catch (err) {
    next(err);
  }
});

// GET /api/marketplace/services - queries vw_AIServiceCatalog
router.get('/services', async (req, res, next) => {
  try {
    const { categoryId, search, freelancerId, pricingModel, includeInactive } = req.query;
    const pool = await getPool();
    const request = pool.request();

    const conditions = ["AccountStatus = N'Active'"];
    if (includeInactive !== 'true') {
      conditions.push('IsActive = 1');
    }
    if (categoryId) {
      request.input('CategoryID', sql.Int, Number(categoryId));
      conditions.push('CategoryID = @CategoryID');
    }
    if (freelancerId) {
      request.input('FreelancerID', sql.Int, Number(freelancerId));
      conditions.push('FreelancerID = @FreelancerID');
    }
    if (pricingModel) {
      request.input('PricingModel', sql.NVarChar(10), String(pricingModel));
      conditions.push('PricingModel = @PricingModel');
    }
    if (search && String(search).trim()) {
      request.input('Search', sql.NVarChar(150), `%${String(search).trim()}%`);
      conditions.push('(ServiceTitle LIKE @Search OR Description LIKE @Search OR FreelancerName LIKE @Search OR CategoryName LIKE @Search)');
    }

    const result = await request.query(`
      SELECT * FROM dbo.vw_AIServiceCatalog
      WHERE ${conditions.join(' AND ')}
      ORDER BY FreelancerRating DESC, BasePrice ASC
    `);

    res.json({ services: result.recordset });
  } catch (err) {
    next(err);
  }
});

// POST /api/marketplace/services - Freelancer adds a new AI Service
router.post('/services', requireAuth('Freelancer', 'Admin'), async (req, res, next) => {
  try {
    const { categoryId, serviceTitle, description, pricingModel, basePrice, deliveryDays, freelancerId } = req.body || {};
    const ownerId = req.user.role === 'Admin' && freelancerId ? Number(freelancerId) : req.user.freelancerId;

    if (!ownerId || !categoryId || !serviceTitle || !description || !basePrice || !deliveryDays) {
      return res.status(400).json({ error: 'Category, title, description, base price, and delivery days are required.' });
    }

    const pool = await getPool();
    const insertRes = await pool
      .request()
      .input('FreelancerID', sql.Int, ownerId)
      .input('CategoryID', sql.Int, Number(categoryId))
      .input('ServiceTitle', sql.NVarChar(150), serviceTitle.trim())
      .input('Description', sql.NVarChar(1000), description.trim())
      .input('PricingModel', sql.NVarChar(10), pricingModel || 'Fixed')
      .input('BasePrice', sql.Decimal(10, 2), Number(basePrice))
      .input('DeliveryDays', sql.SmallInt, Number(deliveryDays))
      .query(`
        INSERT INTO dbo.AIService (FreelancerID, CategoryID, ServiceTitle, Description, PricingModel, BasePrice, DeliveryDays)
        OUTPUT INSERTED.ServiceID
        VALUES (@FreelancerID, @CategoryID, @ServiceTitle, @Description, @PricingModel, @BasePrice, @DeliveryDays)
      `);

    const newId = insertRes.recordset[0].ServiceID;
    const serviceRes = await pool
      .request()
      .input('ServiceID', sql.Int, newId)
      .query(`SELECT * FROM dbo.vw_AIServiceCatalog WHERE ServiceID = @ServiceID`);

    res.status(201).json({ service: serviceRes.recordset[0] });
  } catch (err) {
    next(err);
  }
});

// PATCH /api/marketplace/services/:id - update or toggle active state of a freelancer's service
router.patch('/services/:id', requireAuth('Freelancer', 'Admin'), async (req, res, next) => {
  try {
    const id = Number(req.params.id);
    const { serviceTitle, description, basePrice, deliveryDays, pricingModel, isActive } = req.body || {};
    const pool = await getPool();

    const existing = await pool.request().input('ID', sql.Int, id).query(`SELECT FreelancerID FROM dbo.AIService WHERE ServiceID = @ID`);
    if (!existing.recordset[0]) return res.status(404).json({ error: 'AI service not found.' });
    if (req.user.role === 'Freelancer' && existing.recordset[0].FreelancerID !== req.user.freelancerId) {
      return res.status(403).json({ error: 'You can only edit your own services.' });
    }

    await pool
      .request()
      .input('ID', sql.Int, id)
      .input('ServiceTitle', sql.NVarChar(150), serviceTitle !== undefined ? serviceTitle.trim() : null)
      .input('Description', sql.NVarChar(1000), description !== undefined ? description.trim() : null)
      .input('BasePrice', sql.Decimal(10, 2), basePrice !== undefined ? Number(basePrice) : null)
      .input('DeliveryDays', sql.SmallInt, deliveryDays !== undefined ? Number(deliveryDays) : null)
      .input('PricingModel', sql.NVarChar(10), pricingModel !== undefined ? pricingModel : null)
      .input('IsActive', sql.Bit, isActive !== undefined ? (isActive ? 1 : 0) : null)
      .query(`
        UPDATE dbo.AIService
        SET ServiceTitle = ISNULL(@ServiceTitle, ServiceTitle),
            Description  = ISNULL(@Description, Description),
            BasePrice    = ISNULL(@BasePrice, BasePrice),
            DeliveryDays = ISNULL(@DeliveryDays, DeliveryDays),
            PricingModel = ISNULL(@PricingModel, PricingModel),
            IsActive     = ISNULL(@IsActive, IsActive)
        WHERE ServiceID = @ID
      `);

    const updated = await pool.request().input('ID', sql.Int, id).query(`SELECT * FROM dbo.vw_AIServiceCatalog WHERE ServiceID = @ID`);
    res.json({ service: updated.recordset[0] });
  } catch (err) {
    next(err);
  }
});

// DELETE /api/marketplace/services/:id
router.delete('/services/:id', requireAuth('Freelancer', 'Admin'), async (req, res, next) => {
  try {
    const id = Number(req.params.id);
    const pool = await getPool();
    const existing = await pool.request().input('ID', sql.Int, id).query(`SELECT FreelancerID FROM dbo.AIService WHERE ServiceID = @ID`);
    if (!existing.recordset[0]) return res.status(404).json({ error: 'AI service not found.' });
    if (req.user.role === 'Freelancer' && existing.recordset[0].FreelancerID !== req.user.freelancerId) {
      return res.status(403).json({ error: 'You can only remove your own services.' });
    }
    await pool.request().input('ID', sql.Int, id).query(`DELETE FROM dbo.AIService WHERE ServiceID = @ID`);
    res.json({ deleted: true, serviceId: id });
  } catch (err) {
    next(err);
  }
});

// GET /api/marketplace/projects - queries vw_ProjectBoard
router.get('/projects', async (req, res, next) => {
  try {
    const { categoryId, status, search, clientId, experienceLevel } = req.query;
    const pool = await getPool();
    const request = pool.request();
    const conditions = ['1 = 1'];

    if (categoryId) {
      request.input('CategoryID', sql.Int, Number(categoryId));
      conditions.push('CategoryID = @CategoryID');
    }
    if (status) {
      request.input('Status', sql.NVarChar(20), String(status));
      conditions.push('ProjectStatus = @Status');
    }
    if (clientId) {
      request.input('ClientID', sql.Int, Number(clientId));
      conditions.push('ClientID = @ClientID');
    }
    if (experienceLevel) {
      request.input('Exp', sql.NVarChar(20), String(experienceLevel));
      conditions.push('ExperienceLevel = @Exp');
    }
    if (search && String(search).trim()) {
      request.input('Search', sql.NVarChar(150), `%${String(search).trim()}%`);
      conditions.push('(Title LIKE @Search OR Description LIKE @Search OR ClientName LIKE @Search OR ISNULL(RequiredSkills, N\'\') LIKE @Search)');
    }

    const result = await request.query(`
      SELECT * FROM dbo.vw_ProjectBoard
      WHERE ${conditions.join(' AND ')}
      ORDER BY CASE ProjectStatus WHEN N'Open' THEN 1 WHEN N'In Progress' THEN 2 WHEN N'Completed' THEN 3 ELSE 4 END,
               PostedAt DESC
    `);

    res.json({ projects: result.recordset });
  } catch (err) {
    next(err);
  }
});

// GET /api/marketplace/projects/:id - full project detail (requirements, skills, proposals, financials UDF, audit log)
router.get('/projects/:id', async (req, res, next) => {
  try {
    const id = Number(req.params.id);
    if (!Number.isInteger(id) || id <= 0) {
      return res.status(400).json({ error: 'Invalid project ID.' });
    }

    const pool = await getPool();
    const [projectRes, reqsRes, skillsRes, proposalsRes, financialsRes, historyRes, assignmentRes] = await Promise.all([
      pool.request().input('ID', sql.Int, id).query(`SELECT * FROM dbo.vw_ProjectBoard WHERE ProjectID = @ID`),
      pool.request().input('ID', sql.Int, id).query(`
        SELECT RequirementID, RequirementType, Description, Priority, IsMandatory
        FROM dbo.ProjectRequirement WHERE ProjectID = @ID
        ORDER BY CASE Priority WHEN N'Critical' THEN 1 WHEN N'High' THEN 2 WHEN N'Medium' THEN 3 ELSE 4 END, RequirementID
      `),
      pool.request().input('ID', sql.Int, id).query(`
        SELECT ps.SkillID, s.SkillName, c.CategoryName, ps.ImportanceLevel
        FROM dbo.ProjectSkill ps
        JOIN dbo.AISkill s    ON s.SkillID = ps.SkillID
        JOIN dbo.AICategory c ON c.CategoryID = s.CategoryID
        WHERE ps.ProjectID = @ID
        ORDER BY ps.ImportanceLevel DESC, s.SkillName
      `),
      pool.request().input('ID', sql.Int, id).query(`
        SELECT p.ProposalID, p.ProjectID, p.FreelancerID, p.CoverLetter, p.BidAmount,
               p.EstimatedDays, p.ProposalStatus, p.SubmittedAt,
               f.FirstName + N' ' + f.LastName AS FreelancerName,
               f.ProfessionalTitle, f.Country, f.HourlyRate, f.IsVerified, f.AvatarURL,
               dbo.fn_GetFreelancerAvgRating(f.FreelancerID) AS AvgRating,
               dbo.fn_GetFreelancerSkillMatch(f.FreelancerID, p.ProjectID) AS SkillMatchPercent
        FROM dbo.Proposal p
        JOIN dbo.Freelancer f ON f.FreelancerID = p.FreelancerID
        WHERE p.ProjectID = @ID
        ORDER BY CASE p.ProposalStatus WHEN N'Accepted' THEN 1 WHEN N'Shortlisted' THEN 2 WHEN N'Pending' THEN 3 ELSE 4 END,
                 SkillMatchPercent DESC, p.SubmittedAt DESC
      `),
      pool.request().input('ID', sql.Int, id).query(`SELECT * FROM dbo.fn_GetProjectFinancials(@ID)`),
      pool.request().input('ID', sql.Int, id).query(`
        SELECT HistoryID, OldStatus, NewStatus, ChangedAt, ChangeNote
        FROM dbo.ProjectStatusHistory WHERE ProjectID = @ID ORDER BY ChangedAt DESC, HistoryID DESC
      `),
      pool.request().input('ID', sql.Int, id).query(`
        SELECT * FROM dbo.vw_ProjectPaymentSummary WHERE ProjectID = @ID ORDER BY AssignmentID DESC
      `),
    ]);

    if (!projectRes.recordset[0]) {
      return res.status(404).json({ error: 'Project not found.' });
    }

    res.json({
      project: projectRes.recordset[0],
      requirements: reqsRes.recordset,
      skills: skillsRes.recordset,
      proposals: proposalsRes.recordset,
      financials: financialsRes.recordset[0] || null,
      statusHistory: historyRes.recordset,
      assignment: assignmentRes.recordset[0] || null,
    });
  } catch (err) {
    next(err);
  }
});

// POST /api/marketplace/projects - Client posts a new project via sp_CreateProject
router.post('/projects', requireAuth('Client', 'Admin'), async (req, res, next) => {
  try {
    const {
      clientId,
      categoryId,
      title,
      description,
      budgetType,
      budgetMin,
      budgetMax,
      experienceLevel,
      deadline,
      skillIds,
      requirements,
    } = req.body || {};

    const ownerClientId = req.user.role === 'Admin' && clientId ? Number(clientId) : req.user.clientId;
    if (!ownerClientId || !categoryId || !title || !description || !budgetMin || !budgetMax) {
      return res.status(400).json({
        error: 'Client, category, title, description, minimum budget, and maximum budget are required.',
      });
    }

    const csv = Array.isArray(skillIds)
      ? skillIds.map((x) => Number(x)).filter(Number.isInteger).join(',')
      : typeof skillIds === 'string'
        ? skillIds
        : null;

    const pool = await getPool();
    const result = await pool
      .request()
      .input('ClientID', sql.Int, ownerClientId)
      .input('CategoryID', sql.Int, Number(categoryId))
      .input('Title', sql.NVarChar(150), title.trim())
      .input('Description', sql.NVarChar(2000), description.trim())
      .input('BudgetType', sql.NVarChar(10), budgetType || 'Fixed')
      .input('BudgetMin', sql.Decimal(12, 2), Number(budgetMin))
      .input('BudgetMax', sql.Decimal(12, 2), Number(budgetMax))
      .input('ExperienceLevel', sql.NVarChar(20), experienceLevel || 'Intermediate')
      .input('Deadline', sql.Date, deadline ? new Date(deadline) : null)
      .input('SkillIDsCsv', sql.NVarChar(500), csv)
      .input('RequirementsJson', sql.NVarChar(sql.MAX), Array.isArray(requirements) ? JSON.stringify(requirements) : null)
      .execute('dbo.sp_CreateProject');

    res.status(201).json({ project: result.recordset[0] });
  } catch (err) {
    next(err);
  }
});

// PATCH /api/marketplace/projects/:id/status - update project status (fires trg_Project_StatusAudit)
router.patch('/projects/:id/status', requireAuth('Client', 'Admin'), async (req, res, next) => {
  try {
    const id = Number(req.params.id);
    const { projectStatus } = req.body || {};
    if (!projectStatus) {
      return res.status(400).json({ error: 'projectStatus is required.' });
    }

    const pool = await getPool();
    const existing = await pool.request().input('ID', sql.Int, id).query(`SELECT ClientID FROM dbo.Project WHERE ProjectID = @ID`);
    if (!existing.recordset[0]) return res.status(404).json({ error: 'Project not found.' });
    if (req.user.role === 'Client' && existing.recordset[0].ClientID !== req.user.clientId) {
      return res.status(403).json({ error: 'You can only manage your own projects.' });
    }

    await pool
      .request()
      .input('ID', sql.Int, id)
      .input('Status', sql.NVarChar(20), projectStatus)
      .query(`UPDATE dbo.Project SET ProjectStatus = @Status WHERE ProjectID = @ID`);

    const updated = await pool.request().input('ID', sql.Int, id).query(`SELECT * FROM dbo.vw_ProjectBoard WHERE ProjectID = @ID`);
    res.json({ project: updated.recordset[0] });
  } catch (err) {
    next(err);
  }
});

module.exports = router;
