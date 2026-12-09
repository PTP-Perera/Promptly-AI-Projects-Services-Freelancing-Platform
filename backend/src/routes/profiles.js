/**
 * Profile management routes for Freelancers (profile + M:N AI skills)
 * and Clients/Organizations (profile + client directory).
 */

const express = require('express');
const { sql, getPool } = require('../config/db');
const { requireAuth } = require('../middleware/auth');

const router = express.Router();

// GET /api/profiles/clients - public/client summary via vw_ClientProjectSummary
router.get('/clients', async (_req, res, next) => {
  try {
    const pool = await getPool();
    const result = await pool.request().query(`
      SELECT * FROM dbo.vw_ClientProjectSummary ORDER BY TotalSpent DESC, TotalProjects DESC
    `);
    res.json({ clients: result.recordset });
  } catch (err) {
    next(err);
  }
});

// GET /api/profiles/me - detailed profile for signed-in Freelancer or Client
router.get('/me', requireAuth(), async (req, res, next) => {
  try {
    const pool = await getPool();
    if (req.user.role === 'Freelancer') {
      const [profile, skills, services] = await Promise.all([
        pool.request().input('ID', sql.Int, req.user.freelancerId).query(`
          SELECT * FROM dbo.vw_FreelancerProjectSummary WHERE FreelancerID = @ID
        `),
        pool.request().input('ID', sql.Int, req.user.freelancerId).query(`
          SELECT fs.SkillID, s.SkillName, c.CategoryName, fs.ProficiencyLevel, fs.YearsOfExperience
          FROM dbo.FreelancerSkill fs
          JOIN dbo.AISkill s ON s.SkillID = fs.SkillID
          JOIN dbo.AICategory c ON c.CategoryID = s.CategoryID
          WHERE fs.FreelancerID = @ID
          ORDER BY fs.YearsOfExperience DESC, s.SkillName
        `),
        pool.request().input('ID', sql.Int, req.user.freelancerId).query(`
          SELECT * FROM dbo.vw_AIServiceCatalog WHERE FreelancerID = @ID ORDER BY ServiceID DESC
        `),
      ]);
      return res.json({ profile: profile.recordset[0], skills: skills.recordset, services: services.recordset });
    }

    if (req.user.role === 'Client') {
      const profile = await pool.request().input('ID', sql.Int, req.user.clientId).query(`
        SELECT * FROM dbo.vw_ClientProjectSummary WHERE ClientID = @ID
      `);
      return res.json({ profile: profile.recordset[0] });
    }

    const staff = await pool.request().input('ID', sql.Int, req.user.staffId).query(`
      SELECT s.*, u.Email, u.UserRole, u.AccountStatus, u.PhoneNumber
      FROM dbo.Staff s JOIN dbo.PlatformUser u ON u.UserID = s.UserID
      WHERE s.StaffID = @ID
    `);
    res.json({ profile: staff.recordset[0] });
  } catch (err) {
    next(err);
  }
});

// PUT /api/profiles/freelancer - update signed-in Freelancer profile
router.put('/freelancer', requireAuth('Freelancer'), async (req, res, next) => {
  try {
    const { firstName, lastName, professionalTitle, bio, hourlyRate, experienceYears, country, availabilityStatus, portfolioURL, avatarURL, phoneNumber } = req.body || {};
    if (!firstName || !lastName || !professionalTitle || !hourlyRate || !country) {
      return res.status(400).json({ error: 'First name, last name, professional title, hourly rate, and country are required.' });
    }

    const pool = await getPool();
    await pool
      .request()
      .input('ID', sql.Int, req.user.freelancerId)
      .input('FirstName', sql.NVarChar(50), firstName.trim())
      .input('LastName', sql.NVarChar(50), lastName.trim())
      .input('Title', sql.NVarChar(120), professionalTitle.trim())
      .input('Bio', sql.NVarChar(1000), bio || null)
      .input('Rate', sql.Decimal(10, 2), Number(hourlyRate))
      .input('Exp', sql.TinyInt, Number(experienceYears || 0))
      .input('Country', sql.NVarChar(60), country.trim())
      .input('Avail', sql.NVarChar(20), availabilityStatus || 'Available')
      .input('Portfolio', sql.NVarChar(255), portfolioURL || null)
      .input('AvatarURL', sql.NVarChar(500), avatarURL ? String(avatarURL).trim() : null)
      .query(`
        UPDATE dbo.Freelancer
        SET FirstName = @FirstName, LastName = @LastName, ProfessionalTitle = @Title,
            Bio = @Bio, HourlyRate = @Rate, ExperienceYears = @Exp,
            Country = @Country, AvailabilityStatus = @Avail, PortfolioURL = @Portfolio,
            AvatarURL = @AvatarURL
        WHERE FreelancerID = @ID
      `);

    if (phoneNumber !== undefined) {
      await pool
        .request()
        .input('UID', sql.Int, req.user.userId)
        .input('Phone', sql.NVarChar(20), phoneNumber || null)
        .query(`UPDATE dbo.PlatformUser SET PhoneNumber = @Phone WHERE UserID = @UID`);
    }

    const updated = await pool.request().input('ID', sql.Int, req.user.freelancerId).query(`
      SELECT * FROM dbo.vw_FreelancerProjectSummary WHERE FreelancerID = @ID
    `);
    res.json({ profile: updated.recordset[0] });
  } catch (err) {
    next(err);
  }
});

// POST /api/profiles/freelancer/skills - upsert a skill in FreelancerSkill (M:N)
router.post('/freelancer/skills', requireAuth('Freelancer'), async (req, res, next) => {
  try {
    const { skillId, proficiencyLevel, yearsOfExperience } = req.body || {};
    if (!skillId) {
      return res.status(400).json({ error: 'skillId is required.' });
    }

    const pool = await getPool();
    await pool
      .request()
      .input('FID', sql.Int, req.user.freelancerId)
      .input('SID', sql.Int, Number(skillId))
      .input('Level', sql.NVarChar(20), proficiencyLevel || 'Intermediate')
      .input('Years', sql.Decimal(4, 1), Number(yearsOfExperience || 1))
      .query(`
        MERGE dbo.FreelancerSkill AS target
        USING (SELECT @FID AS FreelancerID, @SID AS SkillID) AS src
        ON (target.FreelancerID = src.FreelancerID AND target.SkillID = src.SkillID)
        WHEN MATCHED THEN
          UPDATE SET ProficiencyLevel = @Level, YearsOfExperience = @Years
        WHEN NOT MATCHED THEN
          INSERT (FreelancerID, SkillID, ProficiencyLevel, YearsOfExperience)
          VALUES (@FID, @SID, @Level, @Years);
      `);

    const skills = await pool.request().input('FID', sql.Int, req.user.freelancerId).query(`
      SELECT fs.SkillID, s.SkillName, c.CategoryName, fs.ProficiencyLevel, fs.YearsOfExperience
      FROM dbo.FreelancerSkill fs
      JOIN dbo.AISkill s ON s.SkillID = fs.SkillID
      JOIN dbo.AICategory c ON c.CategoryID = s.CategoryID
      WHERE fs.FreelancerID = @FID
      ORDER BY fs.YearsOfExperience DESC, s.SkillName
    `);
    res.status(201).json({ skills: skills.recordset });
  } catch (err) {
    next(err);
  }
});

// DELETE /api/profiles/freelancer/skills/:skillId
router.delete('/freelancer/skills/:skillId', requireAuth('Freelancer'), async (req, res, next) => {
  try {
    const skillId = Number(req.params.skillId);
    const pool = await getPool();
    await pool
      .request()
      .input('FID', sql.Int, req.user.freelancerId)
      .input('SID', sql.Int, skillId)
      .query(`DELETE FROM dbo.FreelancerSkill WHERE FreelancerID = @FID AND SkillID = @SID`);

    res.json({ deleted: true, skillId });
  } catch (err) {
    next(err);
  }
});

// PUT /api/profiles/client - update signed-in Client/Organization profile
router.put('/client', requireAuth('Client'), async (req, res, next) => {
  try {
    const { clientType, displayName, contactPerson, industry, country, companySize, website, avatarURL, description, phoneNumber } = req.body || {};
    if (!displayName || !contactPerson || !industry || !country) {
      return res.status(400).json({ error: 'Display name, contact person, industry, and country are required.' });
    }

    const pool = await getPool();
    await pool
      .request()
      .input('ID', sql.Int, req.user.clientId)
      .input('Type', sql.NVarChar(20), clientType || 'Organization')
      .input('Name', sql.NVarChar(120), displayName.trim())
      .input('Contact', sql.NVarChar(100), contactPerson.trim())
      .input('Industry', sql.NVarChar(60), industry.trim())
      .input('Country', sql.NVarChar(60), country.trim())
      .input('Size', sql.NVarChar(20), companySize || null)
      .input('Website', sql.NVarChar(255), website || null)
      .input('AvatarURL', sql.NVarChar(500), avatarURL ? String(avatarURL).trim() : null)
      .input('Desc', sql.NVarChar(1000), description || null)
      .query(`
        UPDATE dbo.Client
        SET ClientType = @Type, DisplayName = @Name, ContactPerson = @Contact,
            Industry = @Industry, Country = @Country, CompanySize = @Size,
            Website = @Website, AvatarURL = @AvatarURL, Description = @Desc
        WHERE ClientID = @ID
      `);

    if (phoneNumber !== undefined) {
      await pool
        .request()
        .input('UID', sql.Int, req.user.userId)
        .input('Phone', sql.NVarChar(20), phoneNumber || null)
        .query(`UPDATE dbo.PlatformUser SET PhoneNumber = @Phone WHERE UserID = @UID`);
    }

    const updated = await pool.request().input('ID', sql.Int, req.user.clientId).query(`
      SELECT * FROM dbo.vw_ClientProjectSummary WHERE ClientID = @ID
    `);
    res.json({ profile: updated.recordset[0] });
  } catch (err) {
    next(err);
  }
});

module.exports = router;
