import React, { useEffect, useState } from 'react';
import {
  Briefcase,
  Layers,
  Send,
  Wallet,
  UserCog,
  Plus,
  Trash2,
  Star,
  AlertTriangle,
  CheckCircle2,
} from 'lucide-react';
import { apiFetch, formatMoney, formatDate } from '../api/client';
import Avatar from './Avatar';

export default function FreelancerWorkspace({ user, meta, notify, onOpenProject, onGlobalRefresh }) {
  const [tab, setTab] = useState('assignments');
  const [profileData, setProfileData] = useState(null);
  const [proposals, setProposals] = useState([]);
  const [assignments, setAssignments] = useState([]);
  const [payments, setPayments] = useState([]);
  const [complaints, setComplaints] = useState([]);
  const [busy, setBusy] = useState(false);

  // Forms
  const [pForm, setPForm] = useState(null);
  const [skillForm, setSkillForm] = useState({ skillId: '', proficiencyLevel: 'Advanced', yearsOfExperience: '3' });
  const [svcForm, setSvcForm] = useState({
    categoryId: '1',
    serviceTitle: '',
    description: '',
    pricingModel: 'Fixed',
    basePrice: '4500',
    deliveryDays: '14',
  });
  const [reviewDraft, setReviewDraft] = useState({ assignmentId: null, rating: 5, comment: '' });
  const [complaintForm, setComplaintForm] = useState({ category: 'Payment', subject: '', description: '', priority: 'Medium' });

  async function loadAll() {
    try {
      const [meRes, propRes, asgRes, payRes, cmpRes] = await Promise.all([
        apiFetch('/api/profiles/me'),
        apiFetch('/api/workflows/proposals'),
        apiFetch('/api/workflows/assignments'),
        apiFetch('/api/workflows/payments'),
        apiFetch('/api/admin/complaints'),
      ]);
      setProfileData(meRes);
      if (meRes.profile) {
        setPForm({
          firstName: meRes.profile.FirstName || '',
          lastName: meRes.profile.LastName || '',
          professionalTitle: meRes.profile.ProfessionalTitle || '',
          bio: meRes.profile.Bio || '',
          hourlyRate: String(meRes.profile.HourlyRate || ''),
          experienceYears: String(meRes.profile.ExperienceYears || 0),
          country: meRes.profile.Country || '',
          availabilityStatus: meRes.profile.AvailabilityStatus || 'Available',
          portfolioURL: meRes.profile.PortfolioURL || '',
          avatarURL: meRes.profile.AvatarURL || '',
        });
      }
      setProposals(propRes.proposals || []);
      setAssignments(asgRes.assignments || []);
      setPayments(payRes.payments || []);
      setComplaints(cmpRes.complaints || []);
    } catch (err) {
      notify(err.message, 'error');
    }
  }

  useEffect(() => {
    loadAll();
  }, [user?.UserID]);

  async function saveProfile(e) {
    e.preventDefault();
    setBusy(true);
    try {
      await apiFetch('/api/profiles/freelancer', { method: 'PUT', body: pForm });
      notify('Freelancer profile updated in SQL Server.', 'success');
      await loadAll();
      onGlobalRefresh?.();
    } catch (err) {
      notify(err.message, 'error');
    } finally {
      setBusy(false);
    }
  }

  async function addSkill(e) {
    e.preventDefault();
    if (!skillForm.skillId) return;
    setBusy(true);
    try {
      await apiFetch('/api/profiles/freelancer/skills', { method: 'POST', body: skillForm });
      setSkillForm({ skillId: '', proficiencyLevel: 'Advanced', yearsOfExperience: '3' });
      notify('AI skill added to FreelancerSkill table.', 'success');
      await loadAll();
      onGlobalRefresh?.();
    } catch (err) {
      notify(err.message, 'error');
    } finally {
      setBusy(false);
    }
  }

  async function removeSkill(skillId) {
    setBusy(true);
    try {
      await apiFetch(`/api/profiles/freelancer/skills/${skillId}`, { method: 'DELETE' });
      notify('Skill removed from your profile.', 'success');
      await loadAll();
    } catch (err) {
      notify(err.message, 'error');
    } finally {
      setBusy(false);
    }
  }

  async function createService(e) {
    e.preventDefault();
    setBusy(true);
    try {
      await apiFetch('/api/marketplace/services', { method: 'POST', body: svcForm });
      setSvcForm({ ...svcForm, serviceTitle: '', description: '' });
      notify('New AI service published to marketplace!', 'success');
      await loadAll();
      onGlobalRefresh?.();
    } catch (err) {
      notify(err.message, 'error');
    } finally {
      setBusy(false);
    }
  }

  async function toggleService(sv) {
    setBusy(true);
    try {
      await apiFetch(`/api/marketplace/services/${sv.ServiceID}`, {
        method: 'PATCH',
        body: { isActive: !sv.IsActive },
      });
      notify(`Service ${sv.IsActive ? 'paused' : 'activated'}.`, 'success');
      await loadAll();
    } catch (err) {
      notify(err.message, 'error');
    } finally {
      setBusy(false);
    }
  }

  async function deleteService(id) {
    setBusy(true);
    try {
      await apiFetch(`/api/marketplace/services/${id}`, { method: 'DELETE' });
      notify('Service deleted.', 'success');
      await loadAll();
    } catch (err) {
      notify(err.message, 'error');
    } finally {
      setBusy(false);
    }
  }

  async function withdrawProposal(id) {
    setBusy(true);
    try {
      await apiFetch(`/api/workflows/proposals/${id}/status`, {
        method: 'PATCH',
        body: { proposalStatus: 'Withdrawn' },
      });
      notify('Proposal withdrawn.', 'success');
      await loadAll();
    } catch (err) {
      notify(err.message, 'error');
    } finally {
      setBusy(false);
    }
  }

  async function updateProgress(assignmentId, progressPercent, assignmentStatus) {
    setBusy(true);
    try {
      await apiFetch(`/api/workflows/assignments/${assignmentId}`, {
        method: 'PATCH',
        body: { progressPercent, assignmentStatus },
      });
      notify(
        assignmentStatus === 'Completed'
          ? 'Assignment marked Completed! Trigger trg_Assignment_AfterUpdate closed the project.'
          : `Progress updated to ${progressPercent}%.`,
        'success'
      );
      await loadAll();
      onGlobalRefresh?.();
    } catch (err) {
      notify(err.message, 'error');
    } finally {
      setBusy(false);
    }
  }

  async function submitReview(e) {
    e.preventDefault();
    setBusy(true);
    try {
      await apiFetch('/api/workflows/reviews', { method: 'POST', body: reviewDraft });
      setReviewDraft({ assignmentId: null, rating: 5, comment: '' });
      notify('Client review submitted via sp_SubmitReview!', 'success');
      await loadAll();
    } catch (err) {
      notify(err.message, 'error');
    } finally {
      setBusy(false);
    }
  }

  async function submitComplaint(e) {
    e.preventDefault();
    setBusy(true);
    try {
      await apiFetch('/api/admin/complaints', { method: 'POST', body: complaintForm });
      setComplaintForm({ category: 'Payment', subject: '', description: '', priority: 'Medium' });
      notify('Dispute ticket submitted to Administrative Staff.', 'success');
      await loadAll();
    } catch (err) {
      notify(err.message, 'error');
    } finally {
      setBusy(false);
    }
  }

  const prof = profileData?.profile;

  return (
    <div>
      <div className="workspace-banner">
        <div className="container">
          <div className="flex-between flex-wrap">
            <div className="flex-center gap-4">
              <Avatar src={prof?.AvatarURL} name={prof?.FreelancerName || user.DisplayName} size="lg" />
              <div>
                <span className="dark-pill">FREELANCER WORKSPACE</span>
                <h1 style={{ margin: '8px 0 4px', fontSize: '1.7rem', fontWeight: 700 }}>
                  {prof?.FreelancerName || user.DisplayName}
                </h1>
                <div style={{ color: 'var(--ink-secondary)', fontSize: '0.9rem' }}>
                  {prof?.ProfessionalTitle} · {prof?.Country} · {formatMoney(prof?.HourlyRate)}/hr
                </div>
              </div>
            </div>
            <div className="flex gap-3 flex-wrap">
              <div className="fee-preview-box" style={{ margin: 0, padding: '10px 16px' }}>
                <div className="text-xs" style={{ color: 'var(--ink-secondary)' }}>Net Earnings</div>
                <div className="font-bold mono" style={{ fontSize: '1.2rem', color: 'var(--emerald)' }}>
                  {formatMoney(prof?.NetEarnings)}
                </div>
              </div>
              <div className="fee-preview-box" style={{ margin: 0, padding: '10px 16px' }}>
                <div className="text-xs" style={{ color: 'var(--ink-secondary)' }}>Avg Rating</div>
                <div className="font-bold mono" style={{ fontSize: '1.2rem' }}>
                  {Number(prof?.AvgRating || 0) > 0 ? `${Number(prof.AvgRating).toFixed(2)} ★` : 'New'}
                </div>
              </div>
            </div>
          </div>
        </div>
      </div>

      <div className="container">
        <div className="workspace-tabs">
          <button className={`tab-btn ${tab === 'assignments' ? 'active' : ''}`} onClick={() => setTab('assignments')}>
            <Briefcase size={15} /> Accepted Projects ({assignments.length})
          </button>
          <button className={`tab-btn ${tab === 'proposals' ? 'active' : ''}`} onClick={() => setTab('proposals')}>
            <Send size={15} /> My Proposals ({proposals.length})
          </button>
          <button className={`tab-btn ${tab === 'services' ? 'active' : ''}`} onClick={() => setTab('services')}>
            <Layers size={15} /> My AI Services ({profileData?.services?.length || 0})
          </button>
          <button className={`tab-btn ${tab === 'payments' ? 'active' : ''}`} onClick={() => setTab('payments')}>
            <Wallet size={15} /> Earnings & Payouts ({payments.length})
          </button>
          <button className={`tab-btn ${tab === 'profile' ? 'active' : ''}`} onClick={() => setTab('profile')}>
            <UserCog size={15} /> Profile & AI Skills
          </button>
          <button className={`tab-btn ${tab === 'disputes' ? 'active' : ''}`} onClick={() => setTab('disputes')}>
            <AlertTriangle size={15} /> Support & Disputes ({complaints.length})
          </button>
        </div>

        {/* TAB 1: ACCEPTED PROJECTS */}
        {tab === 'assignments' && (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 16 }}>
            {assignments.length === 0 ? (
              <div className="card text-muted">No accepted project assignments yet. Browse Open AI Projects to bid!</div>
            ) : (
              assignments.map((a) => (
                <div key={a.AssignmentID} className="card">
                  <div className="flex-between flex-wrap">
                    <div>
                      <div className="flex-center gap-2">
                        <span
                          className={`badge ${
                            a.AssignmentStatus === 'Active'
                              ? 'badge-sky'
                              : a.AssignmentStatus === 'Completed'
                                ? 'badge-emerald'
                                : 'badge-rose'
                          }`}
                        >
                          {a.AssignmentStatus}
                        </span>
                        <span className="badge badge-accent">{a.CategoryName}</span>
                        <span
                          className={`badge ${
                            a.PaymentStatus === 'Fully Paid'
                              ? 'badge-emerald'
                              : a.PaymentStatus === 'Partially Paid'
                                ? 'badge-amber'
                                : 'badge-neutral'
                          }`}
                        >
                          {a.PaymentStatus}
                        </span>
                      </div>
                      <h3
                        style={{ margin: '8px 0 4px', cursor: 'pointer' }}
                        onClick={() => onOpenProject(a.ProjectID)}
                      >
                        {a.ProjectTitle}
                      </h3>
                      <div className="text-xs text-muted">
                        Client: <strong>{a.ClientName}</strong> · Start {formatDate(a.StartDate)} · Due {formatDate(a.DueDate)}
                      </div>
                    </div>
                    <div style={{ textAlign: 'right' }}>
                      <div className="font-bold mono" style={{ fontSize: '1.15rem' }}>
                        {formatMoney(a.AgreedAmount)}
                      </div>
                      <div className="text-xs text-muted">
                        Paid {formatMoney(a.AmountPaid)} · Outstanding {formatMoney(a.OutstandingAmount)}
                      </div>
                    </div>
                  </div>

                  <div className="mt-4">
                    <div className="flex-between text-xs mb-3" style={{ marginBottom: 6 }}>
                      <span>Delivery Progress</span>
                      <strong className="mono">{a.ProgressPercent}%</strong>
                    </div>
                    <div className="progress-track">
                      <div className="progress-fill" style={{ width: `${a.ProgressPercent}%` }} />
                    </div>
                  </div>

                  <div className="flex-between flex-wrap mt-4">
                    {a.AssignmentStatus === 'Active' ? (
                      <div className="flex-center gap-2 flex-wrap">
                        {[25, 50, 75, 90].map((pct) => (
                          <button
                            key={pct}
                            className="btn btn-secondary btn-xs"
                            disabled={busy}
                            onClick={() => updateProgress(a.AssignmentID, pct, null)}
                          >
                            Set {pct}%
                          </button>
                        ))}
                        <button
                          className="btn btn-emerald btn-xs"
                          disabled={busy}
                          onClick={() => updateProgress(a.AssignmentID, 100, 'Completed')}
                        >
                          <CheckCircle2 size={13} /> Mark Completed
                        </button>
                      </div>
                    ) : (
                      <div className="flex-center gap-2">
                        {a.AssignmentStatus === 'Completed' && !a.FreelancerReviewed && (
                          <button
                            className="btn btn-accent btn-xs"
                            onClick={() => setReviewDraft({ assignmentId: a.AssignmentID, rating: 5, comment: '' })}
                          >
                            <Star size={13} /> Review Client
                          </button>
                        )}
                        {a.FreelancerReviewed === 1 && (
                          <span className="badge badge-emerald">Client Reviewed</span>
                        )}
                      </div>
                    )}
                    <button className="btn btn-ghost btn-xs" onClick={() => onOpenProject(a.ProjectID)}>
                      View Requirements & Audit Log
                    </button>
                  </div>

                  {reviewDraft.assignmentId === a.AssignmentID && (
                    <form
                      onSubmit={submitReview}
                      className="card mt-3"
                      style={{ background: 'var(--bg-subtle)', padding: 14 }}
                    >
                      <div className="font-bold text-sm mb-3">Rate & Review {a.ClientName}</div>
                      <div className="grid-form-2 mb-3">
                        <div className="field">
                          <label>Rating (1-5)</label>
                          <select
                            className="select"
                            value={reviewDraft.rating}
                            onChange={(e) => setReviewDraft({ ...reviewDraft, rating: Number(e.target.value) })}
                          >
                            {[5, 4, 3, 2, 1].map((r) => (
                              <option key={r} value={r}>
                                {r} Stars
                              </option>
                            ))}
                          </select>
                        </div>
                        <div className="field">
                          <label>Feedback Comment</label>
                          <input
                            className="input"
                            required
                            placeholder="Share collaboration & payment clarity feedback..."
                            value={reviewDraft.comment}
                            onChange={(e) => setReviewDraft({ ...reviewDraft, comment: e.target.value })}
                          />
                        </div>
                      </div>
                      <div className="flex gap-2">
                        <button className="btn btn-primary btn-xs" disabled={busy}>
                          Submit Review
                        </button>
                        <button
                          type="button"
                          className="btn btn-ghost btn-xs"
                          onClick={() => setReviewDraft({ assignmentId: null, rating: 5, comment: '' })}
                        >
                          Cancel
                        </button>
                      </div>
                    </form>
                  )}
                </div>
              ))
            )}
          </div>
        )}

        {/* TAB 2: MY PROPOSALS */}
        {tab === 'proposals' && (
          <div className="table-wrap">
            <table>
              <thead>
                <tr>
                  <th>Project</th>
                  <th>Client</th>
                  <th>Bid</th>
                  <th>Est. Days</th>
                  <th>Skill Match</th>
                  <th>Status</th>
                  <th>Submitted</th>
                  <th>Action</th>
                </tr>
              </thead>
              <tbody>
                {proposals.map((pr) => (
                  <tr key={pr.ProposalID}>
                    <td>
                      <button
                        className="btn btn-ghost btn-xs"
                        style={{ padding: 0, color: 'var(--accent)', fontWeight: 700 }}
                        onClick={() => onOpenProject(pr.ProjectID)}
                      >
                        {pr.ProjectTitle}
                      </button>
                    </td>
                    <td>{pr.ClientName}</td>
                    <td className="mono font-bold">{formatMoney(pr.BidAmount)}</td>
                    <td>{pr.EstimatedDays}d</td>
                    <td>
                      <span className="badge badge-accent">{Number(pr.SkillMatchPercent).toFixed(0)}%</span>
                    </td>
                    <td>
                      <span
                        className={`badge ${
                          pr.ProposalStatus === 'Accepted'
                            ? 'badge-emerald'
                            : pr.ProposalStatus === 'Shortlisted'
                              ? 'badge-sky'
                              : pr.ProposalStatus === 'Pending'
                                ? 'badge-amber'
                                : 'badge-neutral'
                        }`}
                      >
                        {pr.ProposalStatus}
                      </span>
                    </td>
                    <td className="text-xs text-muted">{formatDate(pr.SubmittedAt)}</td>
                    <td>
                      {['Pending', 'Shortlisted'].includes(pr.ProposalStatus) && (
                        <button
                          className="btn btn-danger btn-xs"
                          disabled={busy}
                          onClick={() => withdrawProposal(pr.ProposalID)}
                        >
                          Withdraw
                        </button>
                      )}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}

        {/* TAB 3: MY AI SERVICES */}
        {tab === 'services' && (
          <div className="card-grid-2">
            <form onSubmit={createService} className="card">
              <h3 style={{ marginTop: 0 }}>Publish New AI Service</h3>
              <div className="field mb-3">
                <label>AI Category *</label>
                <select
                  className="select"
                  value={svcForm.categoryId}
                  onChange={(e) => setSvcForm({ ...svcForm, categoryId: e.target.value })}
                >
                  {(meta?.categories || []).map((c) => (
                    <option key={c.CategoryID} value={c.CategoryID}>
                      {c.CategoryName}
                    </option>
                  ))}
                </select>
              </div>
              <div className="field mb-3">
                <label>Service Title *</label>
                <input
                  className="input"
                  required
                  placeholder="e.g. Custom RAG Copilot with Evaluation Harness"
                  value={svcForm.serviceTitle}
                  onChange={(e) => setSvcForm({ ...svcForm, serviceTitle: e.target.value })}
                />
              </div>
              <div className="field mb-3">
                <label>Scope & Deliverables *</label>
                <textarea
                  className="textarea"
                  required
                  value={svcForm.description}
                  onChange={(e) => setSvcForm({ ...svcForm, description: e.target.value })}
                />
              </div>
              <div className="grid-form-2 mb-4">
                <div className="field">
                  <label>Pricing Model</label>
                  <select
                    className="select"
                    value={svcForm.pricingModel}
                    onChange={(e) => setSvcForm({ ...svcForm, pricingModel: e.target.value })}
                  >
                    <option value="Fixed">Fixed Package</option>
                    <option value="Hourly">Hourly Retainer</option>
                  </select>
                </div>
                <div className="field">
                  <label>Base Price (USD) *</label>
                  <input
                    className="input"
                    type="number"
                    min="10"
                    required
                    value={svcForm.basePrice}
                    onChange={(e) => setSvcForm({ ...svcForm, basePrice: e.target.value })}
                  />
                </div>
                <div className="field">
                  <label>Turnaround (Days) *</label>
                  <input
                    className="input"
                    type="number"
                    min="1"
                    max="365"
                    required
                    value={svcForm.deliveryDays}
                    onChange={(e) => setSvcForm({ ...svcForm, deliveryDays: e.target.value })}
                  />
                </div>
              </div>
              <button className="btn btn-accent" disabled={busy}>
                <Plus size={15} /> Publish AI Service
              </button>
            </form>

            <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
              {(profileData?.services || []).map((sv) => (
                <div key={sv.ServiceID} className="card">
                  <div className="flex-between">
                    <span className="badge badge-accent">{sv.CategoryName}</span>
                    <span className={`badge ${sv.IsActive ? 'badge-emerald' : 'badge-neutral'}`}>
                      {sv.IsActive ? 'Active' : 'Paused'}
                    </span>
                  </div>
                  <div className="font-bold mt-2">{sv.ServiceTitle}</div>
                  <p className="text-xs text-secondary mt-2" style={{ margin: '6px 0 12px' }}>
                    {sv.Description}
                  </p>
                  <div className="flex-between">
                    <span className="font-bold mono">
                      {formatMoney(sv.BasePrice)} ({sv.PricingModel} · {sv.DeliveryDays}d)
                    </span>
                    <div className="flex gap-2">
                      <button className="btn btn-secondary btn-xs" onClick={() => toggleService(sv)} disabled={busy}>
                        {sv.IsActive ? 'Pause' : 'Activate'}
                      </button>
                      <button className="btn btn-danger btn-xs" onClick={() => deleteService(sv.ServiceID)} disabled={busy}>
                        <Trash2 size={12} />
                      </button>
                    </div>
                  </div>
                </div>
              ))}
            </div>
          </div>
        )}

        {/* TAB 4: EARNINGS & PAYOUTS */}
        {tab === 'payments' && (
          <div className="table-wrap">
            <table>
              <thead>
                <tr>
                  <th>Ref</th>
                  <th>Project</th>
                  <th>Client</th>
                  <th>Gross</th>
                  <th>Platform Fee (UDF)</th>
                  <th>Net Payout</th>
                  <th>Method</th>
                  <th>Status</th>
                  <th>Date</th>
                </tr>
              </thead>
              <tbody>
                {payments.map((py) => (
                  <tr key={py.PaymentID}>
                    <td className="mono text-xs">{py.TransactionRef}</td>
                    <td className="font-bold">{py.ProjectTitle}</td>
                    <td>{py.ClientName}</td>
                    <td className="mono">{formatMoney(py.Amount)}</td>
                    <td className="mono text-muted">-{formatMoney(py.PlatformFee)}</td>
                    <td className="mono font-bold" style={{ color: 'var(--emerald)' }}>
                      {formatMoney(py.FreelancerPayout)}
                    </td>
                    <td>{py.PaymentMethod}</td>
                    <td>
                      <span
                        className={`badge ${
                          py.PaymentStatus === 'Completed'
                            ? 'badge-emerald'
                            : py.PaymentStatus === 'Pending'
                              ? 'badge-amber'
                              : 'badge-rose'
                        }`}
                      >
                        {py.PaymentStatus}
                      </span>
                    </td>
                    <td className="text-xs text-muted">{formatDate(py.PaymentDate)}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}

        {/* TAB 5: PROFILE & AI SKILLS */}
        {tab === 'profile' && pForm && (
          <div className="card-grid-2">
            <form onSubmit={saveProfile} className="card">
              <h3 style={{ marginTop: 0 }}>Edit Freelancer Profile</h3>
              <div className="flex-center gap-3 mb-4" style={{ padding: 12, borderRadius: 12, background: 'var(--bg-elevated)', border: '1px solid var(--border)' }}>
                <Avatar src={pForm.avatarURL} name={`${pForm.firstName} ${pForm.lastName}`} size="lg" />
                <div className="field" style={{ flex: 1 }}>
                  <label>Profile Picture URL</label>
                  <input
                    className="input"
                    placeholder="https://example.com/your-photo.jpg"
                    value={pForm.avatarURL}
                    onChange={(e) => setPForm({ ...pForm, avatarURL: e.target.value })}
                  />
                </div>
              </div>
              <div className="grid-form-2 mb-3">
                <div className="field">
                  <label>First Name</label>
                  <input className="input" required value={pForm.firstName} onChange={(e) => setPForm({ ...pForm, firstName: e.target.value })} />
                </div>
                <div className="field">
                  <label>Last Name</label>
                  <input className="input" required value={pForm.lastName} onChange={(e) => setPForm({ ...pForm, lastName: e.target.value })} />
                </div>
                <div className="field">
                  <label>Hourly Rate (USD)</label>
                  <input className="input" type="number" required value={pForm.hourlyRate} onChange={(e) => setPForm({ ...pForm, hourlyRate: e.target.value })} />
                </div>
                <div className="field">
                  <label>Availability</label>
                  <select className="select" value={pForm.availabilityStatus} onChange={(e) => setPForm({ ...pForm, availabilityStatus: e.target.value })}>
                    <option value="Available">Available</option>
                    <option value="Busy">Busy</option>
                    <option value="Unavailable">Unavailable</option>
                  </select>
                </div>
                <div className="field">
                  <label>Country</label>
                  <input className="input" required value={pForm.country} onChange={(e) => setPForm({ ...pForm, country: e.target.value })} />
                </div>
                <div className="field">
                  <label>Experience (Years)</label>
                  <input className="input" type="number" value={pForm.experienceYears} onChange={(e) => setPForm({ ...pForm, experienceYears: e.target.value })} />
                </div>
              </div>
              <div className="field mb-3">
                <label>Professional Title</label>
                <input className="input" required value={pForm.professionalTitle} onChange={(e) => setPForm({ ...pForm, professionalTitle: e.target.value })} />
              </div>
              <div className="field mb-3">
                <label>Portfolio / GitHub URL</label>
                <input className="input" value={pForm.portfolioURL} onChange={(e) => setPForm({ ...pForm, portfolioURL: e.target.value })} />
              </div>
              <div className="field mb-4">
                <label>Bio</label>
                <textarea className="textarea" value={pForm.bio} onChange={(e) => setPForm({ ...pForm, bio: e.target.value })} />
              </div>
              <button className="btn btn-primary" disabled={busy}>
                Save Profile Changes
              </button>
            </form>

            <div className="card">
              <h3 style={{ marginTop: 0 }}>AI Skills & Expertise (M:N FreelancerSkill)</h3>
              <form onSubmit={addSkill} className="filter-panel" style={{ padding: 12 }}>
                <div className="field" style={{ flex: '2 1 170px' }}>
                  <label>AI Skill</label>
                  <select
                    className="select"
                    required
                    value={skillForm.skillId}
                    onChange={(e) => setSkillForm({ ...skillForm, skillId: e.target.value })}
                  >
                    <option value="">Choose a skill...</option>
                    {(meta?.skills || []).map((s) => (
                      <option key={s.SkillID} value={s.SkillID}>
                        {s.SkillName} ({s.CategoryName})
                      </option>
                    ))}
                  </select>
                </div>
                <div className="field" style={{ flex: '1 1 110px' }}>
                  <label>Level</label>
                  <select
                    className="select"
                    value={skillForm.proficiencyLevel}
                    onChange={(e) => setSkillForm({ ...skillForm, proficiencyLevel: e.target.value })}
                  >
                    <option value="Beginner">Beginner</option>
                    <option value="Intermediate">Intermediate</option>
                    <option value="Advanced">Advanced</option>
                    <option value="Expert">Expert</option>
                  </select>
                </div>
                <div className="field" style={{ width: 78 }}>
                  <label>Years</label>
                  <input
                    className="input"
                    type="number"
                    step="0.5"
                    min="0"
                    value={skillForm.yearsOfExperience}
                    onChange={(e) => setSkillForm({ ...skillForm, yearsOfExperience: e.target.value })}
                  />
                </div>
                <button className="btn btn-accent btn-sm" disabled={busy}>
                  <Plus size={14} /> Add
                </button>
              </form>

              <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
                {(profileData?.skills || []).map((sk) => (
                  <div key={sk.SkillID} className="flex-between" style={{ padding: '9px 12px', border: '1px solid var(--border)', borderRadius: 10 }}>
                    <div>
                      <div className="font-bold text-sm">{sk.SkillName}</div>
                      <div className="text-xs text-muted">
                        {sk.CategoryName} · {sk.ProficiencyLevel} · {sk.YearsOfExperience} yrs
                      </div>
                    </div>
                    <button className="btn btn-danger btn-xs" disabled={busy} onClick={() => removeSkill(sk.SkillID)}>
                      <Trash2 size={12} />
                    </button>
                  </div>
                ))}
              </div>
            </div>
          </div>
        )}

        {/* TAB 6: DISPUTES */}
        {tab === 'disputes' && (
          <div className="card-grid-2">
            <form onSubmit={submitComplaint} className="card">
              <h3 style={{ marginTop: 0 }}>Raise a Support Ticket / Dispute</h3>
              <div className="grid-form-2 mb-3">
                <div className="field">
                  <label>Category</label>
                  <select className="select" value={complaintForm.category} onChange={(e) => setComplaintForm({ ...complaintForm, category: e.target.value })}>
                    {['Payment', 'Quality', 'Communication', 'Deadline', 'Fraud', 'Other'].map((c) => (
                      <option key={c} value={c}>{c}</option>
                    ))}
                  </select>
                </div>
                <div className="field">
                  <label>Priority</label>
                  <select className="select" value={complaintForm.priority} onChange={(e) => setComplaintForm({ ...complaintForm, priority: e.target.value })}>
                    {['Low', 'Medium', 'High', 'Critical'].map((p) => (
                      <option key={p} value={p}>{p}</option>
                    ))}
                  </select>
                </div>
              </div>
              <div className="field mb-3">
                <label>Subject *</label>
                <input className="input" required value={complaintForm.subject} onChange={(e) => setComplaintForm({ ...complaintForm, subject: e.target.value })} />
              </div>
              <div className="field mb-4">
                <label>Description *</label>
                <textarea className="textarea" required value={complaintForm.description} onChange={(e) => setComplaintForm({ ...complaintForm, description: e.target.value })} />
              </div>
              <button className="btn btn-primary" disabled={busy}>Submit Ticket</button>
            </form>

            <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
              {complaints.length === 0 ? (
                <div className="card text-muted">No support tickets filed.</div>
              ) : (
                complaints.map((cm) => (
                  <div key={cm.ComplaintID} className="card">
                    <div className="flex-between">
                      <span className="badge badge-neutral">{cm.Category}</span>
                      <span className={`badge ${cm.ComplaintStatus === 'Resolved' ? 'badge-emerald' : 'badge-amber'}`}>
                        {cm.ComplaintStatus}
                      </span>
                    </div>
                    <div className="font-bold mt-2">{cm.Subject}</div>
                    <p className="text-xs text-secondary mt-2" style={{ margin: '6px 0' }}>{cm.Description}</p>
                    {cm.Resolution && (
                      <div className="alert alert-success" style={{ margin: '8px 0 0', padding: '8px 10px', fontSize: '0.78rem' }}>
                        <strong>Admin Resolution:</strong> {cm.Resolution}
                      </div>
                    )}
                  </div>
                ))
              )}
            </div>
          </div>
        )}
      </div>
    </div>
  );
}
