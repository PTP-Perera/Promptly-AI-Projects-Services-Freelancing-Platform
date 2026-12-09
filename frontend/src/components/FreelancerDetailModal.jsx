import React, { useEffect, useState } from 'react';
import { X, BadgeCheck, MapPin, Star, Clock, ExternalLink, Briefcase, Layers, ShoppingBag } from 'lucide-react';
import { apiFetch, formatMoney, formatDate } from '../api/client';
import Avatar from './Avatar';

export default function FreelancerDetailModal({ freelancerId, user, onClose, onOrderService, onRequireClientAuth }) {
  const [data, setData] = useState(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');

  useEffect(() => {
    let active = true;
    setLoading(true);
    apiFetch(`/api/marketplace/freelancers/${freelancerId}`)
      .then((res) => {
        if (active) setData(res);
      })
      .catch((err) => {
        if (active) setError(err.message);
      })
      .finally(() => {
        if (active) setLoading(false);
      });
    return () => {
      active = false;
    };
  }, [freelancerId]);

  const f = data?.freelancer;

  return (
    <div className="modal-backdrop" onClick={onClose}>
      <div className="modal-card" onClick={(e) => e.stopPropagation()}>
        <div className="modal-header">
          <div className="flex-center gap-3">
            <Avatar src={f?.AvatarURL} name={f?.FreelancerName} size="lg" />
            <div>
              <div className="flex-center gap-2">
                <h2 style={{ margin: 0, fontSize: '1.25rem', fontWeight: 700 }}>
                  {f?.FreelancerName || 'Loading profile...'}
                </h2>
                {f?.IsVerified && (
                  <span className="badge badge-emerald">
                    <BadgeCheck size={13} /> Vetted AI Specialist
                  </span>
                )}
              </div>
              <div className="text-sm text-secondary">{f?.ProfessionalTitle}</div>
              {f && (
                <div className="flex-center gap-3 text-xs text-muted mt-2">
                  <span className="flex-center" style={{ gap: 4 }}>
                    <MapPin size={13} /> {f.Country}
                  </span>
                  <span className="flex-center" style={{ gap: 4 }}>
                    <Star size={13} fill="var(--amber)" color="var(--amber)" />{' '}
                    {Number(f.AvgRating) > 0 ? `${Number(f.AvgRating).toFixed(2)} (${f.ReviewCount} reviews)` : 'New Specialist'}
                  </span>
                  <span>{f.ExperienceYears} yrs exp</span>
                </div>
              )}
            </div>
          </div>
          <button className="btn btn-ghost btn-sm" onClick={onClose}>
            <X size={18} />
          </button>
        </div>

        <div className="modal-body">
          {loading && <div className="text-muted">Loading specialist dossier from SQL Server...</div>}
          {error && <div className="alert alert-error">{error}</div>}

          {f && (
            <>
              <div className="hero-kpi-strip" style={{ marginTop: 0, marginBottom: 20 }}>
                <div className="kpi-tile">
                  <div className="kpi-label">Hourly Rate</div>
                  <div className="kpi-value">{formatMoney(f.HourlyRate)}</div>
                </div>
                <div className="kpi-tile">
                  <div className="kpi-label">Completed</div>
                  <div className="kpi-value">{f.CompletedProjects}</div>
                </div>
                <div className="kpi-tile">
                  <div className="kpi-label">Total Earned</div>
                  <div className="kpi-value">{formatMoney(f.GrossEarnings)}</div>
                </div>
                <div className="kpi-tile">
                  <div className="kpi-label">Availability</div>
                  <div className="kpi-value" style={{ fontSize: '1.05rem', marginTop: 8 }}>
                    <span
                      className={`badge ${
                        f.AvailabilityStatus === 'Available'
                          ? 'badge-emerald'
                          : f.AvailabilityStatus === 'Busy'
                            ? 'badge-amber'
                            : 'badge-neutral'
                      }`}
                    >
                      {f.AvailabilityStatus}
                    </span>
                  </div>
                </div>
              </div>

              {f.Bio && (
                <div className="mb-4">
                  <div className="font-bold text-sm mb-3" style={{ marginBottom: 6 }}>
                    About & AI Engineering Focus
                  </div>
                  <p className="text-sm text-secondary" style={{ margin: 0 }}>
                    {f.Bio}
                  </p>
                  {f.PortfolioURL && (
                    <a
                      href={f.PortfolioURL}
                      target="_blank"
                      rel="noreferrer"
                      className="flex-center text-xs mt-2"
                      style={{ color: 'var(--accent)', fontWeight: 600 }}
                    >
                      <ExternalLink size={13} /> {f.PortfolioURL}
                    </a>
                  )}
                </div>
              )}

              <div className="mb-4">
                <div className="font-bold text-sm mb-3" style={{ marginBottom: 8 }}>
                  Verified AI Skills ({data.skills.length})
                </div>
                <div className="tag-list">
                  {data.skills.map((s) => (
                    <span key={s.SkillID} className="badge badge-neutral" style={{ padding: '5px 10px' }}>
                      <strong>{s.SkillName}</strong> · {s.ProficiencyLevel} ({s.YearsOfExperience}y)
                    </span>
                  ))}
                </div>
              </div>

              <div className="mb-4">
                <div className="flex-center font-bold text-sm" style={{ marginBottom: 8 }}>
                  <Layers size={15} /> Offered AI Services ({data.services.length})
                </div>
                {data.services.length === 0 ? (
                  <div className="text-sm text-muted">No productised AI services published yet.</div>
                ) : (
                  <div className="card-grid-2">
                    {data.services.map((sv) => (
                      <div key={sv.ServiceID} className="card" style={{ padding: 14 }}>
                        <div className="flex-between">
                          <span className="badge badge-accent">{sv.CategoryName}</span>
                          <span className="font-bold mono">
                            {formatMoney(sv.BasePrice)}
                            {sv.PricingModel === 'Hourly' ? '/hr' : ''}
                          </span>
                        </div>
                        <div className="font-bold text-sm mt-2">{sv.ServiceTitle}</div>
                        <p className="text-xs text-secondary mt-2" style={{ margin: '6px 0' }}>
                          {sv.Description}
                        </p>
                        <div className="flex-between mt-2">
                          <div className="text-xs text-muted flex-center" style={{ gap: 5 }}>
                            <Clock size={12} /> {sv.DeliveryDays} day turnaround · {sv.PricingModel}
                          </div>
                          {sv.IsActive && (
                            <button
                              type="button"
                              className="btn btn-accent btn-xs"
                              onClick={() => {
                                if (user?.UserRole === 'Client') {
                                  onOrderService?.(sv);
                                } else {
                                  onRequireClientAuth?.();
                                }
                              }}
                            >
                              <ShoppingBag size={12} /> {user?.UserRole === 'Client' ? 'Buy Service' : 'Client Login to Buy'}
                            </button>
                          )}
                        </div>
                      </div>
                    ))}
                  </div>
                )}
              </div>

              <div>
                <div className="flex-center font-bold text-sm" style={{ marginBottom: 8 }}>
                  <Briefcase size={15} /> Verified Client Reviews ({data.reviews.length})
                </div>
                {data.reviews.length === 0 ? (
                  <div className="text-sm text-muted">No completed project reviews yet.</div>
                ) : (
                  <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
                    {data.reviews.map((rv) => (
                      <div key={rv.ReviewID} className="card" style={{ padding: 14, background: 'var(--bg-subtle)' }}>
                        <div className="flex-between">
                          <div className="font-bold text-sm">
                            {rv.ClientName} · <span className="text-muted" style={{ fontWeight: 500 }}>{rv.ProjectTitle}</span>
                          </div>
                          <span className="badge badge-amber">
                            <Star size={12} fill="var(--amber)" color="var(--amber)" /> {rv.Rating}.0
                          </span>
                        </div>
                        <p className="text-sm text-secondary" style={{ margin: '6px 0 4px' }}>
                          “{rv.Comment}”
                        </p>
                        <div className="text-xs text-muted">{formatDate(rv.ReviewDate)}</div>
                      </div>
                    ))}
                  </div>
                )}
              </div>
            </>
          )}
        </div>
      </div>
    </div>
  );
}
