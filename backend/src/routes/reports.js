/**
 * Manager / Decision Maker Reporting & Analytics routes.
 * Executes stored procedures (`sp_GeneratePlatformDashboardReport`,
 * `sp_GenerateRevenueReport`, `sp_GenerateProjectReport`) and queries
 * reporting views directly in SQL Server.
 */

const express = require('express');
const { sql, getPool } = require('../config/db');
const { requireAuth } = require('../middleware/auth');

const router = express.Router();

// GET /api/reports/public-stats - lightweight KPI banner for landing hero
router.get('/public-stats', async (_req, res, next) => {
  try {
    const pool = await getPool();
    const result = await pool.request().execute('dbo.sp_GeneratePlatformDashboardReport');
    res.json({
      kpis: result.recordsets[0][0],
      categories: result.recordsets[1],
    });
  } catch (err) {
    next(err);
  }
});

// GET /api/reports/dashboard - Manager & Admin executive analytics report
router.get('/dashboard', requireAuth('Manager', 'Admin'), async (_req, res, next) => {
  try {
    const pool = await getPool();
    const result = await pool.request().execute('dbo.sp_GeneratePlatformDashboardReport');
    res.json({
      kpis: result.recordsets[0][0],
      byCategory: result.recordsets[1],
      monthlyRevenue: result.recordsets[2],
      topFreelancers: result.recordsets[3],
      topClients: result.recordsets[4],
    });
  } catch (err) {
    next(err);
  }
});

// GET /api/reports/revenue - executes sp_GenerateRevenueReport
router.get('/revenue', requireAuth('Manager', 'Admin'), async (req, res, next) => {
  try {
    const { startDate, endDate, categoryId } = req.query;
    const pool = await getPool();
    const result = await pool
      .request()
      .input('StartDate', sql.Date, startDate ? new Date(startDate) : null)
      .input('EndDate', sql.Date, endDate ? new Date(endDate) : null)
      .input('CategoryID', sql.Int, categoryId ? Number(categoryId) : null)
      .execute('dbo.sp_GenerateRevenueReport');

    res.json({
      summary: result.recordsets[0][0],
      transactions: result.recordsets[1],
    });
  } catch (err) {
    next(err);
  }
});

// GET /api/reports/projects - executes sp_GenerateProjectReport
router.get('/projects', requireAuth('Manager', 'Admin'), async (req, res, next) => {
  try {
    const { status, categoryId, clientId } = req.query;
    const pool = await getPool();
    const result = await pool
      .request()
      .input('ProjectStatus', sql.NVarChar(20), status ? String(status) : null)
      .input('CategoryID', sql.Int, categoryId ? Number(categoryId) : null)
      .input('ClientID', sql.Int, clientId ? Number(clientId) : null)
      .execute('dbo.sp_GenerateProjectReport');

    res.json({ projects: result.recordset });
  } catch (err) {
    next(err);
  }
});

// GET /api/reports/sql-objects - live SQL Server catalog introspection for coursework demo
router.get('/sql-objects', async (_req, res, next) => {
  try {
    const pool = await getPool();
    const [tables, views, triggers, funcs, procs] = await Promise.all([
      pool.request().query(`SELECT name FROM sys.tables ORDER BY name`),
      pool.request().query(`SELECT name FROM sys.views ORDER BY name`),
      pool.request().query(`SELECT name, OBJECT_NAME(parent_id) AS TableName FROM sys.triggers WHERE is_ms_shipped = 0 ORDER BY name`),
      pool.request().query(`SELECT name, type_desc FROM sys.objects WHERE type IN ('FN','IF','TF') AND is_ms_shipped = 0 ORDER BY name`),
      pool.request().query(`SELECT name FROM sys.procedures WHERE is_ms_shipped = 0 ORDER BY name`),
    ]);

    res.json({
      database: process.env.DB_DATABASE || 'AIFreelancePlatformDB',
      tables: tables.recordset,
      views: views.recordset,
      triggers: triggers.recordset,
      functions: funcs.recordset,
      procedures: procs.recordset,
    });
  } catch (err) {
    next(err);
  }
});

module.exports = router;
