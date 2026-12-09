import React, { useEffect, useState } from 'react';
import {
  X,
  CheckCircle2,
  Clock,
  DollarSign,
  FileCheck2,
  Send,
  Star,
  History,
  BadgeCheck,
  UserCheck,
} from 'lucide-react';
import { apiFetch, formatMoney, formatDate } from '../api/client';
import Avatar from './Avatar';

const STATUS_BADGE = {
  Open: 'badge-emerald',
  'In Progress': 'badge-sky',
  Completed: 'badge-accent',
  Cancelled: 'badge-rose',
  'On Hold': 'badge-amber',
};

const PRIORITY_BADGE = {
  Critical: 'badge-rose',
  High: 'badge-amber',
  Medium: 'badge-sky',
  Low: 'badge-neutral',
};

export default function ProjectDetailModal({ projectId, user, onClose, onMutated, notify }) {
  const [data, setData] = useState(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);

  // Proposal form (for Freelancers)
  const [bidAmount, setBidAmount] = useState('');
  const [estimatedDays, setEstimatedDays] = useState('30');
  const [coverLetter, setCoverLetter] = useState('');

  async function load() {
    setLoading(true);
    setError('');
    try {
      const res = await apiFetch(`/api/marketplace/projects/${projectId}`);
      setData(res);
      if (res.project && !bidAmount) {
        setBidAmount(String(Math.round((Number(res.project.BudgetMin) + Number(res.project.BudgetMax)) / 2)));
      }
    } catch (err) {
      setError(err.message);
    } finally {
      setLoading(false);
    }
  }

  useEffect(() => {
    load();
  }, [projectId]);

  const project = data?.project;
  const isOwnerClient = user?.UserRole === 'Client' && user?.ClientID === project?.ClientID;
  const canManage = isOwnerClient || user?.UserRole === 'Admin';
  const isFreelancer = user?.UserRole === 'Freelancer';
  const alreadyBid = isFreelancer && data?.proposals?.some((p) => p.FreelancerID === user.FreelancerID);

  async function handleSubmitProposal(e) {
    e.preventDefault();
    setBusy(true);
    try {
      await apiFetch('/api/workflows/proposals', {
        method: 'POST',
        body: {
          projectId: project.ProjectID,
          bidAmount: Number(bidAmount),
          estimatedDays: Number(estimatedDays),
          coverLetter,
        },
      });
      setCoverLetter('');
      notify('Proposal submitted via sp_SubmitProposal!', 'success');
      await load();
      onMutated?.();
    } catch (err) {
      notify(err.message, 'error');
    } finally {
      setBusy(false);
    }
  }

  async function handleAssign(proposalId, freelancerName) {
    setBusy(true);
    try {
      await apiFetch('/api/workflows/assignments', {
        method: 'POST',
        body: { proposalId },
      });
      notify(
        `${freelancerName} assigned! Trigger trg_Assignment_AfterInsert moved project to In Progress and rejected competing bids.`,
        'success'
      );
      await load();
      onMutated?.();
    } catch (err) {
      notify(err.message, 'error');
    } finally {
      setBusy(false);
    }
  }

  async function handleProposalStatus(proposalId, proposalStatus) {
    setBusy(true);
    try {
      await apiFetch(`/api/workflows/proposals/${proposalId}/status`, {
        method: 'PATCH',
        body: { proposalStatus },
      });
      notify(`Proposal marked ${proposalStatus}.`, 'success');
      await load();
      onMutated?.();
    } catch (err) {
      notify(err.message, 'error');
    } finally {
      setBusy(false);
    }
  }

  return (
    <div className="modal-backdrop" onClick={onClose}>
      <div className="modal-card" style={{ maxWidth: 860 }} onClick={(e) => e.stopPropagation()}>
        <div className="modal-header">
          <div>
            {project && (
              <div className="flex-center gap-2 mb-3" style={{ marginBottom: 6 }}>
                <span className={`badge ${STATUS_BADGE[project.ProjectStatus] || 'badge-neutral'}`}>
                  {project.ProjectStatus}
                </span>
                <span className="badge badge-accent">{project.CategoryName}</span>
                <span className="badge badge-neutral">{project.ExperienceLevel}</span>
              </div>
            )}
            <h2 style={{ margin: 0, fontSize: '1.3rem', fontWeight: 700 }}>
              {project?.Title || 'Loading AI Project...'}
            </h2>
            {project && (
              <div className="flex-center gap-2 text-sm text-muted mt-2">
                <Avatar src={project.ClientAvatarURL} name={project.ClientName} size="sm" />
                <span>
                  Posted by <strong style={{ color: 'var(--ink-primary)' }}>{project.ClientName}</strong> ({project.ClientCountry}) · Posted{' '}
                  {formatDate(project.PostedAt)} · Deadline {formatDate(project.Deadline)}
                </span>
              </div>
            )}
          </div>
          <button className="btn btn-ghost btn-sm" onClick={onClose}>
            <X size={18} />
          </button>
        </div>

        <div className="modal-body">
          {loading && <div className="text-muted">Loading project blueprint from SQL Server...</div>}
          {error && <div className="alert alert-error">{error}</div>}

          {project && (
            <>
              <p className="text-sm text-secondary" style={{ marginTop: 0, marginBottom: 18 }}>
                {project.Description}
              </p>

              {/* Financials bar from dbo.fn_GetProjectFinancials */}
              <div className="dark-card mb-4" style={{ padding: 18 }}>
                <div className="flex-between mb-3" style={{ marginBottom: 10 }}>
                  <span className="dark-pill">
                    <DollarSign size={12} /> Live SQL TVF · dbo.fn_GetProjectFinancials({project.ProjectID})
                  </span>
                  <span className="text-xs" style={{ color: 'var(--ink-on-dark-muted)' }}>
                    Budget Range: {formatMoney(project.BudgetMin)} – {formatMoney(project.BudgetMax)}{' '}
                    ({project.BudgetType})
                  </span>
                </div>
                <div className="hero-kpi-strip" style={{ marginTop: 0 }}>
                  <div>
                    <div className="text-xs" style={{ color: 'var(--ink-secondary)' }}>Agreed Contract</div>
                    <div className="font-bold mono" style={{ fontSize: '1.15rem' }}>
                      {formatMoney(data.financials?.AgreedAmount)}
                    </div>
                  </div>
                  <div>
                    <div className="text-xs" style={{ color: 'var(--ink-secondary)' }}>Amount Paid</div>
                    <div className="font-bold mono" style={{ fontSize: '1.15rem', color: 'var(--emerald)' }}>
                      {formatMoney(data.financials?.TotalPaid)}
                    </div>
                  </div>
                  <div>
                    <div className="text-xs" style={{ color: 'var(--ink-secondary)' }}>Outstanding</div>
                    <div className="font-bold mono" style={{ fontSize: '1.15rem', color: 'var(--amber)' }}>
                      {formatMoney(data.financials?.OutstandingAmount)}
                    </div>
                  </div>
                  <div>
                    <div className="text-xs" style={{ color: 'var(--ink-secondary)' }}>Platform Fees</div>
                    <div className="font-bold mono" style={{ fontSize: '1.15rem', color: 'var(--secondary-text)' }}>
                      {formatMoney(data.financials?.PlatformFees)}
                    </div>
                  </div>
                </div>
              </div>

              {/* Required Skills */}
              <div className="mb-4">
                <div className="font-bold text-sm" style={{ marginBottom: 8 }}>
                  Required & Preferred AI Skills
                </div>
                <div className="tag-list">
                  {data.skills.map((s) => (
                    <span
                      key={s.SkillID}
                      className={`badge ${s.ImportanceLevel === 'Required' ? 'badge-dark' : 'badge-neutral'}`}
                    >
                      {s.SkillName} · {s.ImportanceLevel}
                    </span>
                  ))}
                </div>
              </div>

              {/* Structured Project Requirements */}
              <div className="mb-4">
                <div className="flex-center font-bold text-sm" style={{ marginBottom: 8 }}>
                  <FileCheck2 size={15} /> Structured Project Requirements ({data.requirements.length})
                </div>
                {data.requirements.length === 0 ? (
                  <div className="text-sm text-muted">No structured requirements attached.</div>
                ) : (
                  <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
                    {data.requirements.map((rq) => (
                      <div
                        key={rq.RequirementID}
                        className="card"
                        style={{ padding: '11px 14px', background: 'var(--bg-subtle)' }}
                      >
                        <div className="flex-between">
                          <div className="flex-center gap-2">
                            <span className="badge badge-neutral">{rq.RequirementType}</span>
                            <span className={`badge ${PRIORITY_BADGE[rq.Priority] || 'badge-neutral'}`}>
                              {rq.Priority}
                            </span>
                            {rq.IsMandatory && <span className="badge badge-dark">Mandatory</span>}
                          </div>
                        </div>
                        <div className="text-sm mt-2">{rq.Description}</div>
                      </div>
                    ))}
                  </div>
                )}
              </div>

              {/* Submit Proposal Form (Freelancer + Open Project) */}
              {isFreelancer && project.ProjectStatus === 'Open' && !alreadyBid && (
                <form
                  onSubmit={handleSubmitProposal}
                  className="card mb-4"
                  style={{ borderColor: 'var(--accent)', background: 'var(--accent-glow)' }}
                >
                  <div className="font-bold text-sm mb-3">
                    Submit Proposal for this AI Project (<span className="mono">sp_SubmitProposal</span>)
                  </div>
                  <div className="grid-form-2 mb-3">
                    <div className="field">
                      <label>Your Bid Amount (USD) *</label>
                      <input
                        className="input"
                        type="number"
                        min="1"
                        step="0.01"
                        required
                        value={bidAmount}
                        onChange={(e) => setBidAmount(e.target.value)}
                      />
                    </div>
                    <div className="field">
                      <label>Estimated Delivery (Days) *</label>
                      <input
                        className="input"
                        type="number"
                        min="1"
                        max="730"
                        required
                        value={estimatedDays}
                        onChange={(e) => setEstimatedDays(e.target.value)}
                      />
                    </div>
                  </div>
                  <div className="field mb-3">
                    <label>Technical Approach & Cover Letter *</label>
                    <textarea
                      className="textarea"
                      required
                      placeholder="Outline your model architecture, evaluation benchmarks, and delivery milestones..."
                      value={coverLetter}
                      onChange={(e) => setCoverLetter(e.target.value)}
                    />
                  </div>
                  <button className="btn btn-accent btn-sm" disabled={busy}>
                    <Send size={14} /> {busy ? 'Submitting...' : 'Submit Proposal'}
                  </button>
                </form>
              )}

              {/* Proposals List */}
              <div className="mb-4">
                <div className="flex-between" style={{ marginBottom: 8 }}>
                  <div className="font-bold text-sm">
                    Submitted Proposals ({data.proposals.length})
                  </div>
                  {canManage && project.ProjectStatus === 'Open' && (
                    <span className="text-xs text-muted">
                      Accepting a proposal executes <span className="mono">sp_AssignFreelancer</span> + trigger
                    </span>
                  )}
                </div>
                {data.proposals.length === 0 ? (
                  <div className="text-sm text-muted">No proposals submitted yet.</div>
                ) : (
                  <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
                    {data.proposals.map((pr) => (
                      <div key={pr.ProposalID} className="card" style={{ padding: 14 }}>
                        <div className="flex-between flex-wrap">
                          <div className="flex-center gap-3">
                            <Avatar src={pr.AvatarURL} name={pr.FreelancerName} size="sm" />
                            <div>
                              <div className="flex-center gap-2">
                                <span className="font-bold">{pr.FreelancerName}</span>
                                {pr.IsVerified && <BadgeCheck size={14} color="var(--emerald)" />}
                                <span className="badge badge-accent">
                                  {Number(pr.SkillMatchPercent).toFixed(0)}% Skill Match
                                </span>
                                <span
                                  className={`badge ${
                                    pr.ProposalStatus === 'Accepted'
                                      ? 'badge-emerald'
                                      : pr.ProposalStatus === 'Shortlisted'
                                        ? 'badge-sky'
                                        : pr.ProposalStatus === 'Rejected'
                                          ? 'badge-rose'
                                          : 'badge-neutral'
                                  }`}
                                >
                                  {pr.ProposalStatus}
                                </span>
                              </div>
                              <div className="text-xs text-muted mt-2" style={{ marginTop: 3 }}>
                                {pr.ProfessionalTitle} · {pr.Country} ·{' '}
                                <Star size={11} fill="var(--amber)" color="var(--amber)" style={{ verticalAlign: -1 }} />{' '}
                                {Number(pr.AvgRating) > 0 ? Number(pr.AvgRating).toFixed(2) : 'New'}
                              </div>
                            </div>
                          </div>

                          <div style={{ textAlign: 'right' }}>
                            <div className="font-bold mono" style={{ fontSize: '1.05rem' }}>
                              {formatMoney(pr.BidAmount)}
                            </div>
                            <div className="text-xs text-muted flex-center" style={{ justifyContent: 'flex-end', gap: 4 }}>
                              <Clock size={11} /> {pr.EstimatedDays} days
                            </div>
                          </div>
                        </div>

                        <p className="text-sm text-secondary" style={{ margin: '10px 0 8px' }}>
                          {pr.CoverLetter}
                        </p>

                        {canManage &&
                          project.ProjectStatus === 'Open' &&
                          ['Pending', 'Shortlisted'].includes(pr.ProposalStatus) && (
                            <div className="flex gap-2 mt-2 flex-wrap">
                              <button
                                className="btn btn-emerald btn-xs"
                                disabled={busy}
                                onClick={() => handleAssign(pr.ProposalID, pr.FreelancerName)}
                              >
                                <UserCheck size={13} /> Accept & Assign Freelancer
                              </button>
                              {pr.ProposalStatus !== 'Shortlisted' && (
                                <button
                                  className="btn btn-secondary btn-xs"
                                  disabled={busy}
                                  onClick={() => handleProposalStatus(pr.ProposalID, 'Shortlisted')}
                                >
                                  Shortlist
                                </button>
                              )}
                              <button
                                className="btn btn-danger btn-xs"
                                disabled={busy}
                                onClick={() => handleProposalStatus(pr.ProposalID, 'Rejected')}
                              >
                                Reject
                              </button>
                            </div>
                          )}
                      </div>
                    ))}
                  </div>
                )}
              </div>

              {/* Trigger Audit Log */}
              <div>
                <div className="flex-center font-bold text-sm" style={{ marginBottom: 8 }}>
                  <History size={15} /> Project Status Audit Trail (<span className="mono">trg_Project_StatusAudit</span>)
                </div>
                <div className="table-wrap">
                  <table>
                    <thead>
                      <tr>
                        <th>Timestamp</th>
                        <th>Transition</th>
                        <th>Audit Note</th>
                      </tr>
                    </thead>
                    <tbody>
                      {data.statusHistory.map((h) => (
                        <tr key={h.HistoryID}>
                          <td className="mono text-xs">{formatDate(h.ChangedAt)}</td>
                          <td>
                            <span className="badge badge-neutral">{h.OldStatus || 'NEW'}</span> →{' '}
                            <span className="badge badge-accent">{h.NewStatus}</span>
                          </td>
                          <td className="text-xs text-secondary">{h.ChangeNote}</td>
                        </tr>
                      ))}
                    </tbody>
                  </table>
                </div>
              </div>
            </>
          )}
        </div>
      </div>
    </div>
  );
}
