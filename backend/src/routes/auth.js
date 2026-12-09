/**
 * Authentication & registration routes.
 * Delegates credential hashing and atomic multi-table registration
 * directly to T-SQL stored procedures (`sp_AuthenticateUser`,
 * `sp_RegisterFreelancer`, `sp_RegisterClient`).
 */

const express = require('express');
const { sql, getPool } = require('../config/db');
const { signToken, requireAuth } = require('../middleware/auth');

const router = express.Router();

// POST /api/auth/login
router.post('/login', async (req, res, next) => {
  try {
    const { email, password } = req.body || {};
    if (!email || !password) {
      return res.status(400).json({ error: 'Email and password are required.' });
    }

    const pool = await getPool();
    const result = await pool
      .request()
      .input('Email', sql.NVarChar(150), email.trim())
      .input('Password', sql.NVarChar(128), password)
      .execute('dbo.sp_AuthenticateUser');

    const user = result.recordset[0];
    if (!user) {
      return res.status(401).json({ error: 'Invalid credentials.' });
    }

    const token = signToken(user);
    res.json({ token, user });
  } catch (err) {
    next(err);
  }
});

// POST /api/auth/register/freelancer
router.post('/register/freelancer', async (req, res, next) => {
  try {
    const {
      email,
      password,
      phoneNumber,
      firstName,
      lastName,
      professionalTitle,
      bio,
      hourlyRate,
      experienceYears,
      country,
      portfolioURL,
      skills,
    } = req.body || {};

    if (!email || !password || !firstName || !lastName || !professionalTitle || !hourlyRate || !country) {
      return res.status(400).json({
        error: 'Email, password, first name, last name, title, hourly rate, and country are required.',
      });
    }
    if (String(password).length < 6) {
      return res.status(400).json({ error: 'Password must be at least 6 characters.' });
    }

    const pool = await getPool();
    await pool
      .request()
      .input('Email', sql.NVarChar(150), email.trim())
      .input('Password', sql.NVarChar(128), password)
      .input('PhoneNumber', sql.NVarChar(20), phoneNumber || null)
      .input('FirstName', sql.NVarChar(50), firstName.trim())
      .input('LastName', sql.NVarChar(50), lastName.trim())
      .input('ProfessionalTitle', sql.NVarChar(120), professionalTitle.trim())
      .input('Bio', sql.NVarChar(1000), bio || null)
      .input('HourlyRate', sql.Decimal(10, 2), Number(hourlyRate))
      .input('ExperienceYears', sql.TinyInt, Number(experienceYears || 0))
      .input('Country', sql.NVarChar(60), country.trim())
      .input('PortfolioURL', sql.NVarChar(255), portfolioURL || null)
      .input('SkillsJson', sql.NVarChar(sql.MAX), Array.isArray(skills) ? JSON.stringify(skills) : null)
      .execute('dbo.sp_RegisterFreelancer');

    // Immediately authenticate the newly created user to issue a session token
    const authResult = await pool
      .request()
      .input('Email', sql.NVarChar(150), email.trim())
      .input('Password', sql.NVarChar(128), password)
      .execute('dbo.sp_AuthenticateUser');

    const user = authResult.recordset[0];
    res.status(201).json({ token: signToken(user), user });
  } catch (err) {
    next(err);
  }
});

// POST /api/auth/register/client
router.post('/register/client', async (req, res, next) => {
  try {
    const {
      email,
      password,
      phoneNumber,
      clientType,
      displayName,
      contactPerson,
      industry,
      country,
      companySize,
      website,
      description,
    } = req.body || {};

    if (!email || !password || !displayName || !contactPerson || !industry || !country) {
      return res.status(400).json({
        error: 'Email, password, organization/client name, contact person, industry, and country are required.',
      });
    }
    if (String(password).length < 6) {
      return res.status(400).json({ error: 'Password must be at least 6 characters.' });
    }

    const pool = await getPool();
    await pool
      .request()
      .input('Email', sql.NVarChar(150), email.trim())
      .input('Password', sql.NVarChar(128), password)
      .input('PhoneNumber', sql.NVarChar(20), phoneNumber || null)
      .input('ClientType', sql.NVarChar(20), clientType || 'Organization')
      .input('DisplayName', sql.NVarChar(120), displayName.trim())
      .input('ContactPerson', sql.NVarChar(100), contactPerson.trim())
      .input('Industry', sql.NVarChar(60), industry.trim())
      .input('Country', sql.NVarChar(60), country.trim())
      .input('CompanySize', sql.NVarChar(20), companySize || null)
      .input('Website', sql.NVarChar(255), website || null)
      .input('Description', sql.NVarChar(1000), description || null)
      .execute('dbo.sp_RegisterClient');

    const authResult = await pool
      .request()
      .input('Email', sql.NVarChar(150), email.trim())
      .input('Password', sql.NVarChar(128), password)
      .execute('dbo.sp_AuthenticateUser');

    const user = authResult.recordset[0];
    res.status(201).json({ token: signToken(user), user });
  } catch (err) {
    next(err);
  }
});

// GET /api/auth/me - returns fresh profile from SQL Server for the active session
router.get('/me', requireAuth(), async (req, res, next) => {
  try {
    const pool = await getPool();
    const result = await pool
      .request()
      .input('UserID', sql.Int, req.user.userId)
      .query(`
        SELECT u.UserID, u.Email, u.UserRole, u.AccountStatus, u.PhoneNumber,
               u.CreatedAt, u.LastLoginAt,
               f.FreelancerID, c.ClientID, s.StaffID,
               COALESCE(f.FirstName + N' ' + f.LastName, c.DisplayName, s.FullName) AS DisplayName,
               COALESCE(f.ProfessionalTitle, c.Industry, s.JobTitle) AS Subtitle,
               COALESCE(f.AvatarURL, c.AvatarURL) AS AvatarURL
        FROM dbo.PlatformUser u
        LEFT JOIN dbo.Freelancer f ON f.UserID = u.UserID
        LEFT JOIN dbo.Client c     ON c.UserID = u.UserID
        LEFT JOIN dbo.Staff s      ON s.UserID = u.UserID
        WHERE u.UserID = @UserID
      `);

    if (!result.recordset[0]) {
      return res.status(404).json({ error: 'User account not found.' });
    }
    res.json({ user: result.recordset[0] });
  } catch (err) {
    next(err);
  }
});

// GET /api/auth/demo-accounts - lists featured active accounts for quick role switching
router.get('/demo-accounts', async (_req, res, next) => {
  try {
    const pool = await getPool();
    const result = await pool.request().query(`
      SELECT u.UserID, u.Email, u.UserRole,
             COALESCE(f.FirstName + N' ' + f.LastName, c.DisplayName, s.FullName) AS DisplayName,
             COALESCE(f.ProfessionalTitle, c.Industry, s.JobTitle) AS Subtitle,
             COALESCE(f.AvatarURL, c.AvatarURL) AS AvatarURL
      FROM dbo.PlatformUser u
      LEFT JOIN dbo.Freelancer f ON f.UserID = u.UserID
      LEFT JOIN dbo.Client c     ON c.UserID = u.UserID
      LEFT JOIN dbo.Staff s      ON s.UserID = u.UserID
      WHERE u.AccountStatus = N'Active'
        AND u.Email IN (
          N'maya.patel@neuralhire.ai',
          N'liam.oconnor@neuralhire.ai',
          N'cto@finpulse.io',
          N'ai-ops@medisight.health',
          N'product@lexbridge.legal',
          N'admin@neuralhire.ai',
          N'manager@neuralhire.ai'
        )
      ORDER BY CASE u.UserRole
                 WHEN N'Client' THEN 1
                 WHEN N'Freelancer' THEN 2
                 WHEN N'Admin' THEN 3
                 ELSE 4 END, u.UserID
    `);
    res.json({ accounts: result.recordset, demoPassword: 'Password@123' });
  } catch (err) {
    next(err);
  }
});

module.exports = router;
