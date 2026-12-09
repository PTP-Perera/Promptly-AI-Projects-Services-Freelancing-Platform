/**
 * NeuralHire - AI Projects & Services Freelancing Platform
 * Express REST API backed by Microsoft SQL Server (AIFreelancePlatformDB).
 */

require('dotenv').config();

const path = require('path');
const fs = require('fs');
const express = require('express');
const cors = require('cors');
const morgan = require('morgan');

const { getPool, formatSqlError, authMode } = require('./config/db');
const { attachUser } = require('./middleware/auth');

const authRoutes = require('./routes/auth');
const marketplaceRoutes = require('./routes/marketplace');
const workflowRoutes = require('./routes/workflows');
const profileRoutes = require('./routes/profiles');
const adminRoutes = require('./routes/admin');
const reportRoutes = require('./routes/reports');

const app = express();
const PORT = Number(process.env.PORT || 5000);

app.use(cors());
app.use(express.json({ limit: '2mb' }));
app.use(morgan('dev'));
app.use(attachUser);

// Health check verifying live SQL Server connectivity
app.get('/api/health', async (_req, res) => {
  try {
    const pool = await getPool();
    const check = await pool.request().query(`
      SELECT DB_NAME() AS DatabaseName, @@SERVERNAME AS ServerName, SYSDATETIME() AS ServerTime
    `);
    res.json({
      status: 'ok',
      authMode,
      database: check.recordset[0],
    });
  } catch (err) {
    const formatted = formatSqlError(err);
    res.status(503).json({ status: 'error', error: formatted.message });
  }
});

// Mount API route modules
app.use('/api/auth', authRoutes);
app.use('/api/marketplace', marketplaceRoutes);
app.use('/api/workflows', workflowRoutes);
app.use('/api/profiles', profileRoutes);
app.use('/api/admin', adminRoutes);
app.use('/api/reports', reportRoutes);

// Serve built frontend bundle when running in production / single-server mode
const frontendDist = path.resolve(__dirname, '../../frontend/dist');
if (fs.existsSync(frontendDist)) {
  app.use(express.static(frontendDist));
  app.get('*', (req, res, next) => {
    if (req.path.startsWith('/api')) return next();
    res.sendFile(path.join(frontendDist, 'index.html'));
  });
}

// 404 for unknown API paths
app.use('/api', (_req, res) => {
  res.status(404).json({ error: 'API endpoint not found.' });
});

// Centralized SQL + Express error handler
app.use((err, _req, res, _next) => {
  const formatted = formatSqlError(err);
  if (formatted.status >= 500) {
    console.error('[API Error]', err);
  }
  res.status(formatted.status).json({
    error: formatted.message,
    ...(formatted.sqlErrorNumber ? { sqlErrorNumber: formatted.sqlErrorNumber } : {}),
  });
});

const server = app.listen(PORT, () => {
  console.log(`Promptly API listening on http://localhost:${PORT} (SQL Auth Mode: ${authMode})`);
});

server.on('error', (err) => {
  if (err.code === 'EADDRINUSE') {
    console.error(`Port ${PORT} is already in use. Stop the existing server or set a different PORT in .env.`);
    process.exit(1);
  }
  throw err;
});
