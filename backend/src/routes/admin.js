/**
 * Administrative Staff & Governance routes:
 *  - Manage freelancer & client accounts (status + verification badges)
 *  - Manage AI categories & skills taxonomy
 *  - Manage platform settings (fee percentages & thresholds read by UDF)
 *  - Raise & handle complaints / disputes (`sp_ResolveComplaint`)
 */

const express = require('express');
const { sql, getPool } = require('../config/db');
const { requireAuth } = require('../middleware/auth');

const router = express.Router();

// GET /api/admin/users - Admin & Manager account directory
router.get('/users', requireAuth('Admin', 'Manager'), async (_req, res, next) => {
  try {
    const pool = await getPool();
    const result = await pool.request().query(`
      SELECT u.UserID, u.Email, u.UserRole, u.AccountStatus, u.PhoneNumber, u.CreatedAt, u.LastLoginAt,
             f.FreelancerID, f.IsVerified, f.HourlyRate, f.AvailabilityStatus,
             c.ClientID, c.ClientType, c.Industry,
             s.StaffID, s.Department,
             COALESCE(f.FirstName + N' ' + f.LastName, c.DisplayName, s.FullName) AS DisplayName,
             COALESCE(f.Country, c.Country, N'HQ') AS Country
      FROM dbo.PlatformUser u
      LEFT JOIN dbo.Freelancer f ON f.UserID = u.UserID
      LEFT JOIN dbo.Client c     ON c.UserID = u.UserID
      LEFT JOIN dbo.Staff s      ON s.UserID = u.UserID
      ORDER BY u.UserRole, u.UserID
    `);
    res.json({ users: result.recordset });
  } catch (err) {
    next(err);
  }
});

// PATCH /api/admin/users/:id/status - Activate / Suspend / Deactivate an account
router.patch('/users/:id/status', requireAuth('Admin'), async (req, res, next) => {
  try {
    const id = Number(req.params.id);
    const { accountStatus } = req.body || {};
    if (!['Active', 'Suspended', 'Deactivated'].includes(accountStatus)) {
      return res.status(400).json({ error: 'accountStatus must be Active, Suspended, or Deactivated.' });
    }
    if (id === req.user.userId && accountStatus !== 'Active') {
      return res.status(400).json({ error: 'You cannot suspend or deactivate your own administrator account.' });
    }

    const pool = await getPool();
    await pool
      .request()
      .input('ID', sql.Int, id)
      .input('Status', sql.NVarChar(20), accountStatus)
      .query(`UPDATE dbo.PlatformUser SET AccountStatus = @Status WHERE UserID = @ID`);

    res.json({ userId: id, accountStatus });
  } catch (err) {
    next(err);
  }
});

// PATCH /api/admin/freelancers/:id/verify - Toggle freelancer vetted badge
router.patch('/freelancers/:id/verify', requireAuth('Admin'), async (req, res, next) => {
  try {
    const id = Number(req.params.id);
    const { isVerified } = req.body || {};
    const pool = await getPool();
    await pool
      .request()
      .input('ID', sql.Int, id)
      .input('V', sql.Bit, isVerified ? 1 : 0)
      .query(`UPDATE dbo.Freelancer SET IsVerified = @V WHERE FreelancerID = @ID`);
    res.json({ freelancerId: id, isVerified: Boolean(isVerified) });
  } catch (err) {
    next(err);
  }
});

// POST /api/admin/categories - Create new AI category
router.post('/categories', requireAuth('Admin'), async (req, res, next) => {
  try {
    const { categoryName, description, iconKey } = req.body || {};
    if (!categoryName || !categoryName.trim()) {
      return res.status(400).json({ error: 'Category name is required.' });
    }
    const pool = await getPool();
    const resIns = await pool
      .request()
      .input('Name', sql.NVarChar(80), categoryName.trim())
      .input('Desc', sql.NVarChar(400), description ? description.trim() : null)
      .input('Icon', sql.NVarChar(30), iconKey || 'sparkles')
      .query(`
        INSERT INTO dbo.AICategory (CategoryName, Description, IconKey)
        OUTPUT INSERTED.*
        VALUES (@Name, @Desc, @Icon)
      `);
    res.status(201).json({ category: resIns.recordset[0] });
  } catch (err) {
    next(err);
  }
});

// PATCH /api/admin/categories/:id - Toggle category active flag
router.patch('/categories/:id', requireAuth('Admin'), async (req, res, next) => {
  try {
    const id = Number(req.params.id);
    const { isActive } = req.body || {};
    const pool = await getPool();
    await pool
      .request()
      .input('ID', sql.Int, id)
      .input('Active', sql.Bit, isActive ? 1 : 0)
      .query(`UPDATE dbo.AICategory SET IsActive = @Active WHERE CategoryID = @ID`);
    res.json({ categoryId: id, isActive: Boolean(isActive) });
  } catch (err) {
    next(err);
  }
});

// POST /api/admin/skills - Create new AI skill
router.post('/skills', requireAuth('Admin'), async (req, res, next) => {
  try {
    const { skillName, categoryId, description } = req.body || {};
    if (!skillName || !categoryId) {
      return res.status(400).json({ error: 'Skill name and category are required.' });
    }
    const pool = await getPool();
    const resIns = await pool
      .request()
      .input('Name', sql.NVarChar(80), skillName.trim())
      .input('CatID', sql.Int, Number(categoryId))
      .input('Desc', sql.NVarChar(300), description ? description.trim() : null)
      .query(`
        INSERT INTO dbo.AISkill (SkillName, CategoryID, Description)
        OUTPUT INSERTED.*
        VALUES (@Name, @CatID, @Desc)
      `);
    res.status(201).json({ skill: resIns.recordset[0] });
  } catch (err) {
    next(err);
  }
});

// GET /api/admin/settings - Platform configuration settings
router.get('/settings', requireAuth('Admin', 'Manager'), async (_req, res, next) => {
  try {
    const pool = await getPool();
    const result = await pool.request().query(`
      SELECT ps.*, s.FullName AS UpdatedByName
      FROM dbo.PlatformSetting ps
      LEFT JOIN dbo.Staff s ON s.StaffID = ps.UpdatedByStaffID
      ORDER BY ps.SettingKey
    `);
    res.json({ settings: result.recordset });
  } catch (err) {
    next(err);
  }
});

// PUT /api/admin/settings/:key - Update platform setting (e.g. fee rate read by UDF)
router.put('/settings/:key', requireAuth('Admin'), async (req, res, next) => {
  try {
    const key = req.params.key;
    const { settingValue } = req.body || {};
    if (settingValue === undefined || String(settingValue).trim() === '') {
      return res.status(400).json({ error: 'settingValue is required.' });
    }

    const pool = await getPool();
    const updated = await pool
      .request()
      .input('Key', sql.NVarChar(50), key)
      .input('Val', sql.NVarChar(200), String(settingValue).trim())
      .input('StaffID', sql.Int, req.user.staffId)
      .query(`
        UPDATE dbo.PlatformSetting
        SET SettingValue = @Val, UpdatedAt = SYSDATETIME(), UpdatedByStaffID = @StaffID
        OUTPUT INSERTED.*
        WHERE SettingKey = @Key
      `);

    if (!updated.recordset[0]) return res.status(404).json({ error: 'Setting key not found.' });
    res.json({ setting: updated.recordset[0] });
  } catch (err) {
    next(err);
  }
});

// GET /api/admin/complaints - Admin/Manager sees all; Freelancer/Client sees their own
router.get('/complaints', requireAuth(), async (req, res, next) => {
  try {
    const pool = await getPool();
    const request = pool.request();
    let where = '1 = 1';
    if (req.user.role === 'Freelancer' || req.user.role === 'Client') {
      request.input('UID', sql.Int, req.user.userId);
      where = '(cm.RaisedByUserID = @UID OR cm.AgainstUserID = @UID)';
    }

    const result = await request.query(`
      SELECT cm.*,
             u1.Email AS RaisedByEmail,
             COALESCE(f1.FirstName + N' ' + f1.LastName, c1.DisplayName, s1.FullName) AS RaisedByName,
             u2.Email AS AgainstEmail,
             COALESCE(f2.FirstName + N' ' + f2.LastName, c2.DisplayName, s2.FullName) AS AgainstName,
             pj.Title AS ProjectTitle,
             st.FullName AS AssignedStaffName
      FROM dbo.Complaint cm
      JOIN dbo.PlatformUser u1 ON u1.UserID = cm.RaisedByUserID
      LEFT JOIN dbo.Freelancer f1 ON f1.UserID = u1.UserID
      LEFT JOIN dbo.Client c1     ON c1.UserID = u1.UserID
      LEFT JOIN dbo.Staff s1      ON s1.UserID = u1.UserID
      LEFT JOIN dbo.PlatformUser u2 ON u2.UserID = cm.AgainstUserID
      LEFT JOIN dbo.Freelancer f2 ON f2.UserID = u2.UserID
      LEFT JOIN dbo.Client c2     ON c2.UserID = u2.UserID
      LEFT JOIN dbo.Staff s2      ON s2.UserID = u2.UserID
      LEFT JOIN dbo.Project pj    ON pj.ProjectID = cm.ProjectID
      LEFT JOIN dbo.Staff st      ON st.StaffID = cm.AssignedStaffID
      WHERE ${where}
      ORDER BY CASE cm.ComplaintStatus WHEN N'Open' THEN 1 WHEN N'Under Review' THEN 2 ELSE 3 END,
               CASE cm.Priority WHEN N'Critical' THEN 1 WHEN N'High' THEN 2 WHEN N'Medium' THEN 3 ELSE 4 END,
               cm.CreatedAt DESC
    `);
    res.json({ complaints: result.recordset });
  } catch (err) {
    next(err);
  }
});

// POST /api/admin/complaints - Any signed-in user can file a complaint / dispute
router.post('/complaints', requireAuth(), async (req, res, next) => {
  try {
    const { againstUserId, projectId, category, subject, description, priority } = req.body || {};
    if (!category || !subject || !description) {
      return res.status(400).json({ error: 'Category, subject, and description are required.' });
    }

    const pool = await getPool();
    const result = await pool
      .request()
      .input('RaisedBy', sql.Int, req.user.userId)
      .input('Against', sql.Int, againstUserId ? Number(againstUserId) : null)
      .input('ProjectID', sql.Int, projectId ? Number(projectId) : null)
      .input('Category', sql.NVarChar(20), category)
      .input('Subject', sql.NVarChar(150), subject.trim())
      .input('Desc', sql.NVarChar(2000), description.trim())
      .input('Priority', sql.NVarChar(10), priority || 'Medium')
      .query(`
        INSERT INTO dbo.Complaint (RaisedByUserID, AgainstUserID, ProjectID, Category, Subject, Description, Priority)
        OUTPUT INSERTED.*
        VALUES (@RaisedBy, @Against, @ProjectID, @Category, @Subject, @Desc, @Priority)
      `);
    res.status(201).json({ complaint: result.recordset[0] });
  } catch (err) {
    next(err);
  }
});

// PATCH /api/admin/complaints/:id - Admin resolves / updates complaint via sp_ResolveComplaint
router.patch('/complaints/:id', requireAuth('Admin'), async (req, res, next) => {
  try {
    const id = Number(req.params.id);
    const { complaintStatus, resolution } = req.body || {};
    if (!complaintStatus) {
      return res.status(400).json({ error: 'complaintStatus is required.' });
    }

    const pool = await getPool();
    const result = await pool
      .request()
      .input('ComplaintID', sql.Int, id)
      .input('StaffID', sql.Int, req.user.staffId)
      .input('ComplaintStatus', sql.NVarChar(20), complaintStatus)
      .input('Resolution', sql.NVarChar(1000), resolution || null)
      .execute('dbo.sp_ResolveComplaint');

    res.json({ complaint: result.recordset[0] });
  } catch (err) {
    next(err);
  }
});

module.exports = router;
