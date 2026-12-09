import React, { useEffect, useState } from 'react';
import {
  Search,
  BadgeCheck,
  Star,
  Clock,
  ArrowRight,
  SlidersHorizontal,
  Sparkles,
  CheckCircle2,
  MapPin,
  Briefcase,
  Layers,
  Shield,
  ShoppingBag,
} from 'lucide-react';
import { apiFetch, formatMoney, formatDate } from '../api/client';
import Avatar from './Avatar';
import HeroShowcaseSlider from './HeroShowcaseSlider';

const PROJECT_STATUS_STYLE = {
  Open: 'badge-emerald',
  'In Progress': 'badge-sky',
  Completed: 'badge-accent',
  Cancelled: 'badge-rose',
  'On Hold': 'badge-amber',
};

export default function MarketplaceView({
  mode, // 'marketplace' | 'freelancers' | 'services' | 'projects'
  meta,
  publicStats,
  user,
  onNavigate,
  onOpenAuth,
  onSelectFreelancer,
  onSelectProject,
  onOrderService,
}) {
  const [search, setSearch] = useState('');
  const [categoryId, setCategoryId] = useState('');
  const [selectedSkillIds, setSelectedSkillIds] = useState([]);
  const [requireAllSkills, setRequireAllSkills] = useState(false);
  const [availability, setAvailability] = useState('');
  const [maxRate, setMaxRate] = useState('');
  const [projectStatus, setProjectStatus] = useState('');

  const [freelancers, setFreelancers] = useState([]);
  const [services, setServices] = useState([]);
  const [projects, setProjects] = useState([]);
  const [loading, setLoading] = useState(false);

  // Interactive Transparent Fee Calculator (queries dbo.fn_CalculatePlatformFee live!)
  const [feeInput, setFeeInput] = useState('5500');
  const [feePreview, setFeePreview] = useState(null);

  useEffect(() => {
    const val = Number(feeInput);
    if (!Number.isFinite(val) || val <= 0) return;
    const t = setTimeout(() => {
      apiFetch(`/api/workflows/payments/fee-preview?amount=${val}`)
        .then(setFeePreview)
        .catch(() => {});
    }, 180);
    return () => clearTimeout(t);
  }, [feeInput]);

  async function loadCatalog() {
    setLoading(true);
    try {
      const fParams = new URLSearchParams();
      if (search.trim()) fParams.set('search', search.trim());
      if (categoryId) fParams.set('categoryId', categoryId);
      if (selectedSkillIds.length) fParams.set('skills', selectedSkillIds.join(','));
      if (requireAllSkills) fParams.set('requireAll', 'true');
      if (availability) fParams.set('availability', availability);
      if (maxRate) fParams.set('maxRate', maxRate);

      const sParams = new URLSearchParams();
      if (search.trim()) sParams.set('search', search.trim());
      if (categoryId) sParams.set('categoryId', categoryId);

      const pParams = new URLSearchParams();
      if (search.trim()) pParams.set('search', search.trim());
      if (categoryId) pParams.set('categoryId', categoryId);
      if (projectStatus) pParams.set('status', projectStatus);

      const [fRes, sRes, pRes] = await Promise.all([
        apiFetch(`/api/marketplace/freelancers?${fParams.toString()}`),
        apiFetch(`/api/marketplace/services?${sParams.toString()}`),
        apiFetch(`/api/marketplace/projects?${pParams.toString()}`),
      ]);
      setFreelancers(fRes.freelancers || []);
      setServices(sRes.services || []);
      setProjects(pRes.projects || []);
    } catch {
      // Errors handled gracefully via empty state
    } finally {
      setLoading(false);
    }
  }

  useEffect(() => {
    const t = setTimeout(loadCatalog, 160);
    return () => clearTimeout(t);
  }, [search, categoryId, selectedSkillIds, requireAllSkills, availability, maxRate, projectStatus]);

  function toggleSkill(id) {
    setSelectedSkillIds((prev) =>
      prev.includes(id) ? prev.filter((x) => x !== id) : [...prev, id]
    );
  }

  const kpis = publicStats?.kpis;
  const stdFee = meta?.settings?.PLATFORM_FEE_PERCENT || '10';
  const discFee = meta?.settings?.DISCOUNT_FEE_PERCENT || '7';
  const discThresh = meta?.settings?.DISCOUNT_THRESHOLD || '5000';

  return (
    <div>
      {/* Top Interactive 2-Image Showcase Banner over Fixed Background Video Loop */}
      {mode === 'marketplace' && (
        <HeroShowcaseSlider
          onGetStarted={(slideId) => {
            if (user) {
              onNavigate(slideId === 'hire' ? 'freelancers' : 'projects');
            } else {
              onOpenAuth(slideId === 'hire' ? 'register-client' : 'register-freelancer');
            }
          }}
        />
      )}

      {/* Start Page Hero (sits transparently above the global fixed background video) */}
      {mode === 'marketplace' && (
        <section className="hero">
          <div className="container hero-inner">
            <div className="hero-grid">
              <div className="hero-content">
                <div className="hero-eyebrow">
                  <span className="hero-dot" />
                  <span>Live Microsoft SQL Server · 3NF Schema · Vetted AI Talent</span>
                </div>
                <h1>
                  Hire Vetted <span>AI Engineers</span> & Ship Production Models Faster.
                </h1>
                <p className="hero-subtitle">
                  Connect directly with specialists across Generative AI, Machine Learning, NLP,
                  Computer Vision, Deep Learning, and MLOps — with structured project requirements,
                  skill-match scoring, and transparent milestone fees.
                </p>

                <div className="hero-search-bar">
                  <div className="hero-search-input-wrap">
                    <Search size={18} className="hero-search-icon" />
                    <input
                      type="text"
                      aria-label="Search AI specialists, skills, or projects"
                      placeholder="Search RAG architects, computer vision, PyTorch, fraud models..."
                      value={search}
                      onChange={(e) => setSearch(e.target.value)}
                      onKeyDown={(e) => {
                        if (e.key === 'Enter') onNavigate('freelancers');
                      }}
                    />
                  </div>
                  <div className="hero-search-actions">
                    {search && (
                      <button
                        type="button"
                        className="btn btn-ghost btn-xs"
                        onClick={() => setSearch('')}
                      >
                        Clear
                      </button>
                    )}
                    <button
                      type="button"
                      className="btn btn-primary hero-search-submit"
                      onClick={() => onNavigate('freelancers')}
                    >
                      Find Talent <ArrowRight size={15} />
                    </button>
                  </div>
                </div>

                <div className="hero-cta-row">
                  {user ? (
                    <button
                      type="button"
                      className="btn btn-accent"
                      onClick={() => onNavigate('workspace')}
                    >
                      Open My {user.UserRole} Workspace <ArrowRight size={15} />
                    </button>
                  ) : (
                    <>
                      <button
                        type="button"
                        className="btn btn-accent"
                        onClick={() => onOpenAuth('register-client')}
                      >
                        Post an AI Project
                      </button>
                      <button
                        type="button"
                        className="btn btn-secondary"
                        onClick={() => onOpenAuth('register-freelancer')}
                      >
                        Apply as AI Freelancer
                      </button>
                    </>
                  )}
                  <button
                    type="button"
                    className="btn btn-ghost"
                    onClick={() => onNavigate('projects')}
                  >
                    Browse {kpis?.OpenProjects ?? 4} Open Projects
                  </button>
                </div>
              </div>

              {/* Transparent SQL Fee Engine Card */}
              <div className="dark-card">
                <div className="dark-card-header">
                  <span className="dark-pill">
                    <Shield size={12} /> Transparent SQL Fee Engine
                  </span>
                  <span className="fee-live-label">LIVE FEE CALCULATION</span>
                </div>

                <h2 className="fee-card-title">Zero hidden agency markups.</h2>
                <p className="fee-card-desc">
                  Flat <strong>{stdFee}%</strong> platform fee below{' '}
                  {formatMoney(discThresh)}, automatically dropping to{' '}
                  <strong style={{ color: 'var(--emerald)' }}>{discFee}%</strong> on high-value AI
                  milestones ≥ {formatMoney(discThresh)}.
                </p>

                <div className="fee-preview-box">
                  <div className="field">
                    <label htmlFor="hero-fee-input">Estimate Milestone Amount (USD)</label>
                    <div className="fee-input-wrap">
                      <span className="fee-currency-prefix">$</span>
                      <input
                        id="hero-fee-input"
                        className="input mono"
                        type="number"
                        min="100"
                        step="100"
                        value={feeInput}
                        onChange={(e) => setFeeInput(e.target.value)}
                      />
                    </div>
                  </div>

                  <div className="fee-breakdown-list">
                    <div className="fee-row">
                      <span>
                        Platform Commission (
                        {Number(feeInput) >= Number(discThresh)
                          ? `${discFee}% Discount Tier`
                          : `${stdFee}% Standard Tier`}
                        )
                      </span>
                      <strong className="mono">
                        {feePreview ? formatMoney(feePreview.PlatformFee) : '—'}
                      </strong>
                    </div>
                    <div className="fee-row highlight">
                      <span>Net Freelancer Payout</span>
                      <strong className="mono">
                        {feePreview ? formatMoney(feePreview.FreelancerPayout) : '—'}
                      </strong>
                    </div>
                  </div>
                </div>

                <div className="fee-card-footer">
                  <span className="flex-center" style={{ gap: 6 }}>
                    <CheckCircle2 size={14} color="var(--emerald)" /> Trigger-synced balances
                  </span>
                  <span className="flex-center" style={{ gap: 6 }}>
                    <CheckCircle2 size={14} color="var(--emerald)" /> Verified ratings
                  </span>
                </div>
              </div>
            </div>

            {/* Live SQL KPI Strip */}
            {kpis && (
              <div className="hero-kpi-strip">
                <div className="kpi-tile">
                  <div className="kpi-label">Vetted AI Talent</div>
                  <div className="kpi-value">{kpis.ActiveFreelancers}</div>
                  <div className="kpi-sub">Across 10 specialized AI domains</div>
                </div>
                <div className="kpi-tile">
                  <div className="kpi-label">Active & Completed Projects</div>
                  <div className="kpi-value">{kpis.TotalProjects}</div>
                  <div className="kpi-sub">
                    {kpis.OpenProjects} open · {kpis.InProgressProjects} in progress
                  </div>
                </div>
                <div className="kpi-tile">
                  <div className="kpi-label">Settled Project Volume</div>
                  <div className="kpi-value">{formatMoney(kpis.GrossPaymentVolume)}</div>
                  <div className="kpi-sub">
                    {formatMoney(kpis.TotalPlatformRevenue)} platform fees earned
                  </div>
                </div>
                <div className="kpi-tile">
                  <div className="kpi-label">Average Client Rating</div>
                  <div className="kpi-value">
                    {Number(kpis.AvgPlatformRating || 0).toFixed(2)} ★
                  </div>
                  <div className="kpi-sub">{kpis.ActiveServices} productised AI services</div>
                </div>
              </div>
            )}
          </div>
        </section>
      )}

      {/* AI Domain Category Filter Strip */}
      <div className="container">
        <div className="category-strip">
          <button
            className={`chip ${categoryId === '' ? 'active' : ''}`}
            onClick={() => setCategoryId('')}
          >
            <Sparkles size={13} /> All AI Domains
          </button>
          {(meta?.categories || [])
            .filter((c) => c.IsActive)
            .map((cat) => (
              <button
                key={cat.CategoryID}
                className={`chip ${String(categoryId) === String(cat.CategoryID) ? 'active' : ''}`}
                onClick={() =>
                  setCategoryId(String(categoryId) === String(cat.CategoryID) ? '' : String(cat.CategoryID))
                }
              >
                {cat.CategoryName}
                <span className="chip-count">({cat.ProjectCount + cat.ServiceCount})</span>
              </button>
            ))}
        </div>

        {/* Dedicated Search + Multi-Skill Filter Panel on non-hero tabs */}
        {mode !== 'marketplace' && (
          <div className="filter-panel">
            <div className="field" style={{ flex: '2 1 240px' }}>
              <label>Search Keywords</label>
              <input
                className="input"
                placeholder={`Search ${mode}...`}
                value={search}
                onChange={(e) => setSearch(e.target.value)}
              />
            </div>

            {mode === 'freelancers' && (
              <>
                <div className="field" style={{ flex: '1 1 150px' }}>
                  <label>Availability</label>
                  <select
                    className="select"
                    value={availability}
                    onChange={(e) => setAvailability(e.target.value)}
                  >
                    <option value="">Any status</option>
                    <option value="Available">Available</option>
                    <option value="Busy">Busy</option>
                  </select>
                </div>
                <div className="field" style={{ flex: '1 1 140px' }}>
                  <label>Max Hourly Rate ($)</label>
                  <input
                    className="input"
                    type="number"
                    placeholder="e.g. 150"
                    value={maxRate}
                    onChange={(e) => setMaxRate(e.target.value)}
                  />
                </div>
                <div className="field" style={{ justifyContent: 'flex-end' }}>
                  <label style={{ display: 'flex', alignItems: 'center', gap: 6, cursor: 'pointer', paddingBottom: 8 }}>
                    <input
                      type="checkbox"
                      checked={requireAllSkills}
                      onChange={(e) => setRequireAllSkills(e.target.checked)}
                    />
                    Must match ALL selected skills
                  </label>
                </div>
              </>
            )}

            {mode === 'projects' && (
              <div className="field" style={{ flex: '1 1 170px' }}>
                <label>Project Status</label>
                <select
                  className="select"
                  value={projectStatus}
                  onChange={(e) => setProjectStatus(e.target.value)}
                >
                  <option value="">All Statuses</option>
                  <option value="Open">Open</option>
                  <option value="In Progress">In Progress</option>
                  <option value="Completed">Completed</option>
                  <option value="Cancelled">Cancelled</option>
                </select>
              </div>
            )}

            {(search || categoryId || selectedSkillIds.length > 0 || availability || maxRate || projectStatus) && (
              <button
                className="btn btn-secondary btn-sm"
                onClick={() => {
                  setSearch('');
                  setCategoryId('');
                  setSelectedSkillIds([]);
                  setAvailability('');
                  setMaxRate('');
                  setProjectStatus('');
                  setRequireAllSkills(false);
                }}
              >
                Reset Filters
              </button>
            )}

            {mode === 'freelancers' && (
              <div style={{ width: '100%', paddingTop: 6, borderTop: '1px solid var(--border)' }}>
                <div className="flex-between mb-3" style={{ marginBottom: 8 }}>
                  <span className="text-xs font-bold text-secondary flex-center" style={{ gap: 6 }}>
                    <SlidersHorizontal size={13} /> Filter Freelancers by Required AI Skills (executes{' '}
                    <span className="mono">sp_FindFreelancersBySkills</span>)
                  </span>
                  {selectedSkillIds.length > 0 && (
                    <span className="badge badge-accent">{selectedSkillIds.length} skills selected</span>
                  )}
                </div>
                <div className="tag-list">
                  {(meta?.skills || []).map((sk) => {
                    const active = selectedSkillIds.includes(sk.SkillID);
                    return (
                      <button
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
            )}
          </div>
        )}

        {/* SECTION A: FREELANCERS */}
        {(mode === 'marketplace' || mode === 'freelancers') && (
          <section className="section">
            <div className="section-header">
              <div>
                <h2 className="section-title">
                  {mode === 'marketplace' ? 'Top Vetted AI Specialists' : `AI Freelancers (${freelancers.length})`}
                </h2>
                <p className="section-desc">
                  Verified machine learning, generative AI, computer vision, and MLOps specialists ranked by skill match and delivery track record.
                </p>
              </div>
              {mode === 'marketplace' && (
                <button className="btn btn-secondary btn-sm" onClick={() => onNavigate('freelancers')}>
                  Filter by AI Skills ({freelancers.length}) <ArrowRight size={14} />
                </button>
              )}
            </div>

            {loading && freelancers.length === 0 ? (
              <div className="text-muted">Querying SQL Server...</div>
            ) : freelancers.length === 0 ? (
              <div className="card text-muted">No freelancers match your current filters.</div>
            ) : (
              <div className="card-grid-3">
                {(mode === 'marketplace' ? freelancers.slice(0, 6) : freelancers).map((f) => (
                  <div
                    key={f.FreelancerID}
                    className="card interactive talent-card"
                    onClick={() => onSelectFreelancer(f.FreelancerID)}
                  >
                    <div className="talent-card-body">
                      <div className="flex-between" style={{ alignItems: 'flex-start' }}>
                        <div className="flex-center gap-3">
                          <Avatar src={f.AvatarURL} name={f.FreelancerName} />
                          <div>
                            <div className="flex-center" style={{ gap: 6 }}>
                              <span className="talent-name">{f.FreelancerName}</span>
                              {f.IsVerified && <BadgeCheck size={16} color="var(--emerald)" title="Vetted" />}
                            </div>
                            <div className="talent-meta flex-center" style={{ gap: 4, marginTop: 3 }}>
                              <MapPin size={12} />
                              <span>{f.Country}</span>
                              <span>·</span>
                              <span className="talent-meta-num">{f.ExperienceYears}y</span>
                              <span>exp</span>
                            </div>
                          </div>
                        </div>
                        <div style={{ textAlign: 'right', flexShrink: 0 }}>
                          <div className="talent-meta">
                            <span className="talent-meta-num" style={{ fontSize: '0.95rem' }}>
                              {formatMoney(f.HourlyRate)}
                            </span>
                            <span>/hr</span>
                          </div>
                          <span
                            className={`badge ${
                              f.AvailabilityStatus === 'Available' ? 'badge-emerald' : 'badge-amber'
                            }`}
                            style={{ marginTop: 6 }}
                          >
                            {f.AvailabilityStatus}
                          </span>
                        </div>
                      </div>

                      <div className="talent-role">{f.ProfessionalTitle}</div>
                      <p className="talent-bio">{f.Bio}</p>

                      {selectedSkillIds.length > 0 && (
                        <div style={{ marginBottom: 12 }}>
                          <span className="badge badge-accent">
                            {Number(f.SkillMatchPercent).toFixed(0)}% Match ({f.MatchedSkillCount}/
                            {f.RequestedSkillCount} required skills)
                          </span>
                        </div>
                      )}

                      <div className="tag-list" style={{ marginTop: 'auto', marginBottom: 14 }}>
                        {(f.SkillList || '')
                          .split(', ')
                          .filter(Boolean)
                          .slice(0, 4)
                          .map((sk) => (
                            <span key={sk} className="skill-tag">
                              {sk}
                            </span>
                          ))}
                      </div>
                    </div>

                    <div>
                      <div
                        className="flex-between talent-meta"
                        style={{ paddingTop: 12, borderTop: '1px solid var(--border)' }}
                      >
                        <span className="flex-center" style={{ gap: 5 }}>
                          <Star size={14} fill="var(--amber)" color="var(--amber)" />
                          <span className="talent-meta-num">
                            {Number(f.AvgRating) > 0 ? Number(f.AvgRating).toFixed(2) : 'New'}
                          </span>
                          {f.ReviewCount > 0 && <span>({f.ReviewCount})</span>}
                        </span>
                        <span>
                          <span className="talent-meta-num">{f.CompletedProjects}</span> completed ·{' '}
                          <span className="talent-meta-num">{f.ActiveServices}</span> services
                        </span>
                      </div>

                      <button
                        type="button"
                        className="btn-see-profile"
                        onClick={(e) => {
                          e.stopPropagation();
                          onSelectFreelancer(f.FreelancerID);
                        }}
                      >
                        See profile
                      </button>
                    </div>
                  </div>
                ))}
              </div>
            )}
          </section>
        )}

        {/* SECTION B: AI PROJECTS */}
        {(mode === 'marketplace' || mode === 'projects') && (
          <section className="section">
            <div className="section-header">
              <div>
                <h2 className="section-title">
                  {mode === 'marketplace' ? 'Live AI Projects & Scoped Briefs' : `AI Projects (${projects.length})`}
                </h2>
                <p className="section-desc">
                  Enterprise and startup AI engagements with structured technical requirements, skill matching, and milestone tracking.
                </p>
              </div>
              {mode === 'marketplace' && (
                <button className="btn btn-secondary btn-sm" onClick={() => onNavigate('projects')}>
                  View All Projects ({projects.length}) <ArrowRight size={14} />
                </button>
              )}
            </div>

            {projects.length === 0 ? (
              <div className="card text-muted">No AI projects match your current filters.</div>
            ) : (
              <div className="card-grid-2">
                {(mode === 'marketplace' ? projects.slice(0, 6) : projects).map((p) => (
                  <div
                    key={p.ProjectID}
                    className="card interactive"
                    onClick={() => onSelectProject(p.ProjectID)}
                  >
                    <div className="flex-between flex-wrap">
                      <div className="flex-center gap-2">
                        <span className={`badge ${PROJECT_STATUS_STYLE[p.ProjectStatus] || 'badge-neutral'}`}>
                          {p.ProjectStatus}
                        </span>
                        <span className="badge badge-accent">{p.CategoryName}</span>
                        <span className="badge badge-neutral">{p.ExperienceLevel}</span>
                      </div>
                      <div className="font-bold mono text-sm">
                        {formatMoney(p.BudgetMin)} – {formatMoney(p.BudgetMax)}
                        {p.BudgetType === 'Hourly' ? '/hr' : ''}
                      </div>
                    </div>

                    <div className="font-bold mt-3" style={{ fontSize: '1.04rem' }}>
                      {p.Title}
                    </div>
                    <p
                      className="text-sm text-secondary mt-2"
                      style={{
                        margin: '6px 0 12px',
                        display: '-webkit-box',
                        WebkitLineClamp: 2,
                        WebkitBoxOrient: 'vertical',
                        overflow: 'hidden',
                      }}
                    >
                      {p.Description}
                    </p>

                    <div className="tag-list" style={{ marginTop: 'auto', marginBottom: 12 }}>
                      {(p.RequiredSkills || '')
                        .split(', ')
                        .filter(Boolean)
                        .map((sk) => (
                          <span key={sk} className="skill-tag">
                            {sk}
                          </span>
                        ))}
                    </div>

                    <div
                      className="flex-between text-xs text-muted flex-wrap"
                      style={{ paddingTop: 10, borderTop: '1px solid var(--border)' }}
                    >
                      <span className="flex-center" style={{ gap: 8 }}>
                        <Avatar src={p.ClientAvatarURL} name={p.ClientName} size="sm" />
                        <span>
                          <strong style={{ color: 'var(--ink-primary)' }}>{p.ClientName}</strong> ({p.ClientCountry})
                        </span>
                      </span>
                      <span>
                        {p.ProposalCount} proposals · {p.RequirementCount} requirements · Due{' '}
                        {formatDate(p.Deadline)}
                      </span>
                    </div>
                  </div>
                ))}
              </div>
            )}
          </section>
        )}

        {/* SECTION C: PRODUCTISED AI SERVICES */}
        {(mode === 'marketplace' || mode === 'services') && (
          <section className="section">
            <div className="section-header">
              <div>
                <h2 className="section-title">
                  {mode === 'marketplace' ? 'Fixed-Scope AI Services & Blueprints' : `AI Services Catalog (${services.length})`}
                </h2>
                <p className="section-desc">
                  Ready-to-deploy AI packages and architecture sprints with transparent pricing and defined turnaround times.
                </p>
              </div>
              {mode === 'marketplace' && (
                <button className="btn btn-secondary btn-sm" onClick={() => onNavigate('services')}>
                  Explore All Services ({services.length}) <ArrowRight size={14} />
                </button>
              )}
            </div>

            {services.length === 0 ? (
              <div className="card text-muted">No AI services match your current filters.</div>
            ) : (
              <div className="card-grid-3">
                {(mode === 'marketplace' ? services.slice(0, 6) : services).map((sv) => (
                  <div
                    key={sv.ServiceID}
                    className="card interactive"
                    onClick={() => onSelectFreelancer(sv.FreelancerID)}
                  >
                    <div className="flex-between">
                      <span className="badge badge-accent">
                        <Layers size={11} /> {sv.CategoryName}
                      </span>
                      <span className="text-xs text-muted flex-center" style={{ gap: 4 }}>
                        <Clock size={12} /> {sv.DeliveryDays}d delivery
                      </span>
                    </div>

                    <div className="font-bold mt-3" style={{ fontSize: '0.98rem' }}>
                      {sv.ServiceTitle}
                    </div>
                    <p
                      className="text-xs text-secondary mt-2"
                      style={{
                        margin: '6px 0 14px',
                        display: '-webkit-box',
                        WebkitLineClamp: 3,
                        WebkitBoxOrient: 'vertical',
                        overflow: 'hidden',
                      }}
                    >
                      {sv.Description}
                    </p>

                    <div
                      className="flex-between"
                      style={{ marginTop: 'auto', paddingTop: 12, borderTop: '1px solid var(--border)' }}
                    >
                      <div className="flex-center" style={{ gap: 8 }}>
                        <Avatar src={sv.FreelancerAvatarURL} name={sv.FreelancerName} size="sm" />
                        <div>
                          <div className="font-bold text-xs flex-center" style={{ gap: 4 }}>
                            {sv.FreelancerName}
                            {sv.IsVerified && <BadgeCheck size={12} color="var(--emerald)" />}
                          </div>
                          <div className="text-xs text-muted">
                            <Star size={10} fill="var(--amber)" color="var(--amber)" style={{ verticalAlign: -1 }} />{' '}
                            {Number(sv.FreelancerRating) > 0 ? Number(sv.FreelancerRating).toFixed(2) : 'New'}
                          </div>
                        </div>
                      </div>
                      <div style={{ textAlign: 'right' }}>
                        <div className="text-xs text-muted">{sv.PricingModel}</div>
                        <div className="font-bold mono" style={{ fontSize: '1.05rem' }}>
                          {formatMoney(sv.BasePrice)}
                          {sv.PricingModel === 'Hourly' ? '/hr' : ''}
                        </div>
                      </div>
                    </div>

                    <div className="mt-3" style={{ display: 'flex', gap: 8 }}>
                      <button
                        type="button"
                        className="btn btn-primary btn-sm"
                        style={{ flex: 1 }}
                        onClick={(e) => {
                          e.stopPropagation();
                          if (user?.UserRole === 'Client') {
                            onOrderService(sv);
                          } else if (!user) {
                            onOpenAuth('login');
                          } else {
                            onSelectFreelancer(sv.FreelancerID);
                          }
                        }}
                      >
                        <ShoppingBag size={13} />{' '}
                        {user?.UserRole === 'Client'
                          ? 'Buy / Order Service'
                          : !user
                            ? 'Sign in as Client to Buy'
                            : 'View Provider'}
                      </button>
                    </div>
                  </div>
                ))}
              </div>
            )}
          </section>
        )}
      </div>
    </div>
  );
}
