import React, { useEffect, useState } from 'react';
import {
  Users,
  Tags,
  AlertTriangle,
  Settings,
  BadgeCheck,
  Plus,
  CreditCard,
  CheckCircle2,
  Sliders,
} from 'lucide-react';
import { apiFetch, formatMoney, formatDate } from '../api/client';

export default function AdminWorkspace({ user, meta, notify, onGlobalRefresh }) {
  const [tab, setTab] = useState('complaints');
  const [users, setUsers] = useState([]);
  const [complaints, setComplaints] = useState([]);
  const [payments, setPayments] = useState([]);
  const [settings, setSettings] = useState([]);
  const [busy, setBusy] = useState(false);

  // Forms
  const [userFilter, setUserFilter] = useState('');
  const [catForm, setCatForm] = useState({ categoryName: '', description: '' });
  const [skillForm, setSkillForm] = useState({ skillName: '', categoryId: '1', description: '' });
  const [resolveDraft, setResolveDraft] = useState({ id: null, status: 'Resolved', resolution: '' });
  const [settingDrafts, setSettingDrafts] = useState({});

  async function loadAll() {
    try {
      const [uRes, cRes, pRes, sRes] = await Promise.all([
        apiFetch('/api/admin/users'),
        apiFetch('/api/admin/complaints'),
        apiFetch('/api/workflows/payments'),
        apiFetch('/api/admin/settings'),
      ]);
      setUsers(uRes.users || []);
      setComplaints(cRes.complaints || []);
      setPayments(pRes.payments || []);
      setSettings(sRes.settings || []);
      const drafts = {};
      for (const s of sRes.settings || []) drafts[s.SettingKey] = s.SettingValue;
      setSettingDrafts(drafts);
    } catch (err) {
      notify(err.message, 'error');
    }
  }

  useEffect(() => {
    loadAll();
  }, [user?.UserID]);

  async function changeUserStatus(userId, accountStatus) {
    setBusy(true);
    try {
      await apiFetch(`/api/admin/users/${userId}/status`, { method: 'PATCH', body: { accountStatus } });
      notify(`Account #${userId} set to ${accountStatus}.`, 'success');
      await loadAll();
      onGlobalRefresh?.();
    } catch (err) {
      notify(err.message, 'error');
    } finally {
      setBusy(false);
    }
  }

  async function toggleVerified(freelancerId, current) {
    setBusy(true);
    try {
      await apiFetch(`/api/admin/freelancers/${freelancerId}/verify`, {
        method: 'PATCH',
        body: { isVerified: !current },
      });
      notify(`Freelancer verification badge ${!current ? 'granted' : 'revoked'}.`, 'success');
      await loadAll();
      onGlobalRefresh?.();
    } catch (err) {
      notify(err.message, 'error');
    } finally {
      setBusy(false);
    }
  }

  async function addCategory(e) {
    e.preventDefault();
    setBusy(true);
    try {
      await apiFetch('/api/admin/categories', { method: 'POST', body: catForm });
      setCatForm({ categoryName: '', description: '' });
      notify('New AI Category added to dbo.AICategory.', 'success');
      onGlobalRefresh?.();
    } catch (err) {
      notify(err.message, 'error');
    } finally {
      setBusy(false);
    }
  }

  async function addSkill(e) {
    e.preventDefault();
    setBusy(true);
    try {
      await apiFetch('/api/admin/skills', { method: 'POST', body: skillForm });
      setSkillForm({ skillName: '', categoryId: skillForm.categoryId, description: '' });
      notify('New AI Skill added to dbo.AISkill.', 'success');
      onGlobalRefresh?.();
    } catch (err) {
      notify(err.message, 'error');
    } finally {
      setBusy(false);
    }
  }

  async function resolveComplaint(e) {
    e.preventDefault();
    setBusy(true);
    try {
      await apiFetch(`/api/admin/complaints/${resolveDraft.id}`, {
        method: 'PATCH',
        body: { complaintStatus: resolveDraft.status, resolution: resolveDraft.resolution },
      });
      setResolveDraft({ id: null, status: 'Resolved', resolution: '' });
      notify('Complaint updated via sp_ResolveComplaint!', 'success');
      await loadAll();
      onGlobalRefresh?.();
    } catch (err) {
      notify(err.message, 'error');
    } finally {
      setBusy(false);
    }
  }

  async function updatePaymentStatus(paymentId, paymentStatus) {
    setBusy(true);
    try {
      const res = await apiFetch(`/api/workflows/payments/${paymentId}/status`, {
        method: 'PATCH',
        body: { paymentStatus },
      });
      const p = res.payment;
      notify(
        `Payment updated to ${paymentStatus}! Trigger trg_Payment_SyncAssignmentBalance synced assignment balance (${p.AssignmentPaymentStatus}, Outstanding: ${formatMoney(p.OutstandingAmount)}).`,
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

  async function saveSetting(key) {
    setBusy(true);
    try {
      await apiFetch(`/api/admin/settings/${key}`, {
        method: 'PUT',
        body: { settingValue: settingDrafts[key] },
      });
      notify(`PlatformSetting "${key}" updated in SQL Server.`, 'success');
      await loadAll();
      onGlobalRefresh?.();
    } catch (err) {
      notify(err.message, 'error');
    } finally {
      setBusy(false);
    }
  }

  const openComplaintsCount = complaints.filter((c) => ['Open', 'Under Review'].includes(c.ComplaintStatus)).length;
  const filteredUsers = users.filter(
    (u) =>
      !userFilter.trim() ||
      u.DisplayName.toLowerCase().includes(userFilter.toLowerCase()) ||
      u.Email.toLowerCase().includes(userFilter.toLowerCase()) ||
      u.UserRole.toLowerCase().includes(userFilter.toLowerCase())
  );

  return (
    <div>
      <div className="workspace-banner">
        <div className="container">
          <div className="flex-between flex-wrap">
            <div>
              <span className="dark-pill">ADMINISTRATIVE STAFF CONSOLE</span>
              <h1 style={{ margin: '8px 0 4px', fontSize: '1.7rem', fontWeight: 700 }}>
                Trust, Operations & Platform Governance
              </h1>
              <div style={{ color: 'var(--ink-secondary)', fontSize: '0.9rem' }}>
                Signed in as {user.DisplayName} ({user.Subtitle})
              </div>
            </div>
            <div className="flex gap-3">
              <div className="fee-preview-box" style={{ margin: 0, padding: '10px 16px' }}>
                <div className="text-xs" style={{ color: 'var(--ink-secondary)' }}>Open Disputes</div>
                <div className="font-bold mono" style={{ fontSize: '1.25rem', color: 'var(--amber)' }}>
                  {openComplaintsCount}
                </div>
              </div>
              <div className="fee-preview-box" style={{ margin: 0, padding: '10px 16px' }}>
                <div className="text-xs" style={{ color: 'var(--ink-secondary)' }}>Total Accounts</div>
                <div className="font-bold mono" style={{ fontSize: '1.25rem' }}>{users.length}</div>
              </div>
            </div>
          </div>
        </div>
      </div>

      <div className="container">
        <div className="workspace-tabs">
          <button className={`tab-btn ${tab === 'complaints' ? 'active' : ''}`} onClick={() => setTab('complaints')}>
            <AlertTriangle size={15} /> Complaints & Disputes ({openComplaintsCount} open)
          </button>
          <button className={`tab-btn ${tab === 'users' ? 'active' : ''}`} onClick={() => setTab('users')}>
            <Users size={15} /> User Accounts ({users.length})
          </button>
          <button className={`tab-btn ${tab === 'taxonomy' ? 'active' : ''}`} onClick={() => setTab('taxonomy')}>
            <Tags size={15} /> AI Categories & Skills
          </button>
          <button className={`tab-btn ${tab === 'payments' ? 'active' : ''}`} onClick={() => setTab('payments')}>
            <CreditCard size={15} /> Payments Control ({payments.length})
          </button>
          <button className={`tab-btn ${tab === 'settings' ? 'active' : ''}`} onClick={() => setTab('settings')}>
            <Settings size={15} /> Platform Settings
          </button>
        </div>

        {/* TAB 1: COMPLAINTS */}
        {tab === 'complaints' && (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
            {complaints.map((cm) => (
              <div key={cm.ComplaintID} className="card">
                <div className="flex-between flex-wrap">
                  <div className="flex-center gap-2 flex-wrap">
                    <span className="mono text-xs text-muted">#{cm.ComplaintID}</span>
                    <span className={`badge ${cm.Priority === 'Critical' ? 'badge-rose' : cm.Priority === 'High' ? 'badge-amber' : 'badge-neutral'}`}>
                      {cm.Priority}
                    </span>
                    <span className="badge badge-accent">{cm.Category}</span>
                    <span className={`badge ${cm.ComplaintStatus === 'Resolved' ? 'badge-emerald' : cm.ComplaintStatus === 'Dismissed' ? 'badge-neutral' : 'badge-sky'}`}>
                      {cm.ComplaintStatus}
                    </span>
                  </div>
                  <span className="text-xs text-muted">
                    Raised {formatDate(cm.CreatedAt)} by <strong>{cm.RaisedByName}</strong>
                    {cm.AgainstName ? ` against ${cm.AgainstName}` : ''}
                  </span>
                </div>

                <div className="font-bold mt-2">{cm.Subject}</div>
                <p className="text-sm text-secondary mt-2" style={{ margin: '6px 0 8px' }}>{cm.Description}</p>
                {cm.ProjectTitle && (
                  <div className="text-xs text-muted mb-3">Related Project: <strong>{cm.ProjectTitle}</strong></div>
                )}
                {cm.Resolution && (
                  <div className="alert alert-success" style={{ marginBottom: 10 }}>
                    <strong>Resolution ({cm.AssignedStaffName || 'Staff'}):</strong> {cm.Resolution}
                  </div>
                )}

                {resolveDraft.id === cm.ComplaintID ? (
                  <form onSubmit={resolveComplaint} className="filter-panel" style={{ margin: 0 }}>
                    <div className="field" style={{ width: 160 }}>
                      <label>New Status</label>
                      <select className="select" value={resolveDraft.status} onChange={(e) => setResolveDraft({ ...resolveDraft, status: e.target.value })}>
                        <option value="Under Review">Under Review</option>
                        <option value="Resolved">Resolved</option>
                        <option value="Dismissed">Dismissed</option>
                      </select>
                    </div>
                    <div className="field" style={{ flex: 1 }}>
                      <label>Resolution Note *</label>
                      <input
                        className="input"
                        required
                        placeholder="Document verification outcome or refund action..."
                        value={resolveDraft.resolution}
                        onChange={(e) => setResolveDraft({ ...resolveDraft, resolution: e.target.value })}
                      />
                    </div>
                    <button className="btn btn-emerald btn-sm" disabled={busy}>
                      <CheckCircle2 size={14} /> Save (<span className="mono">sp_ResolveComplaint</span>)
                    </button>
                    <button type="button" className="btn btn-ghost btn-sm" onClick={() => setResolveDraft({ id: null, status: 'Resolved', resolution: '' })}>
                      Cancel
                    </button>
                  </form>
                ) : (
                  <div>
                    <button
                      className="btn btn-secondary btn-xs"
                      onClick={() =>
                        setResolveDraft({
                          id: cm.ComplaintID,
                          status: cm.ComplaintStatus === 'Open' ? 'Resolved' : cm.ComplaintStatus,
                          resolution: cm.Resolution || '',
                        })
                      }
                    >
                      Triage / Update Resolution
                    </button>
                  </div>
                )}
              </div>
            ))}
          </div>
        )}

        {/* TAB 2: USER ACCOUNTS */}
        {tab === 'users' && (
          <div>
            <div className="filter-panel">
              <div className="field" style={{ flex: 1 }}>
                <label>Filter Accounts (Name, Email, Role)</label>
                <input
                  className="input"
                  placeholder="Search freelancers, clients, admins..."
                  value={userFilter}
                  onChange={(e) => setUserFilter(e.target.value)}
                />
              </div>
            </div>
            <div className="table-wrap">
              <table>
                <thead>
                  <tr>
                    <th>User</th>
                    <th>Role</th>
                    <th>Country</th>
                    <th>Status</th>
                    <th>Vetted</th>
                    <th>Joined</th>
                    <th>Actions</th>
                  </tr>
                </thead>
                <tbody>
                  {filteredUsers.map((u) => (
                    <tr key={u.UserID}>
                      <td>
                        <div className="font-bold">{u.DisplayName}</div>
                        <div className="text-xs text-muted">{u.Email}</div>
                      </td>
                      <td><span className="badge badge-neutral">{u.UserRole}</span></td>
                      <td>{u.Country}</td>
                      <td>
                        <span className={`badge ${u.AccountStatus === 'Active' ? 'badge-emerald' : u.AccountStatus === 'Suspended' ? 'badge-amber' : 'badge-rose'}`}>
                          {u.AccountStatus}
                        </span>
                      </td>
                      <td>
                        {u.FreelancerID ? (
                          <button
                            className={`btn btn-xs ${u.IsVerified ? 'btn-emerald' : 'btn-secondary'}`}
                            disabled={busy}
                            onClick={() => toggleVerified(u.FreelancerID, u.IsVerified)}
                          >
                            <BadgeCheck size={12} /> {u.IsVerified ? 'Verified' : 'Verify'}
                          </button>
                        ) : (
                          '—'
                        )}
                      </td>
                      <td className="text-xs text-muted">{formatDate(u.CreatedAt)}</td>
                      <td>
                        <div className="flex gap-2">
                          {u.AccountStatus !== 'Active' && (
                            <button className="btn btn-emerald btn-xs" disabled={busy} onClick={() => changeUserStatus(u.UserID, 'Active')}>
                              Activate
                            </button>
                          )}
                          {u.AccountStatus === 'Active' && u.UserID !== user.UserID && (
                            <button className="btn btn-danger btn-xs" disabled={busy} onClick={() => changeUserStatus(u.UserID, 'Suspended')}>
                              Suspend
                            </button>
                          )}
                        </div>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </div>
        )}

        {/* TAB 3: AI TAXONOMY */}
        {tab === 'taxonomy' && (
          <div className="card-grid-2">
            <div className="card">
              <h3 style={{ marginTop: 0 }}>AI Categories ({meta?.categories?.length || 0})</h3>
              <form onSubmit={addCategory} className="filter-panel" style={{ padding: 12 }}>
                <div className="field" style={{ flex: 1 }}>
                  <label>Category Name *</label>
                  <input className="input" required value={catForm.categoryName} onChange={(e) => setCatForm({ ...catForm, categoryName: e.target.value })} />
                </div>
                <div className="field" style={{ flex: 1 }}>
                  <label>Description</label>
                  <input className="input" value={catForm.description} onChange={(e) => setCatForm({ ...catForm, description: e.target.value })} />
                </div>
                <button className="btn btn-accent btn-sm" disabled={busy}><Plus size={14} /> Add</button>
              </form>
              <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
                {(meta?.categories || []).map((c) => (
                  <div key={c.CategoryID} className="flex-between" style={{ padding: '8px 12px', border: '1px solid var(--border)', borderRadius: 10 }}>
                    <div>
                      <div className="font-bold text-sm">{c.CategoryName}</div>
                      <div className="text-xs text-muted">{c.SkillCount} skills · {c.ServiceCount} services · {c.ProjectCount} projects</div>
                    </div>
                    <span className={`badge ${c.IsActive ? 'badge-emerald' : 'badge-neutral'}`}>{c.IsActive ? 'Active' : 'Disabled'}</span>
                  </div>
                ))}
              </div>
            </div>

            <div className="card">
              <h3 style={{ marginTop: 0 }}>AI Skills Taxonomy ({meta?.skills?.length || 0})</h3>
              <form onSubmit={addSkill} className="filter-panel" style={{ padding: 12 }}>
                <div className="field" style={{ flex: 1 }}>
                  <label>Skill Name *</label>
                  <input className="input" required value={skillForm.skillName} onChange={(e) => setSkillForm({ ...skillForm, skillName: e.target.value })} />
                </div>
                <div className="field" style={{ flex: 1 }}>
                  <label>Category *</label>
                  <select className="select" value={skillForm.categoryId} onChange={(e) => setSkillForm({ ...skillForm, categoryId: e.target.value })}>
                    {(meta?.categories || []).map((c) => <option key={c.CategoryID} value={c.CategoryID}>{c.CategoryName}</option>)}
                  </select>
                </div>
                <button className="btn btn-accent btn-sm" disabled={busy}><Plus size={14} /> Add</button>
              </form>
              <div className="tag-list" style={{ maxHeight: 420, overflowY: 'auto' }}>
                {(meta?.skills || []).map((sk) => (
                  <span key={sk.SkillID} className="skill-tag" style={{ padding: '5px 10px' }}>
                    <strong>{sk.SkillName}</strong> <span className="text-muted">({sk.CategoryName})</span>
                  </span>
                ))}
              </div>
            </div>
          </div>
        )}

        {/* TAB 4: PAYMENTS CONTROL */}
        {tab === 'payments' && (
          <div>
            <div className="alert alert-info">
              Changing any payment between <strong>Pending</strong>, <strong>Completed</strong>, and <strong>Refunded</strong> automatically fires{' '}
              <span className="mono font-bold">trg_Payment_SyncAssignmentBalance</span> to recalculate the contract's paid & outstanding balance!
            </div>
            <div className="table-wrap">
              <table>
                <thead>
                  <tr>
                    <th>Txn Ref</th>
                    <th>Project</th>
                    <th>Client → Freelancer</th>
                    <th>Amount</th>
                    <th>Fee</th>
                    <th>Status</th>
                    <th>Contract Status</th>
                    <th>Admin Action</th>
                  </tr>
                </thead>
                <tbody>
                  {payments.map((py) => (
                    <tr key={py.PaymentID}>
                      <td className="mono text-xs">{py.TransactionRef}</td>
                      <td className="font-bold">{py.ProjectTitle}</td>
                      <td className="text-xs">{py.ClientName} → {py.FreelancerName}</td>
                      <td className="mono font-bold">{formatMoney(py.Amount)}</td>
                      <td className="mono text-muted">{formatMoney(py.PlatformFee)}</td>
                      <td>
                        <span className={`badge ${py.PaymentStatus === 'Completed' ? 'badge-emerald' : py.PaymentStatus === 'Pending' ? 'badge-amber' : 'badge-rose'}`}>
                          {py.PaymentStatus}
                        </span>
                      </td>
                      <td className="text-xs">
                        {py.AssignmentPaymentStatus} ({formatMoney(py.OutstandingAmount)} left)
                      </td>
                      <td>
                        <div className="flex gap-2">
                          {py.PaymentStatus === 'Pending' && (
                            <button className="btn btn-emerald btn-xs" disabled={busy} onClick={() => updatePaymentStatus(py.PaymentID, 'Completed')}>
                              Settle Now
                            </button>
                          )}
                          {py.PaymentStatus === 'Completed' && (
                            <button className="btn btn-danger btn-xs" disabled={busy} onClick={() => updatePaymentStatus(py.PaymentID, 'Refunded')}>
                              Refund
                            </button>
                          )}
                        </div>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </div>
        )}

        {/* TAB 5: PLATFORM SETTINGS */}
        {tab === 'settings' && (
          <div className="card">
            <div className="flex-center gap-2 mb-3">
              <Sliders size={18} />
              <h3 style={{ margin: 0 }}>Dynamic Platform Settings (<span className="mono">dbo.PlatformSetting</span>)</h3>
            </div>
            <p className="text-sm text-muted" style={{ marginTop: 0 }}>
              Fee percentages and discount thresholds are queried dynamically by <span className="mono">dbo.fn_CalculatePlatformFee</span>.
            </p>
            <div className="table-wrap">
              <table>
                <thead>
                  <tr>
                    <th>Setting Key</th>
                    <th>Description</th>
                    <th>Value</th>
                    <th>Action</th>
                  </tr>
                </thead>
                <tbody>
                  {settings.map((s) => (
                    <tr key={s.SettingKey}>
                      <td className="mono font-bold text-xs">{s.SettingKey}</td>
                      <td className="text-xs text-secondary">{s.Description}</td>
                      <td>
                        <input
                          className="input mono"
                          style={{ maxWidth: 200 }}
                          value={settingDrafts[s.SettingKey] ?? ''}
                          onChange={(e) => setSettingDrafts({ ...settingDrafts, [s.SettingKey]: e.target.value })}
                        />
                      </td>
                      <td>
                        <button className="btn btn-primary btn-xs" disabled={busy} onClick={() => saveSetting(s.SettingKey)}>
                          Save
                        </button>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </div>
        )}
      </div>
    </div>
  );
}
