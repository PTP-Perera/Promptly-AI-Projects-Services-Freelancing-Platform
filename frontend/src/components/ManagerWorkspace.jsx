import React, { useEffect, useState } from 'react';
import {
  BarChart3,
  TrendingUp,
  FileSpreadsheet,
  Database,
  Download,
  Briefcase,
  DollarSign,
  Award,
} from 'lucide-react';
import { apiFetch, formatMoney, formatDate } from '../api/client';

function downloadCsv(filename, rows) {
  if (!rows || rows.length === 0) return;
  const headers = Object.keys(rows[0]);
  const lines = [
    headers.join(','),
    ...rows.map((r) =>
      headers
        .map((h) => `"${String(r[h] ?? '').replace(/"/g, '""')}"`)
        .join(',')
    ),
  ];
  const blob = new Blob([lines.join('\n')], { type: 'text/csv;charset=utf-8;' });
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url;
  a.download = filename;
  a.click();
  URL.revokeObjectURL(url);
}

export default function ManagerWorkspace({ user, meta, notify, onOpenProject }) {
  const [tab, setTab] = useState('overview');
  const [dashboard, setDashboard] = useState(null);
  const [revReport, setRevReport] = useState(null);
  const [projReport, setProjReport] = useState([]);
  const [sqlObjects, setSqlObjects] = useState(null);

  // Report filters
  const [revFilter, setRevFilter] = useState({ startDate: '2026-06-01', endDate: '2026-12-31', categoryId: '' });
  const [projFilter, setProjFilter] = useState({ status: '', categoryId: '' });

  async function loadDashboard() {
    try {
      const [dash, sqlObj] = await Promise.all([
        apiFetch('/api/reports/dashboard'),
        apiFetch('/api/reports/sql-objects'),
      ]);
      setDashboard(dash);
      setSqlObjects(sqlObj);
    } catch (err) {
      notify(err.message, 'error');
    }
  }

  async function loadRevenueReport() {
    try {
      const p = new URLSearchParams();
      if (revFilter.startDate) p.set('startDate', revFilter.startDate);
      if (revFilter.endDate) p.set('endDate', revFilter.endDate);
      if (revFilter.categoryId) p.set('categoryId', revFilter.categoryId);
      const res = await apiFetch(`/api/reports/revenue?${p.toString()}`);
      setRevReport(res);
    } catch (err) {
      notify(err.message, 'error');
    }
  }

  async function loadProjectReport() {
    try {
      const p = new URLSearchParams();
      if (projFilter.status) p.set('status', projFilter.status);
      if (projFilter.categoryId) p.set('categoryId', projFilter.categoryId);
      const res = await apiFetch(`/api/reports/projects?${p.toString()}`);
      setProjReport(res.projects || []);
    } catch (err) {
      notify(err.message, 'error');
    }
  }

  useEffect(() => {
    loadDashboard();
  }, [user?.UserID]);

  useEffect(() => {
    loadRevenueReport();
  }, [revFilter.startDate, revFilter.endDate, revFilter.categoryId]);

  useEffect(() => {
    loadProjectReport();
  }, [projFilter.status, projFilter.categoryId]);

  const kpis = dashboard?.kpis;
  const monthly = dashboard?.monthlyRevenue || [];
  const byCategory = dashboard?.byCategory || [];
  const maxMonthGross = Math.max(...monthly.map((m) => Number(m.GrossVolume || 0)), 1);
  const maxCatGross = Math.max(...byCategory.map((c) => Number(c.GrossVolume || 0)), 1);

  return (
    <div>
      <div className="workspace-banner">
        <div className="container">
          <div className="flex-between flex-wrap">
            <div>
              <span className="dark-pill">MANAGERS & DECISION MAKERS · ANALYTICS</span>
              <h1 style={{ margin: '8px 0 4px', fontSize: '1.7rem', fontWeight: 700 }}>
                Platform Activity, Revenue & Project Intelligence
              </h1>
              <div style={{ color: 'var(--ink-secondary)', fontSize: '0.9rem' }}>
                Powered directly by SQL Server Stored Procedures (<span className="mono">sp_GeneratePlatformDashboardReport</span>,{' '}
                <span className="mono">sp_GenerateRevenueReport</span>, <span className="mono">sp_GenerateProjectReport</span>)
              </div>
            </div>
          </div>
        </div>
      </div>

      <div className="container">
        <div className="workspace-tabs">
          <button className={`tab-btn ${tab === 'overview' ? 'active' : ''}`} onClick={() => setTab('overview')}>
            <BarChart3 size={15} /> Executive Trends
          </button>
          <button className={`tab-btn ${tab === 'revenue' ? 'active' : ''}`} onClick={() => setTab('revenue')}>
            <DollarSign size={15} /> Revenue & Payment Report
          </button>
          <button className={`tab-btn ${tab === 'projects' ? 'active' : ''}`} onClick={() => setTab('projects')}>
            <Briefcase size={15} /> Project Portfolio Report
          </button>
          <button className={`tab-btn ${tab === 'sql' ? 'active' : ''}`} onClick={() => setTab('sql')}>
            <Database size={15} /> SQL Server Objects Inspector
          </button>
        </div>

        {/* TAB 1: EXECUTIVE OVERVIEW */}
        {tab === 'overview' && kpis && (
          <div>
            <div className="hero-kpi-strip" style={{ marginTop: 0, marginBottom: 22 }}>
              <div className="kpi-tile">
                <div className="kpi-label">Gross Payment Volume</div>
                <div className="kpi-value">{formatMoney(kpis.GrossPaymentVolume)}</div>
                <div className="kpi-sub">Settled across completed & active contracts</div>
              </div>
              <div className="kpi-tile">
                <div className="kpi-label">Net Platform Revenue</div>
                <div className="kpi-value" style={{ color: 'var(--emerald)' }}>
                  {formatMoney(kpis.TotalPlatformRevenue)}
                </div>
                <div className="kpi-sub">Tiered commission (fn_CalculatePlatformFee)</div>
              </div>
              <div className="kpi-tile">
                <div className="kpi-label">Outstanding Pipeline</div>
                <div className="kpi-value" style={{ color: 'var(--amber)' }}>
                  {formatMoney(kpis.TotalOutstanding)}
                </div>
                <div className="kpi-sub">Committed milestones remaining</div>
              </div>
              <div className="kpi-tile">
                <div className="kpi-label">Marketplace Activity</div>
                <div className="kpi-value">
                  {kpis.TotalProjects} Projects
                </div>
                <div className="kpi-sub">
                  {kpis.ActiveFreelancers} freelancers · {kpis.ActiveClients} clients · {kpis.TotalProposals} bids
                </div>
              </div>
            </div>

            <div className="card-grid-2 mb-4">
              {/* Monthly Revenue Trend Chart (vw_MonthlyRevenue) */}
              <div className="card">
                <div className="flex-between mb-3">
                  <div>
                    <h3 style={{ margin: 0, display: 'flex', alignItems: 'center', gap: 7 }}>
                      <TrendingUp size={17} /> Monthly Revenue Trend
                    </h3>
                    <div className="text-xs text-muted">Source: <span className="mono">dbo.vw_MonthlyRevenue</span></div>
                  </div>
                  <span className="badge badge-emerald">Live SQL</span>
                </div>

                <div style={{ display: 'flex', alignItems: 'flex-end', gap: 14, height: 210, padding: '18px 8px 6px' }}>
                  {monthly.map((m) => {
                    const grossPct = Math.max(8, Math.round((Number(m.GrossVolume) / maxMonthGross) * 100));
                    const revPct = Math.max(4, Math.round((Number(m.PlatformRevenue) / maxMonthGross) * 100));
                    return (
                      <div key={m.YearMonth} style={{ flex: 1, display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 6, height: '100%', justifyContent: 'flex-end' }}>
                        <div className="mono text-xs font-bold" style={{ fontSize: '0.7rem' }}>
                          {formatMoney(m.GrossVolume)}
                        </div>
                        <div style={{ width: '100%', display: 'flex', gap: 4, alignItems: 'flex-end', justifyContent: 'center', flex: 1 }}>
                          <div
                            title={`Gross: ${formatMoney(m.GrossVolume)}`}
                            style={{
                              width: '54%',
                              height: `${grossPct}%`,
                              background: 'var(--accent)',
                              borderRadius: '6px 6px 2px 2px',
                            }}
                          />
                          <div
                            title={`Platform Revenue: ${formatMoney(m.PlatformRevenue)}`}
                            style={{
                              width: '28%',
                              height: `${revPct}%`,
                              background: 'var(--emerald)',
                              borderRadius: '6px 6px 2px 2px',
                            }}
                          />
                        </div>
                        <div className="mono text-xs text-muted">{m.YearMonth.slice(5)}/{m.YearMonth.slice(2, 4)}</div>
                      </div>
                    );
                  })}
                </div>
                <div className="flex-center gap-4 text-xs text-muted mt-2" style={{ justifyContent: 'center' }}>
                  <span className="flex-center" style={{ gap: 5 }}>
                    <span style={{ width: 10, height: 10, background: 'var(--accent)', borderRadius: 2, display: 'inline-block' }} /> Gross Volume
                  </span>
                  <span className="flex-center" style={{ gap: 5 }}>
                    <span style={{ width: 10, height: 10, background: 'var(--emerald)', borderRadius: 2, display: 'inline-block' }} /> Platform Commission
                  </span>
                </div>
              </div>

              {/* AI Domain Breakdown */}
              <div className="card">
                <div className="flex-between mb-3">
                  <div>
                    <h3 style={{ margin: 0 }}>Revenue & Demand by AI Domain</h3>
                    <div className="text-xs text-muted">Aggregated across 10 AI categories</div>
                  </div>
                </div>
                <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
                  {byCategory.slice(0, 7).map((cat) => {
                    const widthPct = Math.round((Number(cat.GrossVolume) / maxCatGross) * 100);
                    return (
                      <div key={cat.CategoryID}>
                        <div className="flex-between text-xs" style={{ marginBottom: 4 }}>
                          <span className="font-bold">{cat.CategoryName}</span>
                          <span className="mono text-muted">
                            {formatMoney(cat.GrossVolume)} · {cat.ProjectCount} proj · {cat.ServiceCount} svc
                          </span>
                        </div>
                        <div className="progress-track">
                          <div className="progress-fill" style={{ width: `${Math.max(4, widthPct)}%` }} />
                        </div>
                      </div>
                    );
                  })}
                </div>
              </div>
            </div>

            {/* Top Freelancers & Top Clients */}
            <div className="card-grid-2">
              <div className="card">
                <h3 style={{ marginTop: 0, display: 'flex', alignItems: 'center', gap: 7 }}>
                  <Award size={17} /> Top AI Freelancers (<span className="mono text-xs">vw_FreelancerProjectSummary</span>)
                </h3>
                <div className="table-wrap">
                  <table>
                    <thead>
                      <tr>
                        <th>Freelancer</th>
                        <th>Completed</th>
                        <th>Rating</th>
                        <th>Gross Earned</th>
                      </tr>
                    </thead>
                    <tbody>
                      {(dashboard.topFreelancers || []).map((f) => (
                        <tr key={f.FreelancerID}>
                          <td>
                            <div className="font-bold">{f.FreelancerName}</div>
                            <div className="text-xs text-muted">{f.Country}</div>
                          </td>
                          <td>{f.CompletedProjects} (+{f.ActiveProjects} active)</td>
                          <td>{Number(f.AvgRating) > 0 ? `${Number(f.AvgRating).toFixed(2)} ★` : '—'}</td>
                          <td className="mono font-bold">{formatMoney(f.GrossEarnings)}</td>
                        </tr>
                      ))}
                    </tbody>
                  </table>
                </div>
              </div>

              <div className="card">
                <h3 style={{ marginTop: 0 }}>Top Clients by Spend (<span className="mono text-xs">vw_ClientProjectSummary</span>)</h3>
                <div className="table-wrap">
                  <table>
                    <thead>
                      <tr>
                        <th>Client / Organization</th>
                        <th>Projects</th>
                        <th>Total Spent</th>
                        <th>Outstanding</th>
                      </tr>
                    </thead>
                    <tbody>
                      {(dashboard.topClients || []).map((c) => (
                        <tr key={c.ClientID}>
                          <td>
                            <div className="font-bold">{c.ClientName}</div>
                            <div className="text-xs text-muted">{c.Industry} · {c.Country}</div>
                          </td>
                          <td>{c.TotalProjects} ({c.CompletedProjects} done)</td>
                          <td className="mono font-bold" style={{ color: 'var(--emerald)' }}>{formatMoney(c.TotalSpent)}</td>
                          <td className="mono text-muted">{formatMoney(c.OutstandingBalance)}</td>
                        </tr>
                      ))}
                    </tbody>
                  </table>
                </div>
              </div>
            </div>
          </div>
        )}

        {/* TAB 2: REVENUE & PAYMENT REPORT */}
        {tab === 'revenue' && (
          <div>
            <div className="filter-panel">
              <div className="field">
                <label>Start Date</label>
                <input className="input" type="date" value={revFilter.startDate} onChange={(e) => setRevFilter({ ...revFilter, startDate: e.target.value })} />
              </div>
              <div className="field">
                <label>End Date</label>
                <input className="input" type="date" value={revFilter.endDate} onChange={(e) => setRevFilter({ ...revFilter, endDate: e.target.value })} />
              </div>
              <div className="field" style={{ minWidth: 200 }}>
                <label>AI Category</label>
                <select className="select" value={revFilter.categoryId} onChange={(e) => setRevFilter({ ...revFilter, categoryId: e.target.value })}>
                  <option value="">All Categories</option>
                  {(meta?.categories || []).map((c) => <option key={c.CategoryID} value={c.CategoryID}>{c.CategoryName}</option>)}
                </select>
              </div>
              <button
                className="btn btn-primary btn-sm"
                onClick={() => downloadCsv('promptly_revenue_report.csv', revReport?.transactions || [])}
              >
                <Download size={14} /> Export CSV
              </button>
            </div>

            {revReport?.summary && (
              <div className="hero-kpi-strip" style={{ marginTop: 0, marginBottom: 18 }}>
                <div className="kpi-tile">
                  <div className="kpi-label">Transactions</div>
                  <div className="kpi-value">{revReport.summary.TransactionCount}</div>
                </div>
                <div className="kpi-tile">
                  <div className="kpi-label">Completed Gross</div>
                  <div className="kpi-value">{formatMoney(revReport.summary.GrossVolume)}</div>
                </div>
                <div className="kpi-tile">
                  <div className="kpi-label">Platform Revenue</div>
                  <div className="kpi-value" style={{ color: 'var(--emerald)' }}>{formatMoney(revReport.summary.PlatformRevenue)}</div>
                </div>
                <div className="kpi-tile">
                  <div className="kpi-label">Freelancer Payouts</div>
                  <div className="kpi-value">{formatMoney(revReport.summary.FreelancerPayouts)}</div>
                </div>
              </div>
            )}

            <div className="table-wrap">
              <table>
                <thead>
                  <tr>
                    <th>Ref</th>
                    <th>Date</th>
                    <th>Project & Domain</th>
                    <th>Client → Freelancer</th>
                    <th>Amount</th>
                    <th>Fee</th>
                    <th>Payout</th>
                    <th>Status</th>
                  </tr>
                </thead>
                <tbody>
                  {(revReport?.transactions || []).map((t) => (
                    <tr key={t.PaymentID}>
                      <td className="mono text-xs">{t.TransactionRef}</td>
                      <td className="text-xs">{formatDate(t.PaymentDate)}</td>
                      <td>
                        <div className="font-bold">{t.ProjectTitle}</div>
                        <div className="text-xs text-muted">{t.CategoryName}</div>
                      </td>
                      <td className="text-xs">{t.ClientName} → {t.FreelancerName}</td>
                      <td className="mono font-bold">{formatMoney(t.Amount)}</td>
                      <td className="mono text-muted">{formatMoney(t.PlatformFee)}</td>
                      <td className="mono" style={{ color: 'var(--emerald)' }}>{formatMoney(t.FreelancerPayout)}</td>
                      <td><span className={`badge ${t.PaymentStatus === 'Completed' ? 'badge-emerald' : t.PaymentStatus === 'Pending' ? 'badge-amber' : 'badge-rose'}`}>{t.PaymentStatus}</span></td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </div>
        )}

        {/* TAB 3: PROJECT PORTFOLIO REPORT */}
        {tab === 'projects' && (
          <div>
            <div className="filter-panel">
              <div className="field" style={{ minWidth: 180 }}>
                <label>Project Status</label>
                <select className="select" value={projFilter.status} onChange={(e) => setProjFilter({ ...projFilter, status: e.target.value })}>
                  <option value="">All Statuses</option>
                  {['Open', 'In Progress', 'Completed', 'Cancelled', 'On Hold'].map((s) => <option key={s} value={s}>{s}</option>)}
                </select>
              </div>
              <div className="field" style={{ minWidth: 200 }}>
                <label>AI Category</label>
                <select className="select" value={projFilter.categoryId} onChange={(e) => setProjFilter({ ...projFilter, categoryId: e.target.value })}>
                  <option value="">All Categories</option>
                  {(meta?.categories || []).map((c) => <option key={c.CategoryID} value={c.CategoryID}>{c.CategoryName}</option>)}
                </select>
              </div>
              <button className="btn btn-primary btn-sm" onClick={() => downloadCsv('promptly_projects_report.csv', projReport)}>
                <FileSpreadsheet size={14} /> Export CSV
              </button>
            </div>

            <div className="table-wrap">
              <table>
                <thead>
                  <tr>
                    <th>Project</th>
                    <th>Client</th>
                    <th>Status</th>
                    <th>Proposals</th>
                    <th>Assigned To</th>
                    <th>Agreed</th>
                    <th>Paid / Outstanding</th>
                    <th>Progress</th>
                  </tr>
                </thead>
                <tbody>
                  {projReport.map((p) => (
                    <tr key={p.ProjectID}>
                      <td>
                        <button
                          className="btn btn-ghost btn-xs"
                          style={{ padding: 0, color: 'var(--accent)', fontWeight: 700, textAlign: 'left' }}
                          onClick={() => onOpenProject(p.ProjectID)}
                        >
                          {p.Title}
                        </button>
                        <div className="text-xs text-muted">{p.CategoryName}</div>
                      </td>
                      <td>{p.ClientName}</td>
                      <td><span className="badge badge-neutral">{p.ProjectStatus}</span></td>
                      <td>{p.ProposalCount}</td>
                      <td>{p.AssignedFreelancerName || '—'}</td>
                      <td className="mono">{Number(p.AgreedAmount) > 0 ? formatMoney(p.AgreedAmount) : `${formatMoney(p.BudgetMin)}–${formatMoney(p.BudgetMax)}`}</td>
                      <td className="mono text-xs">
                        {formatMoney(p.AmountPaid)} / <span className="text-muted">{formatMoney(p.OutstandingAmount)}</span>
                      </td>
                      <td className="mono">{p.ProgressPercent}%</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </div>
        )}

        {/* TAB 4: SQL SERVER LIVE OBJECTS INSPECTOR */}
        {tab === 'sql' && sqlObjects && (
          <div>
            <div className="alert alert-info">
              Live schema metadata queried directly from SQL Server system views (<span className="mono">sys.tables</span>,{' '}
              <span className="mono">sys.views</span>, <span className="mono">sys.triggers</span>,{' '}
              <span className="mono">sys.objects</span>, <span className="mono">sys.procedures</span>) on database{' '}
              <strong className="mono">{sqlObjects.database}</strong>.
            </div>
            <div className="card-grid-3">
              <div className="card">
                <h3 style={{ marginTop: 0 }}>3NF Tables ({sqlObjects.tables.length})</h3>
                <div className="tag-list">
                  {sqlObjects.tables.map((t) => <span key={t.name} className="skill-tag mono">{t.name}</span>)}
                </div>
              </div>
              <div className="card">
                <h3 style={{ marginTop: 0 }}>Views ({sqlObjects.views.length})</h3>
                <div className="tag-list">
                  {sqlObjects.views.map((v) => <span key={v.name} className="badge badge-accent mono">{v.name}</span>)}
                </div>
                <h3 style={{ marginTop: 18 }}>UDFs ({sqlObjects.functions.length})</h3>
                <div className="tag-list">
                  {sqlObjects.functions.map((f) => <span key={f.name} className="badge badge-sky mono">{f.name}</span>)}
                </div>
              </div>
              <div className="card">
                <h3 style={{ marginTop: 0 }}>Triggers ({sqlObjects.triggers.length})</h3>
                <div style={{ display: 'flex', flexDirection: 'column', gap: 6 }}>
                  {sqlObjects.triggers.map((tr) => (
                    <div key={tr.name} className="text-xs">
                      <span className="badge badge-amber mono">{tr.name}</span>{' '}
                      <span className="text-muted">on {tr.TableName}</span>
                    </div>
                  ))}
                </div>
                <h3 style={{ marginTop: 18 }}>Stored Procedures ({sqlObjects.procedures.length})</h3>
                <div className="tag-list">
                  {sqlObjects.procedures.map((sp) => <span key={sp.name} className="badge badge-emerald mono">{sp.name}</span>)}
                </div>
              </div>
            </div>
          </div>
        )}
      </div>
    </div>
  );
}
