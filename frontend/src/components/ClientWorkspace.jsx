import React, { useEffect, useState } from 'react';
import {
  PlusCircle,
  Briefcase,
  CreditCard,
  Building2,
  Star,
  UserCheck,
  CheckCircle2,
  XCircle,
  Plus,
  Trash2,
  AlertTriangle,
} from 'lucide-react';
import { apiFetch, formatMoney, formatDate } from '../api/client';
import Avatar from './Avatar';
import DemoPaymentGateway, {
  DEMO_TEST_CARDS,
  getCardOutcome,
  buildCardSummary,
} from './DemoPaymentGateway';

export default function ClientWorkspace({ user, meta, notify, onOpenProject, onGlobalRefresh }) {
  const [tab, setTab] = useState('projects');
  const [profile, setProfile] = useState(null);
  const [projects, setProjects] = useState([]);
  const [proposals, setProposals] = useState([]);
  const [assignments, setAssignments] = useState([]);
  const [payments, setPayments] = useState([]);
  const [complaints, setComplaints] = useState([]);
  const [busy, setBusy] = useState(false);

  // Post Project state (executes sp_CreateProject with skills + structured requirements!)
  const [projForm, setProjForm] = useState({
    categoryId: '1',
    title: '',
    description: '',
    budgetType: 'Fixed',
    budgetMin: '4000',
    budgetMax: '6500',
    experienceLevel: 'Intermediate',
    deadline: '2027-03-31',
    skillIds: [],
    requirements: [
      { requirementType: 'Technical', description: '', priority: 'High', isMandatory: true },
    ],
  });

  // Payment modal/inline form + Demo Payment Gateway card state
  const [payDraft, setPayDraft] = useState({
    assignmentId: null,
    amount: '',
    paymentMethod: 'Stripe',
    notes: '',
  });
  const [demoCard, setDemoCard] = useState({
    holder: DEMO_TEST_CARDS[0].holder,
    number: DEMO_TEST_CARDS[0].number,
    expiry: DEMO_TEST_CARDS[0].expiry,
    cvc: DEMO_TEST_CARDS[0].cvc,
  });
  const [feePreview, setFeePreview] = useState(null);

  // Review & Profile & Complaint forms
  const [reviewDraft, setReviewDraft] = useState({ assignmentId: null, rating: 5, comment: '' });
  const [cForm, setCForm] = useState(null);
  const [complaintForm, setComplaintForm] = useState({ category: 'Quality', subject: '', description: '', priority: 'Medium' });

  async function loadAll() {
    try {
      const [meRes, prjRes, propRes, asgRes, payRes, cmpRes] = await Promise.all([
        apiFetch('/api/profiles/me'),
        apiFetch(`/api/marketplace/projects?clientId=${user.ClientID}`),
        apiFetch('/api/workflows/proposals'),
        apiFetch('/api/workflows/assignments'),
        apiFetch('/api/workflows/payments'),
        apiFetch('/api/admin/complaints'),
      ]);
      setProfile(meRes.profile);
      if (meRes.profile) {
        setCForm({
          clientType: meRes.profile.ClientType || 'Organization',
          displayName: meRes.profile.ClientName || '',
          contactPerson: meRes.profile.ContactPerson || '',
          industry: meRes.profile.Industry || '',
          country: meRes.profile.Country || '',
          companySize: meRes.profile.CompanySize || '11-50',
          website: meRes.profile.Website || '',
          avatarURL: meRes.profile.AvatarURL || '',
          description: meRes.profile.Description || '',
        });
      }
      setProjects(prjRes.projects || []);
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

  // Live SQL UDF fee preview whenever client types a milestone payment amount
  useEffect(() => {
    const val = Number(payDraft.amount);
    if (!payDraft.assignmentId || !Number.isFinite(val) || val <= 0) {
      setFeePreview(null);
      return;
    }
    const t = setTimeout(() => {
      apiFetch(`/api/workflows/payments/fee-preview?amount=${val}`)
        .then(setFeePreview)
        .catch(() => {});
    }, 150);
    return () => clearTimeout(t);
  }, [payDraft.amount, payDraft.assignmentId]);

  async function handleCreateProject(e) {
    e.preventDefault();
    setBusy(true);
    try {
      const cleanReqs = projForm.requirements.filter((r) => r.description.trim());
      await apiFetch('/api/marketplace/projects', {
        method: 'POST',
        body: {
          ...projForm,
          budgetMin: Number(projForm.budgetMin),
          budgetMax: Number(projForm.budgetMax),
          requirements: cleanReqs,
        },
      });
      setProjForm({
        categoryId: '1',
        title: '',
        description: '',
        budgetType: 'Fixed',
        budgetMin: '4000',
        budgetMax: '6500',
        experienceLevel: 'Intermediate',
        deadline: '2027-03-31',
        skillIds: [],
        requirements: [{ requirementType: 'Technical', description: '', priority: 'High', isMandatory: true }],
      });
      notify('AI Project posted via sp_CreateProject with skills & requirements!', 'success');
      setTab('projects');
      await loadAll();
      onGlobalRefresh?.();
    } catch (err) {
      notify(err.message, 'error');
    } finally {
      setBusy(false);
    }
  }

  async function handleAssign(proposalId, name) {
    setBusy(true);
    try {
      await apiFetch('/api/workflows/assignments', { method: 'POST', body: { proposalId } });
      notify(`${name} assigned via sp_AssignFreelancer! Trigger updated project status to In Progress.`, 'success');
      await loadAll();
      onGlobalRefresh?.();
    } catch (err) {
      notify(err.message, 'error');
    } finally {
      setBusy(false);
    }
  }

  async function handleRecordPayment(e) {
    e.preventDefault();
    setBusy(true);
    try {
      // Brief realistic sandbox gateway authorization pause
      await new Promise((r) => setTimeout(r, 550));

      const isCard = payDraft.paymentMethod === 'Stripe' || payDraft.paymentMethod === 'Credit Card';
      const paymentStatus = isCard ? getCardOutcome(demoCard.number) : 'Completed';
      const cardTag = buildCardSummary(payDraft.paymentMethod, demoCard);
      const combinedNotes = `${payDraft.notes ? `${payDraft.notes} · ` : ''}[${cardTag}]`.slice(0, 255);

      const res = await apiFetch('/api/workflows/payments', {
        method: 'POST',
        body: {
          assignmentId: payDraft.assignmentId,
          amount: Number(payDraft.amount),
          paymentMethod: payDraft.paymentMethod,
          paymentStatus,
          notes: combinedNotes,
        },
      });
      const p = res.payment;
      if (paymentStatus === 'Failed') {
        notify(
          `Demo Gateway Declined (${p.TransactionRef}): Failed payment logged — contract balance unchanged (${formatMoney(p.AssignmentOutstanding)} remaining).`,
          'error'
        );
      } else if (paymentStatus === 'Pending') {
        notify(
          `Pending Hold Created (${p.TransactionRef}): Awaiting settlement in Admin Console → Payments Control.`,
          'info'
        );
      } else {
        notify(
          `Payment Approved (${p.TransactionRef}) via ${cardTag}! Contract is now "${p.AssignmentPaymentStatus}" (Outstanding: ${formatMoney(p.AssignmentOutstanding)}).`,
          'success'
        );
      }
      setPayDraft({ assignmentId: null, amount: '', paymentMethod: 'Stripe', notes: '' });
      await loadAll();
      onGlobalRefresh?.();
    } catch (err) {
      notify(err.message, 'error');
    } finally {
      setBusy(false);
    }
  }

  async function updateAssignmentStatus(assignmentId, assignmentStatus) {
    setBusy(true);
    try {
      await apiFetch(`/api/workflows/assignments/${assignmentId}`, {
        method: 'PATCH',
        body: { assignmentStatus },
      });
      notify(
        assignmentStatus === 'Completed'
          ? 'Assignment Completed! Trigger closed the parent project.'
          : 'Assignment Terminated! Trigger re-opened the parent project.',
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
      notify('Freelancer review recorded via sp_SubmitReview!', 'success');
      await loadAll();
      onGlobalRefresh?.();
    } catch (err) {
      notify(err.message, 'error');
    } finally {
      setBusy(false);
    }
  }

  async function saveProfile(e) {
    e.preventDefault();
    setBusy(true);
    try {
      await apiFetch('/api/profiles/client', { method: 'PUT', body: cForm });
      notify('Organization profile updated.', 'success');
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
      setComplaintForm({ category: 'Quality', subject: '', description: '', priority: 'Medium' });
      notify('Dispute submitted to Administrative Staff.', 'success');
      await loadAll();
    } catch (err) {
      notify(err.message, 'error');
    } finally {
      setBusy(false);
    }
  }

  function toggleSkill(id) {
    setProjForm((prev) => ({
      ...prev,
      skillIds: prev.skillIds.includes(id)
        ? prev.skillIds.filter((s) => s !== id)
        : [...prev.skillIds, id],
    }));
  }

  const pendingProposals = proposals.filter((p) => ['Pending', 'Shortlisted'].includes(p.ProposalStatus));

  return (
    <div>
      <div className="workspace-banner">
        <div className="container">
          <div className="flex-between flex-wrap">
            <div className="flex-center gap-4">
              <Avatar src={profile?.AvatarURL} name={profile?.ClientName || user.DisplayName} size="lg" />
              <div>
                <span className="dark-pill">CLIENT / ORGANIZATION WORKSPACE</span>
                <h1 style={{ margin: '8px 0 4px', fontSize: '1.7rem', fontWeight: 700 }}>
                  {profile?.ClientName || user.DisplayName}
                </h1>
                <div style={{ color: 'var(--ink-secondary)', fontSize: '0.9rem' }}>
                  {profile?.Industry} · {profile?.Country} · Contact: {profile?.ContactPerson}
                </div>
              </div>
            </div>
            <div className="flex gap-3 flex-wrap">
              <div className="fee-preview-box" style={{ margin: 0, padding: '10px 16px' }}>
                <div className="text-xs" style={{ color: 'var(--ink-secondary)' }}>Total Spent</div>
                <div className="font-bold mono" style={{ fontSize: '1.2rem', color: 'var(--emerald)' }}>
                  {formatMoney(profile?.TotalSpent)}
                </div>
              </div>
              <div className="fee-preview-box" style={{ margin: 0, padding: '10px 16px' }}>
                <div className="text-xs" style={{ color: 'var(--ink-secondary)' }}>Outstanding</div>
                <div className="font-bold mono" style={{ fontSize: '1.2rem', color: 'var(--amber)' }}>
                  {formatMoney(profile?.OutstandingBalance)}
                </div>
              </div>
              <button className="btn btn-accent" onClick={() => setTab('post')}>
                <PlusCircle size={16} /> Post AI Project
              </button>
            </div>
          </div>
        </div>
      </div>

      <div className="container">
        <div className="workspace-tabs">
          <button className={`tab-btn ${tab === 'projects' ? 'active' : ''}`} onClick={() => setTab('projects')}>
            <Briefcase size={15} /> My Projects & Proposals ({projects.length})
          </button>
          <button className={`tab-btn ${tab === 'post' ? 'active' : ''}`} onClick={() => setTab('post')}>
            <PlusCircle size={15} /> Post New Project
          </button>
          <button className={`tab-btn ${tab === 'assignments' ? 'active' : ''}`} onClick={() => setTab('assignments')}>
            <CreditCard size={15} /> Contracts & Payments ({assignments.length})
          </button>
          <button className={`tab-btn ${tab === 'profile' ? 'active' : ''}`} onClick={() => setTab('profile')}>
            <Building2 size={15} /> Organization Profile
          </button>
          <button className={`tab-btn ${tab === 'disputes' ? 'active' : ''}`} onClick={() => setTab('disputes')}>
            <AlertTriangle size={15} /> Support & Disputes ({complaints.length})
          </button>
        </div>

        {/* TAB 1: PROJECTS & INCOMING PROPOSALS */}
        {tab === 'projects' && (
          <div>
            {pendingProposals.length > 0 && (
              <div className="card mb-4" style={{ borderColor: 'var(--accent)', background: 'var(--accent-glow)' }}>
                <div className="flex-between mb-3">
                  <div>
                    <h3 style={{ margin: 0 }}>Incoming Proposals Ready for Selection ({pendingProposals.length})</h3>
                    <div className="text-xs text-muted">
                      Accepting a bid runs <span className="mono">sp_AssignFreelancer</span> +{' '}
                      <span className="mono">trg_Assignment_AfterInsert</span> automatically.
                    </div>
                  </div>
                </div>
                <div className="table-wrap">
                  <table>
                    <thead>
                      <tr>
                        <th>Project</th>
                        <th>Freelancer</th>
                        <th>Skill Match</th>
                        <th>Bid</th>
                        <th>Est. Days</th>
                        <th>Status</th>
                        <th>Action</th>
                      </tr>
                    </thead>
                    <tbody>
                      {pendingProposals.map((pr) => (
                        <tr key={pr.ProposalID}>
                          <td className="font-bold">{pr.ProjectTitle}</td>
                          <td>
                            <div className="font-bold">{pr.FreelancerName}</div>
                            <div className="text-xs text-muted">{pr.ProfessionalTitle}</div>
                          </td>
                          <td>
                            <span className="badge badge-accent">{Number(pr.SkillMatchPercent).toFixed(0)}%</span>
                          </td>
                          <td className="mono font-bold">{formatMoney(pr.BidAmount)}</td>
                          <td>{pr.EstimatedDays}d</td>
                          <td><span className="badge badge-sky">{pr.ProposalStatus}</span></td>
                          <td>
                            <button
                              className="btn btn-emerald btn-xs"
                              disabled={busy}
                              onClick={() => handleAssign(pr.ProposalID, pr.FreelancerName)}
                            >
                              <UserCheck size={13} /> Accept & Assign
                            </button>
                          </td>
                        </tr>
                      ))}
                    </tbody>
                  </table>
                </div>
              </div>
            )}

            <div className="card-grid-2">
              {projects.map((p) => (
                <div key={p.ProjectID} className="card interactive" onClick={() => onOpenProject(p.ProjectID)}>
                  <div className="flex-between">
                    <span className={`badge ${p.ProjectStatus === 'Open' ? 'badge-emerald' : p.ProjectStatus === 'In Progress' ? 'badge-sky' : 'badge-accent'}`}>
                      {p.ProjectStatus}
                    </span>
                    <span className="mono font-bold text-sm">
                      {formatMoney(p.BudgetMin)} – {formatMoney(p.BudgetMax)}
                    </span>
                  </div>
                  <div className="font-bold mt-2" style={{ fontSize: '1.04rem' }}>{p.Title}</div>
                  <p className="text-xs text-secondary mt-2" style={{ margin: '6px 0 10px' }}>{p.Description}</p>
                  <div className="flex-between text-xs text-muted" style={{ marginTop: 'auto', paddingTop: 10, borderTop: '1px solid var(--border)' }}>
                    <span>{p.ProposalCount} proposals · {p.RequirementCount} requirements</span>
                    <span>{p.AssignedFreelancerName ? `Assigned: ${p.AssignedFreelancerName}` : 'Click to inspect proposals'}</span>
                  </div>
                </div>
              ))}
            </div>
          </div>
        )}

        {/* TAB 2: POST NEW PROJECT (sp_CreateProject) */}
        {tab === 'post' && (
          <form onSubmit={handleCreateProject} className="card">
            <h3 style={{ marginTop: 0 }}>Post a Scoped AI Project (<span className="mono">sp_CreateProject</span>)</h3>
            <p className="text-sm text-muted" style={{ marginTop: -8, marginBottom: 18 }}>
              Creates the project, required M:N AI skills, and structured ProjectRequirements inside one atomic SQL Server transaction.
            </p>
            <div className="grid-form-2 mb-3">
              <div className="field">
                <label>Project Title *</label>
                <input
                  className="input"
                  required
                  placeholder="e.g. Enterprise Customer Support RAG Agent"
                  value={projForm.title}
                  onChange={(e) => setProjForm({ ...projForm, title: e.target.value })}
                />
              </div>
              <div className="field">
                <label>AI Domain Category *</label>
                <select
                  className="select"
                  value={projForm.categoryId}
                  onChange={(e) => setProjForm({ ...projForm, categoryId: e.target.value })}
                >
                  {(meta?.categories || []).filter((c) => c.IsActive).map((c) => (
                    <option key={c.CategoryID} value={c.CategoryID}>{c.CategoryName}</option>
                  ))}
                </select>
              </div>
              <div className="field">
                <label>Budget Type</label>
                <select
                  className="select"
                  value={projForm.budgetType}
                  onChange={(e) => setProjForm({ ...projForm, budgetType: e.target.value })}
                >
                  <option value="Fixed">Fixed Price</option>
                  <option value="Hourly">Hourly Rate</option>
                </select>
              </div>
              <div className="field">
                <label>Experience Level</label>
                <select
                  className="select"
                  value={projForm.experienceLevel}
                  onChange={(e) => setProjForm({ ...projForm, experienceLevel: e.target.value })}
                >
                  <option value="Entry">Entry</option>
                  <option value="Intermediate">Intermediate</option>
                  <option value="Expert">Expert</option>
                </select>
              </div>
              <div className="field">
                <label>Minimum Budget (USD) *</label>
                <input
                  className="input"
                  type="number"
                  min="1"
                  required
                  value={projForm.budgetMin}
                  onChange={(e) => setProjForm({ ...projForm, budgetMin: e.target.value })}
                />
              </div>
              <div className="field">
                <label>Maximum Budget (USD) *</label>
                <input
                  className="input"
                  type="number"
                  min="1"
                  required
                  value={projForm.budgetMax}
                  onChange={(e) => setProjForm({ ...projForm, budgetMax: e.target.value })}
                />
              </div>
              <div className="field">
                <label>Target Deadline</label>
                <input
                  className="input"
                  type="date"
                  value={projForm.deadline}
                  onChange={(e) => setProjForm({ ...projForm, deadline: e.target.value })}
                />
              </div>
            </div>

            <div className="field mb-4">
              <label>Project Brief & Technical Context *</label>
              <textarea
                className="textarea"
                required
                placeholder="Describe dataset sources, model objectives, latency/accuracy targets, and deployment environment..."
                value={projForm.description}
                onChange={(e) => setProjForm({ ...projForm, description: e.target.value })}
              />
            </div>

            <div className="field mb-4">
              <label>Required AI Skills (used for automated Freelancer Skill Match %)</label>
              <div className="tag-list">
                {(meta?.skills || []).map((sk) => {
                  const active = projForm.skillIds.includes(sk.SkillID);
                  return (
                    <button
                      type="button"
                      key={sk.SkillID}
                      className={`chip ${active ? 'active' : ''}`}
                      style={{ padding: '4px 10px', fontSize: '0.75rem' }}
                      onClick={() => toggleSkill(sk.SkillID)}
                    >
                      {sk.SkillName}
                    </button>
                  );
                })}
              </div>
            </div>

            <div className="mb-4">
              <div className="flex-between mb-3" style={{ marginBottom: 8 }}>
                <label className="font-bold text-sm">Structured Project Requirements</label>
                <button
                  type="button"
                  className="btn btn-secondary btn-xs"
                  onClick={() =>
                    setProjForm({
                      ...projForm,
                      requirements: [
                        ...projForm.requirements,
                        { requirementType: 'Deliverable', description: '', priority: 'Medium', isMandatory: true },
                      ],
                    })
                  }
                >
                  <Plus size={13} /> Add Requirement Row
                </button>
              </div>
              <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
                {projForm.requirements.map((req, idx) => (
                  <div key={idx} className="filter-panel" style={{ margin: 0, padding: 10 }}>
                    <select
                      className="select"
                      style={{ width: 135 }}
                      value={req.requirementType}
                      onChange={(e) => {
                        const copy = [...projForm.requirements];
                        copy[idx].requirementType = e.target.value;
                        setProjForm({ ...projForm, requirements: copy });
                      }}
                    >
                      {['Functional', 'Technical', 'Data', 'Deliverable', 'Compliance'].map((t) => (
                        <option key={t} value={t}>{t}</option>
                      ))}
                    </select>
                    <select
                      className="select"
                      style={{ width: 115 }}
                      value={req.priority}
                      onChange={(e) => {
                        const copy = [...projForm.requirements];
                        copy[idx].priority = e.target.value;
                        setProjForm({ ...projForm, requirements: copy });
                      }}
                    >
                      {['Low', 'Medium', 'High', 'Critical'].map((p) => (
                        <option key={p} value={p}>{p}</option>
                      ))}
                    </select>
                    <input
                      className="input"
                      style={{ flex: 1 }}
                      placeholder="e.g. Achieve >= 92% F1 score on holdout test set"
                      value={req.description}
                      onChange={(e) => {
                        const copy = [...projForm.requirements];
                        copy[idx].description = e.target.value;
                        setProjForm({ ...projForm, requirements: copy });
                      }}
                    />
                    {projForm.requirements.length > 1 && (
                      <button
                        type="button"
                        className="btn btn-danger btn-xs"
                        onClick={() =>
                          setProjForm({
                            ...projForm,
                            requirements: projForm.requirements.filter((_, i) => i !== idx),
                          })
                        }
                      >
                        <Trash2 size={13} />
                      </button>
                    )}
                  </div>
                ))}
              </div>
            </div>

            <button className="btn btn-accent" disabled={busy}>
              <PlusCircle size={16} /> Publish AI Project to Marketplace
            </button>
          </form>
        )}

        {/* TAB 3: CONTRACTS & PAYMENTS */}
        {tab === 'assignments' && (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 16 }}>
            {assignments.map((a) => (
              <div key={a.AssignmentID} className="card">
                <div className="flex-between flex-wrap">
                  <div>
                    <div className="flex-center gap-2">
                      <span className={`badge ${a.AssignmentStatus === 'Active' ? 'badge-sky' : a.AssignmentStatus === 'Completed' ? 'badge-emerald' : 'badge-rose'}`}>
                        {a.AssignmentStatus}
                      </span>
                      <span className={`badge ${a.PaymentStatus === 'Fully Paid' ? 'badge-emerald' : a.PaymentStatus === 'Partially Paid' ? 'badge-amber' : 'badge-neutral'}`}>
                        {a.PaymentStatus}
                      </span>
                    </div>
                    <h3 style={{ margin: '8px 0 4px', cursor: 'pointer' }} onClick={() => onOpenProject(a.ProjectID)}>
                      {a.ProjectTitle}
                    </h3>
                    <div className="text-xs text-muted">
                      Freelancer: <strong>{a.FreelancerName}</strong> · Progress {a.ProgressPercent}% · Due {formatDate(a.DueDate)}
                    </div>
                  </div>
                  <div style={{ textAlign: 'right' }}>
                    <div className="font-bold mono" style={{ fontSize: '1.15rem' }}>{formatMoney(a.AgreedAmount)}</div>
                    <div className="text-xs text-muted">
                      Paid <strong style={{ color: 'var(--emerald)' }}>{formatMoney(a.AmountPaid)}</strong> · Outstanding{' '}
                      <strong style={{ color: 'var(--amber)' }}>{formatMoney(a.OutstandingAmount)}</strong>
                    </div>
                  </div>
                </div>

                <div className="flex gap-2 mt-4 flex-wrap">
                  {Number(a.OutstandingAmount) > 0 && a.AssignmentStatus !== 'Terminated' && (
                    <button
                      className="btn btn-primary btn-xs"
                      onClick={() =>
                        setPayDraft({
                          assignmentId: a.AssignmentID,
                          amount: String(a.OutstandingAmount),
                          paymentMethod: 'Stripe',
                          notes: `Milestone settlement for ${a.ProjectTitle}`,
                        })
                      }
                    >
                      <CreditCard size={13} /> Record Payment ({formatMoney(a.OutstandingAmount)} due)
                    </button>
                  )}
                  {a.AssignmentStatus === 'Active' && (
                    <>
                      <button
                        className="btn btn-emerald btn-xs"
                        disabled={busy}
                        onClick={() => updateAssignmentStatus(a.AssignmentID, 'Completed')}
                      >
                        <CheckCircle2 size={13} /> Approve & Complete Project
                      </button>
                      <button
                        className="btn btn-danger btn-xs"
                        disabled={busy}
                        onClick={() => updateAssignmentStatus(a.AssignmentID, 'Terminated')}
                      >
                        <XCircle size={13} /> Terminate Contract
                      </button>
                    </>
                  )}
                  {a.AssignmentStatus === 'Completed' && !a.ClientReviewed && (
                    <button
                      className="btn btn-accent btn-xs"
                      onClick={() => setReviewDraft({ assignmentId: a.AssignmentID, rating: 5, comment: '' })}
                    >
                      <Star size={13} /> Rate & Review {a.FreelancerName}
                    </button>
                  )}
                  {a.ClientReviewed === 1 && <span className="badge badge-emerald">Freelancer Reviewed</span>}
                </div>

                {/* Demonstration Payment Gateway Checkout */}
                {payDraft.assignmentId === a.AssignmentID && (
                  <form onSubmit={handleRecordPayment} className="card mt-3" style={{ background: 'var(--bg-page)', padding: 20 }}>
                    <div className="flex-between flex-wrap mb-3">
                      <div className="font-bold text-sm">
                        Milestone Checkout · Demonstration Payment Gateway
                      </div>
                      <span className="text-xs text-muted">Max remaining: {formatMoney(a.OutstandingAmount)}</span>
                    </div>

                    <div className="grid-form-2 mb-3">
                      <div className="field">
                        <label>Payment Amount (USD) *</label>
                        <input
                          className="input mono"
                          type="number"
                          step="0.01"
                          min="1"
                          max={a.OutstandingAmount}
                          required
                          value={payDraft.amount}
                          onChange={(e) => setPayDraft({ ...payDraft, amount: e.target.value })}
                        />
                      </div>
                      <div className="field">
                        <label>Milestone Notes</label>
                        <input
                          className="input"
                          value={payDraft.notes}
                          onChange={(e) => setPayDraft({ ...payDraft, notes: e.target.value })}
                        />
                      </div>
                    </div>

                    {feePreview && (
                      <div className="alert alert-info" style={{ marginBottom: 14 }}>
                        <strong>Live Fee Breakdown:</strong> Platform Fee{' '}
                        <span className="mono font-bold">{formatMoney(feePreview.PlatformFee)}</span> · Freelancer Net Payout{' '}
                        <span className="mono font-bold">{formatMoney(feePreview.FreelancerPayout)}</span>
                      </div>
                    )}

                    <DemoPaymentGateway
                      paymentMethod={payDraft.paymentMethod}
                      onChangeMethod={(m) => setPayDraft({ ...payDraft, paymentMethod: m })}
                      card={demoCard}
                      onChangeCard={setDemoCard}
                      allowPendingAndFailed
                    />

                    <div className="flex gap-2 mt-4">
                      <button className="btn btn-emerald btn-sm" disabled={busy}>
                        <CreditCard size={14} />{' '}
                        {busy ? 'Authorizing with Demo Gateway...' : `Authorize & Pay ${formatMoney(payDraft.amount)}`}
                      </button>
                      <button
                        type="button"
                        className="btn btn-ghost btn-sm"
                        disabled={busy}
                        onClick={() => setPayDraft({ assignmentId: null, amount: '', paymentMethod: 'Stripe', notes: '' })}
                      >
                        Cancel
                      </button>
                    </div>
                  </form>
                )}

                {/* Inline Freelancer Review Form */}
                {reviewDraft.assignmentId === a.AssignmentID && (
                  <form onSubmit={submitReview} className="card mt-3" style={{ background: 'var(--bg-subtle)', padding: 14 }}>
                    <div className="font-bold text-sm mb-3">Rate & Review {a.FreelancerName}</div>
                    <div className="grid-form-2 mb-3">
                      <div className="field">
                        <label>Rating (1-5)</label>
                        <select className="select" value={reviewDraft.rating} onChange={(e) => setReviewDraft({ ...reviewDraft, rating: Number(e.target.value) })}>
                          {[5, 4, 3, 2, 1].map((r) => <option key={r} value={r}>{r} Stars</option>)}
                        </select>
                      </div>
                      <div className="field">
                        <label>Review Comment</label>
                        <input
                          className="input"
                          required
                          placeholder="Comment on model quality, delivery speed, and engineering rigor..."
                          value={reviewDraft.comment}
                          onChange={(e) => setReviewDraft({ ...reviewDraft, comment: e.target.value })}
                        />
                      </div>
                    </div>
                    <div className="flex gap-2">
                      <button className="btn btn-primary btn-xs" disabled={busy}>Submit Review</button>
                      <button type="button" className="btn btn-ghost btn-xs" onClick={() => setReviewDraft({ assignmentId: null, rating: 5, comment: '' })}>Cancel</button>
                    </div>
                  </form>
                )}
              </div>
            ))}

            {/* Payment Ledger */}
            <h3 style={{ margin: '12px 0 0' }}>Payment History ({payments.length})</h3>
            <div className="table-wrap">
              <table>
                <thead>
                  <tr>
                    <th>Txn Ref</th>
                    <th>Project</th>
                    <th>Freelancer</th>
                    <th>Amount</th>
                    <th>Fee</th>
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
                      <td>{py.FreelancerName}</td>
                      <td className="mono font-bold">{formatMoney(py.Amount)}</td>
                      <td className="mono text-muted">{formatMoney(py.PlatformFee)}</td>
                      <td>{py.PaymentMethod}</td>
                      <td><span className={`badge ${py.PaymentStatus === 'Completed' ? 'badge-emerald' : py.PaymentStatus === 'Pending' ? 'badge-amber' : 'badge-rose'}`}>{py.PaymentStatus}</span></td>
                      <td className="text-xs text-muted">{formatDate(py.PaymentDate)}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </div>
        )}

        {/* TAB 4: ORGANIZATION PROFILE */}
        {tab === 'profile' && cForm && (
          <form onSubmit={saveProfile} className="card" style={{ maxWidth: 680 }}>
            <h3 style={{ marginTop: 0 }}>Edit Client / Organization Profile</h3>
            <div className="flex-center gap-3 mb-4" style={{ padding: 12, borderRadius: 12, background: 'var(--bg-elevated)', border: '1px solid var(--border)' }}>
              <Avatar src={cForm.avatarURL} name={cForm.displayName} size="lg" />
              <div className="field" style={{ flex: 1 }}>
                <label>Organization Logo / Profile Picture URL</label>
                <input
                  className="input"
                  placeholder="https://example.com/logo.png or /avatars/client-1.svg"
                  value={cForm.avatarURL}
                  onChange={(e) => setCForm({ ...cForm, avatarURL: e.target.value })}
                />
              </div>
            </div>
            <div className="grid-form-2 mb-3">
              <div className="field">
                <label>Display / Organization Name</label>
                <input className="input" required value={cForm.displayName} onChange={(e) => setCForm({ ...cForm, displayName: e.target.value })} />
              </div>
              <div className="field">
                <label>Contact Person</label>
                <input className="input" required value={cForm.contactPerson} onChange={(e) => setCForm({ ...cForm, contactPerson: e.target.value })} />
              </div>
              <div className="field">
                <label>Industry</label>
                <input className="input" required value={cForm.industry} onChange={(e) => setCForm({ ...cForm, industry: e.target.value })} />
              </div>
              <div className="field">
                <label>Country</label>
                <input className="input" required value={cForm.country} onChange={(e) => setCForm({ ...cForm, country: e.target.value })} />
              </div>
              <div className="field">
                <label>Company Size</label>
                <select className="select" value={cForm.companySize} onChange={(e) => setCForm({ ...cForm, companySize: e.target.value })}>
                  {['1', '2-10', '11-50', '51-200', '201-1000', '1000+'].map((sz) => <option key={sz} value={sz}>{sz}</option>)}
                </select>
              </div>
              <div className="field">
                <label>Website</label>
                <input className="input" value={cForm.website} onChange={(e) => setCForm({ ...cForm, website: e.target.value })} />
              </div>
            </div>
            <div className="field mb-4">
              <label>Organization Overview</label>
              <textarea className="textarea" value={cForm.description} onChange={(e) => setCForm({ ...cForm, description: e.target.value })} />
            </div>
            <button className="btn btn-primary" disabled={busy}>Save Organization Profile</button>
          </form>
        )}

        {/* TAB 5: SUPPORT & DISPUTES */}
        {tab === 'disputes' && (
          <div className="card-grid-2">
            <form onSubmit={submitComplaint} className="card">
              <h3 style={{ marginTop: 0 }}>Submit Dispute / Support Request</h3>
              <div className="grid-form-2 mb-3">
                <div className="field">
                  <label>Category</label>
                  <select className="select" value={complaintForm.category} onChange={(e) => setComplaintForm({ ...complaintForm, category: e.target.value })}>
                    {['Payment', 'Quality', 'Communication', 'Deadline', 'Fraud', 'Other'].map((c) => <option key={c} value={c}>{c}</option>)}
                  </select>
                </div>
                <div className="field">
                  <label>Priority</label>
                  <select className="select" value={complaintForm.priority} onChange={(e) => setComplaintForm({ ...complaintForm, priority: e.target.value })}>
                    {['Low', 'Medium', 'High', 'Critical'].map((p) => <option key={p} value={p}>{p}</option>)}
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
              <button className="btn btn-primary" disabled={busy}>Submit Dispute</button>
            </form>

            <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
              {complaints.map((cm) => (
                <div key={cm.ComplaintID} className="card">
                  <div className="flex-between">
                    <span className="badge badge-neutral">{cm.Category} · {cm.Priority}</span>
                    <span className={`badge ${cm.ComplaintStatus === 'Resolved' ? 'badge-emerald' : 'badge-amber'}`}>{cm.ComplaintStatus}</span>
                  </div>
                  <div className="font-bold mt-2">{cm.Subject}</div>
                  <p className="text-xs text-secondary mt-2" style={{ margin: '6px 0' }}>{cm.Description}</p>
                  {cm.Resolution && (
                    <div className="alert alert-success" style={{ margin: '8px 0 0', padding: '8px 10px', fontSize: '0.78rem' }}>
                      <strong>Admin Resolution:</strong> {cm.Resolution}
                    </div>
                  )}
                </div>
              ))}
            </div>
          </div>
        )}
      </div>
    </div>
  );
}
