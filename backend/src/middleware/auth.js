/**
 * Stateless HMAC-SHA256 authentication & RBAC middleware.
 *
 * Keeps the backend lightweight and dependency-free while enforcing
 * role-based access control across all four system user types:
 * Freelancer, Client, Admin, and Manager.
 */

const crypto = require('crypto');

const SECRET = process.env.AUTH_SECRET || 'neuralhire-pusl2019-coursework-secret-key';
const TOKEN_TTL_MS = 1000 * 60 * 60 * 24; // 24 hours

function base64UrlEncode(str) {
  return Buffer.from(str, 'utf8').toString('base64url');
}

function base64UrlDecode(str) {
  return Buffer.from(str, 'base64url').toString('utf8');
}

/**
 * Signs a session payload into a compact `<payload>.<signature>` token.
 */
function signToken(user) {
  const payload = {
    userId: user.UserID,
    email: user.Email,
    role: user.UserRole,
    freelancerId: user.FreelancerID || null,
    clientId: user.ClientID || null,
    staffId: user.StaffID || null,
    displayName: user.DisplayName,
    exp: Date.now() + TOKEN_TTL_MS,
  };
  const encoded = base64UrlEncode(JSON.stringify(payload));
  const signature = crypto.createHmac('sha256', SECRET).update(encoded).digest('base64url');
  return `${encoded}.${signature}`;
}

/**
 * Verifies signature and expiration, returning the decoded payload or null.
 */
function verifyToken(token) {
  if (!token || typeof token !== 'string' || !token.includes('.')) return null;
  const [encoded, signature] = token.split('.');
  const expected = crypto.createHmac('sha256', SECRET).update(encoded).digest('base64url');

  const sigBuf = Buffer.from(signature);
  const expBuf = Buffer.from(expected);
  if (sigBuf.length !== expBuf.length || !crypto.timingSafeEqual(sigBuf, expBuf)) {
    return null;
  }

  try {
    const payload = JSON.parse(base64UrlDecode(encoded));
    if (!payload.exp || Date.now() > payload.exp) return null;
    return payload;
  } catch {
    return null;
  }
}

/**
 * Attaches `req.user` when a valid Bearer token is present (non-blocking).
 */
function attachUser(req, _res, next) {
  const header = req.headers.authorization || '';
  if (header.startsWith('Bearer ')) {
    req.user = verifyToken(header.slice(7).trim());
  } else {
    req.user = null;
  }
  next();
}

/**
 * Requires an authenticated user, optionally restricted to specific roles.
 */
function requireAuth(...allowedRoles) {
  return (req, res, next) => {
    if (!req.user) {
      return res.status(401).json({ error: 'Authentication required. Please sign in.' });
    }
    if (allowedRoles.length > 0 && !allowedRoles.includes(req.user.role)) {
      return res.status(403).json({
        error: `Access restricted. Required role: ${allowedRoles.join(' or ')}.`,
      });
    }
    next();
  };
}

module.exports = {
  signToken,
  verifyToken,
  attachUser,
  requireAuth,
};
