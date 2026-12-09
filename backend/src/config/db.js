/**
 * Microsoft SQL Server connection pool manager.
 *
 * Supports two authentication strategies configured via `.env`:
 *  - DB_AUTH_MODE=windows : Windows Integrated Security (Trusted_Connection)
 *                           using `mssql/msnodesqlv8` + installed ODBC Driver.
 *  - DB_AUTH_MODE=sql     : Standard SQL Server login (DB_USER / DB_PASSWORD)
 *                           using `mssql` (tedious).
 *
 * Also maps T-SQL THROW errors (50xxx) and constraint violations (2627/547)
 * into clean HTTP status codes and readable client messages.
 */

const authMode = (process.env.DB_AUTH_MODE || 'windows').toLowerCase();
const sql = authMode === 'windows' ? require('mssql/msnodesqlv8') : require('mssql');

let poolPromise = null;

function buildConfig() {
  const server = process.env.DB_SERVER || 'localhost';
  const database = process.env.DB_DATABASE || 'AIFreelancePlatformDB';

  if (authMode === 'windows') {
    const driver = process.env.DB_ODBC_DRIVER || 'ODBC Driver 18 for SQL Server';
    return {
      connectionString:
        `Driver={${driver}};Server=${server};Database=${database};` +
        'Trusted_Connection=Yes;TrustServerCertificate=Yes;',
      pool: { max: 15, min: 1, idleTimeoutMillis: 30000 },
    };
  }

  return {
    server,
    port: Number(process.env.DB_PORT || 1433),
    database,
    user: process.env.DB_USER,
    password: process.env.DB_PASSWORD,
    options: {
      encrypt: process.env.DB_ENCRYPT === 'true',
      trustServerCertificate: process.env.DB_TRUST_CERT !== 'false',
    },
    pool: { max: 15, min: 1, idleTimeoutMillis: 30000 },
  };
}

/**
 * Returns a singleton connected SQL Server pool.
 * Re-attempts cleanly if an earlier startup connection failed.
 */
async function getPool() {
  if (!poolPromise) {
    const config = buildConfig();
    poolPromise = new sql.ConnectionPool(config)
      .connect()
      .then((pool) => {
        pool.on('error', (err) => {
          console.error('[SQL Pool Error]', err.message);
          poolPromise = null;
        });
        return pool;
      })
      .catch((err) => {
        poolPromise = null;
        throw err;
      });
  }
  return poolPromise;
}

/**
 * Translates SQL Server errors (custom THROW 50xxx, CHECK/FK/UNIQUE constraints)
 * into user-friendly HTTP responses so Express error middleware never leaks stack traces.
 */
function formatSqlError(err) {
  const num = err?.number || err?.originalError?.info?.number || err?.originalError?.number;
  const rawMessage =
    err?.originalError?.info?.message ||
    err?.originalError?.message ||
    err?.message ||
    'Database operation failed.';

  // Strip ODBC driver prefix e.g. "[Microsoft][ODBC Driver 18 for SQL Server][SQL Server]"
  const cleanMessage = rawMessage.replace(/^(\[[^\]]+\])+\s*/, '').trim();

  // Custom T-SQL THROW errors defined in our triggers and stored procedures (50000–50999)
  if (num >= 50000 && num < 51000) {
    const status = num === 50100 ? 401 : num === 50101 ? 403 : 400;
    return { status, message: cleanMessage, sqlErrorNumber: num };
  }

  // Unique constraint / duplicate key violations
  if (num === 2627 || num === 2601) {
    return { status: 409, message: 'A duplicate record already exists for this entry.', detail: cleanMessage };
  }

  // Foreign key / CHECK constraint violations
  if (num === 547) {
    return {
      status: 400,
      message: 'Input violates a database integrity or reference constraint.',
      detail: cleanMessage,
    };
  }

  // Fallback for unexpected database / connection failures
  return {
    status: 500,
    message: cleanMessage || 'Internal database error.',
  };
}

module.exports = {
  sql,
  getPool,
  formatSqlError,
  authMode,
};
