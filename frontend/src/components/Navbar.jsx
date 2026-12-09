import React, { useState, useRef, useEffect } from 'react';
import {
  Briefcase,
  Sparkles,
  Users,
  LayoutDashboard,
  ShieldCheck,
  BarChart3,
  ChevronDown,
  LogOut,
  LogIn,
  Layers,
  Menu,
  X,
} from 'lucide-react';
import Avatar from './Avatar';

const ROLE_COLORS = {
  Client: 'badge-sky',
  Freelancer: 'badge-accent',
  Admin: 'badge-rose',
  Manager: 'badge-emerald',
};

export default function Navbar({
  activeTab,
  onNavigate,
  user,
  demoAccounts,
  onQuickSwitch,
  onOpenAuth,
  onLogout,
}) {
  const [menuOpen, setMenuOpen] = useState(false);
  const [mobileNavOpen, setMobileNavOpen] = useState(false);
  const menuRef = useRef(null);

  useEffect(() => {
    function handleOutside(e) {
      if (menuRef.current && !menuRef.current.contains(e.target)) {
        setMenuOpen(false);
      }
    }
    document.addEventListener('mousedown', handleOutside);
    return () => document.removeEventListener('mousedown', handleOutside);
  }, []);

  const workspaceLabel = user
    ? user.UserRole === 'Admin'
      ? 'Admin Console'
      : user.UserRole === 'Manager'
        ? 'Analytics & Reports'
        : `${user.UserRole} Workspace`
    : null;

  const WorkspaceIcon =
    user?.UserRole === 'Admin'
      ? ShieldCheck
      : user?.UserRole === 'Manager'
        ? BarChart3
        : LayoutDashboard;

  function handleNavClick(tab) {
    setMobileNavOpen(false);
    onNavigate(tab);
  }

  return (
    <header className="navbar">
      <div className="container navbar-inner">
        <div className="brand" onClick={() => handleNavClick('marketplace')} aria-label="Promptly">
          <span className="brand-wordmark">
            <span className="brand-mark">
              <img src="/promptly-logo.png" alt="P" />
            </span>
            <span className="brand-wordmark-suffix">romptly</span>
          </span>
          <span className="brand-badge">AI MARKETPLACE</span>
        </div>

        <nav className="nav-links" aria-label="Main navigation">
          <button
            type="button"
            className={`nav-btn ${activeTab === 'marketplace' ? 'active' : ''}`}
            onClick={() => handleNavClick('marketplace')}
          >
            <Sparkles size={15} /> Discover
          </button>
          <button
            type="button"
            className={`nav-btn ${activeTab === 'freelancers' ? 'active' : ''}`}
            onClick={() => handleNavClick('freelancers')}
          >
            <Users size={15} /> AI Talent
          </button>
          <button
            type="button"
            className={`nav-btn ${activeTab === 'services' ? 'active' : ''}`}
            onClick={() => handleNavClick('services')}
          >
            <Layers size={15} /> AI Services
          </button>
          <button
            type="button"
            className={`nav-btn ${activeTab === 'projects' ? 'active' : ''}`}
            onClick={() => handleNavClick('projects')}
          >
            <Briefcase size={15} /> AI Projects
          </button>
          {user && (
            <button
              type="button"
              className={`nav-btn ${activeTab === 'workspace' ? 'active' : ''}`}
              onClick={() => handleNavClick('workspace')}
            >
              <WorkspaceIcon size={15} /> {workspaceLabel}
            </button>
          )}
        </nav>

        <div className="nav-actions">
          <div className="role-menu-wrap" ref={menuRef}>
            {user ? (
              <button
                type="button"
                className="btn btn-secondary btn-sm nav-user-btn"
                onClick={() => setMenuOpen((o) => !o)}
              >
                <Avatar src={user.AvatarURL} name={user.DisplayName} size="sm" />
                <span style={{ textAlign: 'left', lineHeight: 1.2 }}>
                  <div style={{ fontWeight: 600, fontSize: '0.8rem' }}>{user.DisplayName}</div>
                  <div style={{ fontSize: '0.69rem', color: 'var(--ink-secondary)' }}>{user.UserRole}</div>
                </span>
                <ChevronDown size={14} />
              </button>
            ) : (
              <div className="nav-auth-group">
                <button
                  type="button"
                  className="btn btn-secondary btn-sm"
                  onClick={() => setMenuOpen((o) => !o)}
                >
                  Demo Roles <ChevronDown size={14} />
                </button>
                <button
                  type="button"
                  className="btn btn-primary btn-sm"
                  onClick={() => onOpenAuth('login')}
                >
                  <LogIn size={14} /> Sign In
                </button>
              </div>
            )}

            {menuOpen && (
              <div className="role-dropdown">
                <div style={{ padding: '6px 10px 8px', borderBottom: '1px solid var(--border)' }}>
                  <div
                    className="font-bold text-xs"
                    style={{ textTransform: 'uppercase', letterSpacing: '0.05em', color: 'var(--ink-secondary)' }}
                  >
                    Quick Role Switch
                  </div>
                  <div className="text-xs text-muted">
                    Switch between seeded marketplace personas
                  </div>
                </div>

                <div style={{ padding: '6px 0', maxHeight: 300, overflowY: 'auto' }}>
                  {demoAccounts.map((acc) => {
                    const isCurrent = user?.Email === acc.Email;
                    return (
                      <button
                        type="button"
                        key={acc.Email}
                        className="role-item"
                        style={isCurrent ? { background: 'var(--accent-soft)' } : undefined}
                        onClick={() => {
                          setMenuOpen(false);
                          setMobileNavOpen(false);
                          onQuickSwitch(acc.Email);
                        }}
                      >
                        <div className="flex-center" style={{ minWidth: 0, gap: 10 }}>
                          <Avatar src={acc.AvatarURL} name={acc.DisplayName} size="sm" />
                          <div style={{ minWidth: 0 }}>
                            <div
                              className="font-bold text-sm"
                              style={{ overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}
                            >
                              {acc.DisplayName}
                            </div>
                            <div
                              className="text-xs text-muted"
                              style={{ overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}
                            >
                              {acc.Email}
                            </div>
                          </div>
                        </div>
                        <span className={`badge ${ROLE_COLORS[acc.UserRole] || 'badge-neutral'}`}>
                          {acc.UserRole}
                        </span>
                      </button>
                    );
                  })}
                </div>

                <div style={{ borderTop: '1px solid var(--border)', paddingTop: 8, display: 'flex', gap: 8 }}>
                  <button
                    type="button"
                    className="btn btn-secondary btn-xs"
                    style={{ flex: 1 }}
                    onClick={() => {
                      setMenuOpen(false);
                      setMobileNavOpen(false);
                      onOpenAuth('register-freelancer');
                    }}
                  >
                    + Register Account
                  </button>
                  {user ? (
                    <button
                      type="button"
                      className="btn btn-danger btn-xs"
                      onClick={() => {
                        setMenuOpen(false);
                        setMobileNavOpen(false);
                        onLogout();
                      }}
                    >
                      <LogOut size={13} /> Sign Out
                    </button>
                  ) : (
                    <button
                      type="button"
                      className="btn btn-primary btn-xs"
                      onClick={() => {
                        setMenuOpen(false);
                        setMobileNavOpen(false);
                        onOpenAuth('login');
                      }}
                    >
                      Login
                    </button>
                  )}
                </div>
              </div>
            )}
          </div>

          <button
            type="button"
            className="mobile-menu-toggle"
            aria-label="Toggle navigation menu"
            aria-expanded={mobileNavOpen}
            onClick={() => setMobileNavOpen((o) => !o)}
          >
            {mobileNavOpen ? <X size={18} /> : <Menu size={18} />}
          </button>
        </div>
      </div>

      {/* Responsive Tablet / Mobile Navigation Drawer */}
      <div className={`mobile-nav-drawer ${mobileNavOpen ? 'open' : ''}`}>
        <nav className="mobile-nav-list" aria-label="Mobile navigation">
          <button
            type="button"
            className={`nav-btn ${activeTab === 'marketplace' ? 'active' : ''}`}
            onClick={() => handleNavClick('marketplace')}
          >
            <Sparkles size={16} /> Discover
          </button>
          <button
            type="button"
            className={`nav-btn ${activeTab === 'freelancers' ? 'active' : ''}`}
            onClick={() => handleNavClick('freelancers')}
          >
            <Users size={16} /> AI Talent
          </button>
          <button
            type="button"
            className={`nav-btn ${activeTab === 'services' ? 'active' : ''}`}
            onClick={() => handleNavClick('services')}
          >
            <Layers size={16} /> AI Services
          </button>
          <button
            type="button"
            className={`nav-btn ${activeTab === 'projects' ? 'active' : ''}`}
            onClick={() => handleNavClick('projects')}
          >
            <Briefcase size={16} /> AI Projects
          </button>
          {user && (
            <button
              type="button"
              className={`nav-btn ${activeTab === 'workspace' ? 'active' : ''}`}
              onClick={() => handleNavClick('workspace')}
            >
              <WorkspaceIcon size={16} /> {workspaceLabel}
            </button>
          )}
        </nav>
      </div>
    </header>
  );
}
