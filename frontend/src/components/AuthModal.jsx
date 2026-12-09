import React, { useState } from 'react';
import { X, Lock, UserPlus, Building2 } from 'lucide-react';
import { apiFetch } from '../api/client';

export default function AuthModal({ initialMode = 'login', skills = [], onClose, onSuccess }) {
  const [mode, setMode] = useState(initialMode); // login | register-freelancer | register-client
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);

  // Login fields
  const [email, setEmail] = useState('cto@finpulse.io');
  const [password, setPassword] = useState('Password@123');

  // Freelancer signup fields
  const [fForm, setFForm] = useState({
    email: '',
    password: '',
    phoneNumber: '',
    firstName: '',
    lastName: '',
    professionalTitle: '',
    hourlyRate: '95',
    experienceYears: '3',
    country: 'Sri Lanka',
    bio: '',
    selectedSkillIds: [],
  });

  // Client signup fields
  const [cForm, setCForm] = useState({
    email: '',
    password: '',
    phoneNumber: '',
    clientType: 'Organization',
    displayName: '',
    contactPerson: '',
    industry: 'FinTech',
    country: 'United Kingdom',
    companySize: '11-50',
    website: '',
    description: '',
  });

  async function handleLogin(e) {
    e.preventDefault();
    setError('');
    setBusy(true);
    try {
      const data = await apiFetch('/api/auth/login', {
        method: 'POST',
        body: { email, password },
      });
      onSuccess(data);
    } catch (err) {
      setError(err.message);
    } finally {
      setBusy(false);
    }
  }

  async function handleRegisterFreelancer(e) {
    e.preventDefault();
    setError('');
    setBusy(true);
    try {
      const payload = {
        ...fForm,
        hourlyRate: Number(fForm.hourlyRate),
        experienceYears: Number(fForm.experienceYears),
        skills: fForm.selectedSkillIds.map((id) => ({
          skillId: id,
          proficiencyLevel: 'Advanced',
          yearsOfExperience: 2,
        })),
      };
      const data = await apiFetch('/api/auth/register/freelancer', {
        method: 'POST',
        body: payload,
      });
      onSuccess(data);
    } catch (err) {
      setError(err.message);
    } finally {
      setBusy(false);
    }
  }

  async function handleRegisterClient(e) {
    e.preventDefault();
    setError('');
    setBusy(true);
    try {
      const data = await apiFetch('/api/auth/register/client', {
        method: 'POST',
        body: cForm,
      });
      onSuccess(data);
    } catch (err) {
      setError(err.message);
    } finally {
      setBusy(false);
    }
  }

  function toggleSkill(id) {
    setFForm((prev) => ({
      ...prev,
      selectedSkillIds: prev.selectedSkillIds.includes(id)
        ? prev.selectedSkillIds.filter((s) => s !== id)
        : [...prev.selectedSkillIds, id],
    }));
  }

  return (
    <div className="modal-backdrop" onClick={onClose}>
      <div className="modal-card" style={{ maxWidth: 620 }} onClick={(e) => e.stopPropagation()}>
        <div className="modal-header">
          <div>
            <h2 style={{ margin: 0, fontSize: '1.25rem', fontWeight: 700 }}>
              {mode === 'login'
                ? 'Sign in to Promptly'
                : mode === 'register-freelancer'
                  ? 'Create AI Freelancer Account'
                  : 'Create Client / Organization Account'}
            </h2>
            <p className="text-sm text-muted" style={{ margin: '4px 0 0' }}>
              Backed by SQL Server salted SHA-256 authentication & transactional stored procedures.
            </p>
          </div>
          <button className="btn btn-ghost btn-sm" onClick={onClose} aria-label="Close">
            <X size={18} />
          </button>
        </div>

        <div className="modal-body">
          <div className="flex gap-2 mb-4 flex-wrap">
            <button
              className={`btn btn-sm ${mode === 'login' ? 'btn-primary' : 'btn-secondary'}`}
              onClick={() => {
                setError('');
                setMode('login');
              }}
            >
              <Lock size={14} /> Sign In
            </button>
            <button
              className={`btn btn-sm ${mode === 'register-freelancer' ? 'btn-primary' : 'btn-secondary'}`}
              onClick={() => {
                setError('');
                setMode('register-freelancer');
              }}
            >
              <UserPlus size={14} /> Join as Freelancer
            </button>
            <button
              className={`btn btn-sm ${mode === 'register-client' ? 'btn-primary' : 'btn-secondary'}`}
              onClick={() => {
                setError('');
                setMode('register-client');
              }}
            >
              <Building2 size={14} /> Join as Client
            </button>
          </div>

          {error && <div className="alert alert-error">{error}</div>}

          {mode === 'login' && (
            <form onSubmit={handleLogin}>
              <div className="alert alert-info">
                <strong>Seeded Demo Password:</strong> <span className="mono">Password@123</span> — Try{' '}
                <span className="mono">maya.patel@neuralhire.ai</span> (Freelancer),{' '}
                <span className="mono">cto@finpulse.io</span> (Client),{' '}
                <span className="mono">admin@neuralhire.ai</span> (Admin), or{' '}
                <span className="mono">manager@neuralhire.ai</span> (Manager).
              </div>
              <div className="field mb-3">
                <label>Email Address</label>
                <input
                  className="input"
                  type="email"
                  required
                  value={email}
                  onChange={(e) => setEmail(e.target.value)}
                />
              </div>
              <div className="field mb-4">
                <label>Password</label>
                <input
                  className="input"
                  type="password"
                  required
                  value={password}
                  onChange={(e) => setPassword(e.target.value)}
                />
              </div>
              <button className="btn btn-primary" style={{ width: '100%' }} disabled={busy}>
                {busy ? 'Authenticating...' : 'Sign In'}
              </button>
            </form>
          )}

          {mode === 'register-freelancer' && (
            <form onSubmit={handleRegisterFreelancer}>
              <div className="grid-form-2 mb-3">
                <div className="field">
                  <label>First Name *</label>
                  <input
                    className="input"
                    required
                    value={fForm.firstName}
                    onChange={(e) => setFForm({ ...fForm, firstName: e.target.value })}
                  />
                </div>
                <div className="field">
                  <label>Last Name *</label>
                  <input
                    className="input"
                    required
                    value={fForm.lastName}
                    onChange={(e) => setFForm({ ...fForm, lastName: e.target.value })}
                  />
                </div>
                <div className="field">
                  <label>Email *</label>
                  <input
                    className="input"
                    type="email"
                    required
                    value={fForm.email}
                    onChange={(e) => setFForm({ ...fForm, email: e.target.value })}
                  />
                </div>
                <div className="field">
                  <label>Password (min 6 chars) *</label>
                  <input
                    className="input"
                    type="password"
                    required
                    minLength={6}
                    value={fForm.password}
                    onChange={(e) => setFForm({ ...fForm, password: e.target.value })}
                  />
                </div>
                <div className="field">
                  <label>AI Headline / Role *</label>
                  <input
                    className="input"
                    required
                    placeholder="e.g. Senior LLM & RAG Engineer"
                    value={fForm.professionalTitle}
                    onChange={(e) => setFForm({ ...fForm, professionalTitle: e.target.value })}
                  />
                </div>
                <div className="field">
                  <label>Country *</label>
                  <input
                    className="input"
                    required
                    value={fForm.country}
                    onChange={(e) => setFForm({ ...fForm, country: e.target.value })}
                  />
                </div>
                <div className="field">
                  <label>Hourly Rate (USD) *</label>
                  <input
                    className="input"
                    type="number"
                    min="5"
                    max="1000"
                    required
                    value={fForm.hourlyRate}
                    onChange={(e) => setFForm({ ...fForm, hourlyRate: e.target.value })}
                  />
                </div>
                <div className="field">
                  <label>Years of AI Experience</label>
                  <input
                    className="input"
                    type="number"
                    min="0"
                    max="50"
                    value={fForm.experienceYears}
                    onChange={(e) => setFForm({ ...fForm, experienceYears: e.target.value })}
                  />
                </div>
              </div>
              <div className="field mb-3">
                <label>Professional Bio</label>
                <textarea
                  className="textarea"
                  placeholder="Describe your AI architectures, models deployed, and impact..."
                  value={fForm.bio}
                  onChange={(e) => setFForm({ ...fForm, bio: e.target.value })}
                />
              </div>
              <div className="field mb-4">
                <label>Select Initial AI Skills (stored in M:N FreelancerSkill)</label>
                <div className="tag-list" style={{ maxHeight: 115, overflowY: 'auto', padding: 4 }}>
                  {skills.map((s) => {
                    const selected = fForm.selectedSkillIds.includes(s.SkillID);
                    return (
                      <button
                        type="button"
                        key={s.SkillID}
                        className={`chip ${selected ? 'active' : ''}`}
                        style={{ padding: '4px 10px', fontSize: '0.75rem' }}
                        onClick={() => toggleSkill(s.SkillID)}
                      >
                        {s.SkillName}
                      </button>
                    );
                  })}
                </div>
              </div>
              <button className="btn btn-accent" style={{ width: '100%' }} disabled={busy}>
                {busy ? 'Creating Account...' : 'Create Freelancer Account'}
              </button>
            </form>
          )}

          {mode === 'register-client' && (
            <form onSubmit={handleRegisterClient}>
              <div className="grid-form-2 mb-3">
                <div className="field">
                  <label>Client Type *</label>
                  <select
                    className="select"
                    value={cForm.clientType}
                    onChange={(e) => setCForm({ ...cForm, clientType: e.target.value })}
                  >
                    <option value="Organization">Organization</option>
                    <option value="Individual">Individual</option>
                  </select>
                </div>
                <div className="field">
                  <label>Organization / Display Name *</label>
                  <input
                    className="input"
                    required
                    value={cForm.displayName}
                    onChange={(e) => setCForm({ ...cForm, displayName: e.target.value })}
                  />
                </div>
                <div className="field">
                  <label>Contact Person *</label>
                  <input
                    className="input"
                    required
                    value={cForm.contactPerson}
                    onChange={(e) => setCForm({ ...cForm, contactPerson: e.target.value })}
                  />
                </div>
                <div className="field">
                  <label>Industry *</label>
                  <input
                    className="input"
                    required
                    value={cForm.industry}
                    onChange={(e) => setCForm({ ...cForm, industry: e.target.value })}
                  />
                </div>
                <div className="field">
                  <label>Work Email *</label>
                  <input
                    className="input"
                    type="email"
                    required
                    value={cForm.email}
                    onChange={(e) => setCForm({ ...cForm, email: e.target.value })}
                  />
                </div>
                <div className="field">
                  <label>Password (min 6 chars) *</label>
                  <input
                    className="input"
                    type="password"
                    required
                    minLength={6}
                    value={cForm.password}
                    onChange={(e) => setCForm({ ...cForm, password: e.target.value })}
                  />
                </div>
                <div className="field">
                  <label>Country *</label>
                  <input
                    className="input"
                    required
                    value={cForm.country}
                    onChange={(e) => setCForm({ ...cForm, country: e.target.value })}
                  />
                </div>
                <div className="field">
                  <label>Company Size</label>
                  <select
                    className="select"
                    value={cForm.companySize}
                    onChange={(e) => setCForm({ ...cForm, companySize: e.target.value })}
                  >
                    <option value="1">1 (Solo)</option>
                    <option value="2-10">2-10</option>
                    <option value="11-50">11-50</option>
                    <option value="51-200">51-200</option>
                    <option value="201-1000">201-1000</option>
                    <option value="1000+">1000+</option>
                  </select>
                </div>
              </div>
              <div className="field mb-4">
                <label>Organization Overview</label>
                <textarea
                  className="textarea"
                  value={cForm.description}
                  onChange={(e) => setCForm({ ...cForm, description: e.target.value })}
                />
              </div>
              <button className="btn btn-accent" style={{ width: '100%' }} disabled={busy}>
                {busy ? 'Creating Account...' : 'Create Client Account'}
              </button>
            </form>
          )}
        </div>
      </div>
    </div>
  );
}
