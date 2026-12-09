/**
 * Transactional Freelancing Workflows:
 *  - Proposals (`sp_SubmitProposal`, shortlist/withdraw)
 *  - Project Assignments (`sp_AssignFreelancer` -> trg_Assignment_AfterInsert,
 *    `sp_UpdateAssignmentProgress` -> trg_Assignment_AfterUpdate)
 *  - Payments (`sp_RecordPayment` -> trg_Payment_SyncAssignmentBalance,
 *    live fee preview via `fn_CalculatePlatformFee`)
 *  - Mutual Reviews (`sp_SubmitReview` -> trg_Review_ValidateAssignment)
 */

const express = require('express');
const { sql, getPool } = require('../config/db');
const { requireAuth } = require('../middleware/auth');

const router = express.Router();

// GET /api/workflows/proposals - scoped by role or query filters
router.get('/proposals', requireAuth(), async (req, res, next) => {
  try {
    const { projectId, freelancerId, clientId } = req.query;
    const pool = await getPool();
    const request = pool.request();
    const conditions = ['1 = 1'];

    if (req.user.role === 'Freelancer') {
      request.input('FreelancerID', sql.Int, req.user.freelancerId);
      conditions.push('p.FreelancerID = @FreelancerID');
    } else if (req.user.role === 'Client') {
      request.input('ClientID', sql.Int, req.user.clientId);
      conditions.push('pj.ClientID = @ClientID');
    } else {
      if (freelancerId) {
        request.input('FreelancerID', sql.Int, Number(freelancerId));
        conditions.push('p.FreelancerID = @FreelancerID');
      }
      if (clientId) {
        request.input('ClientID', sql.Int, Number(clientId));
        conditions.push('pj.ClientID = @ClientID');
      }
    }

    if (projectId) {
      request.input('ProjectID', sql.Int, Number(projectId));
      conditions.push('p.ProjectID = @ProjectID');
    }

    const result = await request.query(`
      SELECT p.ProposalID, p.ProjectID, p.FreelancerID, p.CoverLetter, p.BidAmount,
             p.EstimatedDays, p.ProposalStatus, p.SubmittedAt,
             pj.Title AS ProjectTitle, pj.ProjectStatus, pj.BudgetMin, pj.BudgetMax,
             c.DisplayName AS ClientName,
             f.FirstName + N' ' + f.LastName AS FreelancerName, f.ProfessionalTitle, f.IsVerified,
             dbo.fn_GetFreelancerAvgRating(f.FreelancerID) AS AvgRating,
             dbo.fn_GetFreelancerSkillMatch(f.FreelancerID, p.ProjectID) AS SkillMatchPercent
      FROM dbo.Proposal p
      JOIN dbo.Project pj   ON pj.ProjectID = p.ProjectID
      JOIN dbo.Client c     ON c.ClientID = pj.ClientID
      JOIN dbo.Freelancer f ON f.FreelancerID = p.FreelancerID
      WHERE ${conditions.join(' AND ')}
      ORDER BY p.SubmittedAt DESC
    `);

    res.json({ proposals: result.recordset });
  } catch (err) {
    next(err);
  }
});

// POST /api/workflows/proposals - Freelancer submits proposal via sp_SubmitProposal
router.post('/proposals', requireAuth('Freelancer', 'Admin'), async (req, res, next) => {
  try {
    const { projectId, coverLetter, bidAmount, estimatedDays, freelancerId } = req.body || {};
    const ownerId = req.user.role === 'Admin' && freelancerId ? Number(freelancerId) : req.user.freelancerId;

    if (!ownerId || !projectId || !coverLetter || !bidAmount || !estimatedDays) {
      return res.status(400).json({ error: 'Project, cover letter, bid amount, and estimated days are required.' });
    }

    const pool = await getPool();
    const result = await pool
      .request()
      .input('ProjectID', sql.Int, Number(projectId))
      .input('FreelancerID', sql.Int, ownerId)
      .input('CoverLetter', sql.NVarChar(2000), coverLetter.trim())
      .input('BidAmount', sql.Decimal(12, 2), Number(bidAmount))
      .input('EstimatedDays', sql.SmallInt, Number(estimatedDays))
      .execute('dbo.sp_SubmitProposal');

    res.status(201).json({ proposal: result.recordset[0] });
  } catch (err) {
    next(err);
  }
});

// PATCH /api/workflows/proposals/:id/status - Client shortlists/rejects or Freelancer withdraws
router.patch('/proposals/:id/status', requireAuth('Client', 'Freelancer', 'Admin'), async (req, res, next) => {
  try {
    const id = Number(req.params.id);
    const { proposalStatus } = req.body || {};
    const allowed = ['Shortlisted', 'Rejected', 'Withdrawn', 'Pending'];
    if (!allowed.includes(proposalStatus)) {
      return res.status(400).json({ error: `Status must be one of: ${allowed.join(', ')}` });
    }

    const pool = await getPool();
    const info = await pool.request().input('ID', sql.Int, id).query(`
      SELECT p.FreelancerID, p.ProposalStatus, pj.ClientID
      FROM dbo.Proposal p JOIN dbo.Project pj ON pj.ProjectID = p.ProjectID
      WHERE p.ProposalID = @ID
    `);
    if (!info.recordset[0]) return res.status(404).json({ error: 'Proposal not found.' });

    const row = info.recordset[0];
    if (req.user.role === 'Freelancer') {
      if (row.FreelancerID !== req.user.freelancerId || proposalStatus !== 'Withdrawn') {
        return res.status(403).json({ error: 'Freelancers can only withdraw their own proposals.' });
      }
    } else if (req.user.role === 'Client') {
      if (row.ClientID !== req.user.clientId || !['Shortlisted', 'Rejected', 'Pending'].includes(proposalStatus)) {
        return res.status(403).json({ error: 'Clients can only shortlist or reject proposals on their projects.' });
      }
    }

    await pool
      .request()
      .input('ID', sql.Int, id)
      .input('Status', sql.NVarChar(20), proposalStatus)
      .query(`UPDATE dbo.Proposal SET ProposalStatus = @Status WHERE ProposalID = @ID`);

    res.json({ proposalId: id, proposalStatus });
  } catch (err) {
    next(err);
  }
});

// GET /api/workflows/assignments - queries vw_ProjectPaymentSummary + review flags
router.get('/assignments', requireAuth(), async (req, res, next) => {
  try {
    const pool = await getPool();
    const request = pool.request();
    const conditions = ['1 = 1'];

    if (req.user.role === 'Freelancer') {
      request.input('FreelancerID', sql.Int, req.user.freelancerId);
      conditions.push('v.FreelancerID = @FreelancerID');
    } else if (req.user.role === 'Client') {
      request.input('ClientID', sql.Int, req.user.clientId);
      conditions.push('v.ClientID = @ClientID');
    }

    const result = await request.query(`
      SELECT v.*,
             CASE WHEN EXISTS (SELECT 1 FROM dbo.Review r WHERE r.AssignmentID = v.AssignmentID AND r.ReviewerRole = N'Client') THEN 1 ELSE 0 END AS ClientReviewed,
             CASE WHEN EXISTS (SELECT 1 FROM dbo.Review r WHERE r.AssignmentID = v.AssignmentID AND r.ReviewerRole = N'Freelancer') THEN 1 ELSE 0 END AS FreelancerReviewed
      FROM dbo.vw_ProjectPaymentSummary v
      WHERE ${conditions.join(' AND ')}
      ORDER BY CASE v.AssignmentStatus WHEN N'Active' THEN 1 WHEN N'Completed' THEN 2 ELSE 3 END,
               v.AssignmentID DESC
    `);

    res.json({ assignments: result.recordset });
  } catch (err) {
    next(err);
  }
});

// POST /api/workflows/assignments - Client accepts proposal & assigns freelancer via sp_AssignFreelancer
router.post('/assignments', requireAuth('Client', 'Admin'), async (req, res, next) => {
  try {
    const { proposalId, agreedAmount, dueDate } = req.body || {};
    if (!proposalId) {
      return res.status(400).json({ error: 'proposalId is required.' });
    }

    const pool = await getPool();
    if (req.user.role === 'Client') {
      const check = await pool.request().input('PID', sql.Int, Number(proposalId)).query(`
        SELECT pj.ClientID FROM dbo.Proposal p JOIN dbo.Project pj ON pj.ProjectID = p.ProjectID WHERE p.ProposalID = @PID
      `);
      if (!check.recordset[0]) return res.status(404).json({ error: 'Proposal not found.' });
      if (check.recordset[0].ClientID !== req.user.clientId) {
        return res.status(403).json({ error: 'You can only assign freelancers to your own projects.' });
      }
    }

    const result = await pool
      .request()
      .input('ProposalID', sql.Int, Number(proposalId))
      .input('AgreedAmount', sql.Decimal(12, 2), agreedAmount ? Number(agreedAmount) : null)
      .input('DueDate', sql.Date, dueDate ? new Date(dueDate) : null)
      .execute('dbo.sp_AssignFreelancer');

    res.status(201).json({ assignment: result.recordset[0] });
  } catch (err) {
    next(err);
  }
});

// PATCH /api/workflows/assignments/:id - update progress or mark Completed/Terminated
router.patch('/assignments/:id', requireAuth('Freelancer', 'Client', 'Admin'), async (req, res, next) => {
  try {
    const id = Number(req.params.id);
    const { progressPercent, assignmentStatus } = req.body || {};
    const pool = await getPool();

    const ownerRes = await pool.request().input('ID', sql.Int, id).query(`
      SELECT ClientID, FreelancerID FROM dbo.vw_ProjectPaymentSummary WHERE AssignmentID = @ID
    `);
    if (!ownerRes.recordset[0]) return res.status(404).json({ error: 'Assignment not found.' });

    const { ClientID, FreelancerID } = ownerRes.recordset[0];
    if (req.user.role === 'Freelancer' && FreelancerID !== req.user.freelancerId) {
      return res.status(403).json({ error: 'You can only update your own assigned projects.' });
    }
    if (req.user.role === 'Client' && ClientID !== req.user.clientId) {
      return res.status(403).json({ error: 'You can only update assignments for your own projects.' });
    }

    const result = await pool
      .request()
      .input('AssignmentID', sql.Int, id)
      .input('ProgressPercent', sql.TinyInt, progressPercent !== undefined && progressPercent !== null ? Number(progressPercent) : null)
      .input('AssignmentStatus', sql.NVarChar(20), assignmentStatus || null)
      .execute('dbo.sp_UpdateAssignmentProgress');

    res.json({ assignment: result.recordset[0] });
  } catch (err) {
    next(err);
  }
});

// GET /api/workflows/payments/fee-preview?amount=5000 - invokes UDF fn_CalculatePlatformFee live!
router.get('/payments/fee-preview', async (req, res, next) => {
  try {
    const amount = Number(req.query.amount || 0);
    const pool = await getPool();
    const result = await pool
      .request()
      .input('Amount', sql.Decimal(12, 2), amount)
      .query(`
        SELECT @Amount AS Amount,
               dbo.fn_CalculatePlatformFee(@Amount) AS PlatformFee,
               @Amount - dbo.fn_CalculatePlatformFee(@Amount) AS FreelancerPayout
      `);
    res.json(result.recordset[0]);
  } catch (err) {
    next(err);
  }
});

// GET /api/workflows/payments - payment ledger scoped by role
router.get('/payments', requireAuth(), async (req, res, next) => {
  try {
    const pool = await getPool();
    const request = pool.request();
    const conditions = ['1 = 1'];

    if (req.user.role === 'Freelancer') {
      request.input('FreelancerID', sql.Int, req.user.freelancerId);
      conditions.push('p.FreelancerID = @FreelancerID');
    } else if (req.user.role === 'Client') {
      request.input('ClientID', sql.Int, req.user.clientId);
      conditions.push('pj.ClientID = @ClientID');
    }

    const result = await request.query(`
      SELECT py.PaymentID, py.AssignmentID, py.Amount, py.PlatformFee, py.FreelancerPayout,
             py.PaymentMethod, py.TransactionRef, py.PaymentStatus, py.PaymentDate, py.Notes,
             pj.ProjectID, pj.Title AS ProjectTitle,
             c.DisplayName AS ClientName,
             f.FirstName + N' ' + f.LastName AS FreelancerName,
             a.AgreedAmount, a.AmountPaid, a.OutstandingAmount, a.PaymentStatus AS AssignmentPaymentStatus
      FROM dbo.Payment py
      JOIN dbo.ProjectAssignment a ON a.AssignmentID = py.AssignmentID
      JOIN dbo.Proposal p          ON p.ProposalID = a.ProposalID
      JOIN dbo.Project pj          ON pj.ProjectID = p.ProjectID
      JOIN dbo.Client c            ON c.ClientID = pj.ClientID
      JOIN dbo.Freelancer f        ON f.FreelancerID = p.FreelancerID
      WHERE ${conditions.join(' AND ')}
      ORDER BY py.PaymentDate DESC, py.PaymentID DESC
    `);

    res.json({ payments: result.recordset });
  } catch (err) {
    next(err);
  }
});

// POST /api/workflows/payments - Client/Admin records payment via sp_RecordPayment
router.post('/payments', requireAuth('Client', 'Admin'), async (req, res, next) => {
  try {
    const { assignmentId, amount, paymentMethod, transactionRef, paymentStatus, notes } = req.body || {};
    if (!assignmentId || !amount || !paymentMethod) {
      return res.status(400).json({ error: 'Assignment, amount, and payment method are required.' });
    }

    const pool = await getPool();
    if (req.user.role === 'Client') {
      const check = await pool.request().input('AID', sql.Int, Number(assignmentId)).query(`
        SELECT ClientID FROM dbo.vw_ProjectPaymentSummary WHERE AssignmentID = @AID
      `);
      if (!check.recordset[0]) return res.status(404).json({ error: 'Assignment not found.' });
      if (check.recordset[0].ClientID !== req.user.clientId) {
        return res.status(403).json({ error: 'You can only make payments for your own projects.' });
      }
    }

    const result = await pool
      .request()
      .input('AssignmentID', sql.Int, Number(assignmentId))
      .input('Amount', sql.Decimal(12, 2), Number(amount))
      .input('PaymentMethod', sql.NVarChar(20), paymentMethod)
      .input('TransactionRef', sql.NVarChar(50), transactionRef || null)
      .input('PaymentStatus', sql.NVarChar(20), paymentStatus || 'Completed')
      .input('Notes', sql.NVarChar(255), notes || null)
      .execute('dbo.sp_RecordPayment');

    res.status(201).json({ payment: result.recordset[0] });
  } catch (err) {
    next(err);
  }
});

// PATCH /api/workflows/payments/:id/status - Admin settles Pending or refunds Completed payment (fires trigger!)
router.patch('/payments/:id/status', requireAuth('Admin'), async (req, res, next) => {
  try {
    const id = Number(req.params.id);
    const { paymentStatus } = req.body || {};
    if (!['Pending', 'Completed', 'Failed', 'Refunded'].includes(paymentStatus)) {
      return res.status(400).json({ error: 'Invalid payment status.' });
    }

    const pool = await getPool();
    await pool
      .request()
      .input('ID', sql.Int, id)
      .input('Status', sql.NVarChar(20), paymentStatus)
      .query(`UPDATE dbo.Payment SET PaymentStatus = @Status WHERE PaymentID = @ID`);

    const updated = await pool.request().input('ID', sql.Int, id).query(`
      SELECT py.*, a.AmountPaid, a.OutstandingAmount, a.PaymentStatus AS AssignmentPaymentStatus
      FROM dbo.Payment py JOIN dbo.ProjectAssignment a ON a.AssignmentID = py.AssignmentID
      WHERE py.PaymentID = @ID
    `);
    res.json({ payment: updated.recordset[0] });
  } catch (err) {
    next(err);
  }
});

// GET /api/workflows/reviews - lists platform reviews
router.get('/reviews', async (req, res, next) => {
  try {
    const { freelancerId, clientId } = req.query;
    const pool = await getPool();
    const request = pool.request();
    const conditions = ['1 = 1'];

    if (freelancerId) {
      request.input('FreelancerID', sql.Int, Number(freelancerId));
      conditions.push('p.FreelancerID = @FreelancerID');
    }
    if (clientId) {
      request.input('ClientID', sql.Int, Number(clientId));
      conditions.push('pj.ClientID = @ClientID');
    }

    const result = await request.query(`
      SELECT r.ReviewID, r.AssignmentID, r.ReviewerRole, r.Rating, r.Comment, r.ReviewDate,
             pj.ProjectID, pj.Title AS ProjectTitle,
             c.ClientID, c.DisplayName AS ClientName,
             f.FreelancerID, f.FirstName + N' ' + f.LastName AS FreelancerName
      FROM dbo.Review r
      JOIN dbo.ProjectAssignment a ON a.AssignmentID = r.AssignmentID
      JOIN dbo.Proposal p          ON p.ProposalID = a.ProposalID
      JOIN dbo.Project pj          ON pj.ProjectID = p.ProjectID
      JOIN dbo.Client c            ON c.ClientID = pj.ClientID
      JOIN dbo.Freelancer f        ON f.FreelancerID = p.FreelancerID
      WHERE ${conditions.join(' AND ')}
      ORDER BY r.ReviewDate DESC
    `);
    res.json({ reviews: result.recordset });
  } catch (err) {
    next(err);
  }
});

// POST /api/workflows/reviews - submits review via sp_SubmitReview (validated by trg_Review_ValidateAssignment)
router.post('/reviews', requireAuth('Client', 'Freelancer'), async (req, res, next) => {
  try {
    const { assignmentId, rating, comment } = req.body || {};
    if (!assignmentId || !rating) {
      return res.status(400).json({ error: 'Assignment and rating (1-5) are required.' });
    }

    const pool = await getPool();
    const ownerRes = await pool.request().input('AID', sql.Int, Number(assignmentId)).query(`
      SELECT ClientID, FreelancerID FROM dbo.vw_ProjectPaymentSummary WHERE AssignmentID = @AID
    `);
    if (!ownerRes.recordset[0]) return res.status(404).json({ error: 'Assignment not found.' });

    const { ClientID, FreelancerID } = ownerRes.recordset[0];
    if (req.user.role === 'Client' && ClientID !== req.user.clientId) {
      return res.status(403).json({ error: 'You can only review assignments on your own projects.' });
    }
    if (req.user.role === 'Freelancer' && FreelancerID !== req.user.freelancerId) {
      return res.status(403).json({ error: 'You can only review clients for assignments you completed.' });
    }

    const result = await pool
      .request()
      .input('AssignmentID', sql.Int, Number(assignmentId))
      .input('ReviewerRole', sql.NVarChar(20), req.user.role)
      .input('Rating', sql.TinyInt, Number(rating))
      .input('Comment', sql.NVarChar(1000), comment ? comment.trim() : null)
      .execute('dbo.sp_SubmitReview');

    res.status(201).json({ review: result.recordset[0] });
  } catch (err) {
    next(err);
  }
});

// POST /api/workflows/services/:id/order - Client directly purchases/orders an AI Service via sp_OrderAIService
router.post('/services/:id/order', requireAuth('Client', 'Admin'), async (req, res, next) => {
  try {
    const serviceId = Number(req.params.id);
    if (!Number.isInteger(serviceId) || serviceId <= 0) {
      return res.status(400).json({ error: 'Invalid service ID.' });
    }

    const { orderNotes, payNow = true, paymentMethod = 'Stripe', clientId } = req.body || {};
    const ownerClientId = req.user.role === 'Admin' && clientId ? Number(clientId) : req.user.clientId;
    if (!ownerClientId) {
      return res.status(400).json({ error: 'A valid client account is required to purchase a service.' });
    }

    const pool = await getPool();
    const result = await pool
      .request()
      .input('ClientID', sql.Int, ownerClientId)
      .input('ServiceID', sql.Int, serviceId)
      .input('OrderNotes', sql.NVarChar(1000), orderNotes ? String(orderNotes).trim() : null)
      .input('PayNow', sql.Bit, payNow ? 1 : 0)
      .input('PaymentMethod', sql.NVarChar(20), paymentMethod || 'Stripe')
      .execute('dbo.sp_OrderAIService');

    res.status(201).json({ order: result.recordset[0] });
  } catch (err) {
    next(err);
  }
});

module.exports = router;
