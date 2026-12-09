import React from 'react';
import { Database, CheckCircle2, AlertCircle, Mail, Globe } from 'lucide-react';

export default function Footer({ user, health, categories = [], onNavigate, onOpenAuth }) {
  function go(tab) {
    onNavigate(tab);
    window.scrollTo({ top: 0, behavior: 'smooth' });
  }

  return (
    <footer className="site-footer">
      <div className="container">
        <div className="footer-grid">
          {/* Column 1: Brand & Overview */}
          <div className="footer-brand-col">
            <div className="brand" onClick={() => go('marketplace')} aria-label="Promptly">
              <span className="brand-wordmark">
                <span className="brand-mark">
                  <img src="/promptly-logo.png" alt="P" />
                </span>
                <span className="brand-wordmark-suffix">romptly</span>
              </span>
              <span className="brand-badge">AI MARKETPLACE</span>
            </div>
            <p className="footer-tagline">
              Connecting ambitious teams with vetted AI engineers across Generative AI, Machine
              Learning, Computer Vision, NLP, and MLOps — with structured briefs and transparent
              milestone fees.
            </p>
            <div className="footer-contact-row">
              <span className="flex-center" style={{ gap: 6 }}>
                <Mail size={14} color="var(--accent)" /> support@promptly.ai
              </span>
              <span className="flex-center" style={{ gap: 6 }}>
                <Globe size={14} color="var(--accent)" /> Global Remote AI Talent
              </span>
            </div>
          </div>

          {/* Column 2: Marketplace */}
          <div>
            <h4 className="footer-heading">Marketplace</h4>
            <ul className="footer-links">
              <li>
                <button type="button" onClick={() => go('marketplace')}>
                  Discover Home
                </button>
              </li>
              <li>
                <button type="button" onClick={() => go('freelancers')}>
                  Hire AI Talent
                </button>
              </li>
              <li>
                <button type="button" onClick={() => go('services')}>
                  Fixed-Scope AI Services
                </button>
              </li>
              <li>
                <button type="button" onClick={() => go('projects')}>
                  Browse AI Projects
                </button>
              </li>
            </ul>
          </div>

          {/* Column 3: Top AI Domains */}
          <div>
            <h4 className="footer-heading">AI Domains</h4>
            <ul className="footer-links">
              {(categories.length > 0
                ? categories.slice(0, 5).map((c) => c.CategoryName)
                : [
                    'Generative AI',
                    'Machine Learning',
                    'Natural Language Processing',
                    'Computer Vision',
                    'MLOps & AI Infrastructure',
                  ]
              ).map((name) => (
                <li key={name}>
                  <button type="button" onClick={() => go('freelancers')}>
                    {name}
                  </button>
                </li>
              ))}
            </ul>
          </div>

          {/* Column 4: Account & Trust */}
          <div>
            <h4 className="footer-heading">Platform</h4>
            <ul className="footer-links">
              {user ? (
                <li>
                  <button type="button" onClick={() => go('workspace')}>
                    Open {user.UserRole} Workspace
                  </button>
                </li>
              ) : (
                <>
                  <li>
                    <button type="button" onClick={() => onOpenAuth('register-client')}>
                      Post an AI Project
                    </button>
                  </li>
                  <li>
                    <button type="button" onClick={() => onOpenAuth('register-freelancer')}>
                      Join as AI Freelancer
                    </button>
                  </li>
                  <li>
                    <button type="button" onClick={() => onOpenAuth('login')}>
                      Sign In
                    </button>
                  </li>
                </>
              )}
              <li className="footer-social-wrap">
                <div className="footer-social-row" aria-label="Promptly social media accounts">
                  <a
                    href="https://x.com/promptly_ai_demo"
                    target="_blank"
                    rel="noopener noreferrer"
                    className="footer-social-link"
                    aria-label="Promptly on X"
                    title="X (@promptly_ai_demo)"
                  >
                    <svg width="15" height="15" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">
                      <path d="M18.244 2.25h3.308l-7.227 8.26 8.502 11.24H16.17l-5.214-6.817L4.99 21.75H1.68l7.73-8.835L1.254 2.25H8.08l4.713 6.231zm-1.161 17.52h1.833L7.084 4.126H5.117z" />
                    </svg>
                  </a>
                  <a
                    href="https://facebook.com/promptly.ai.demo"
                    target="_blank"
                    rel="noopener noreferrer"
                    className="footer-social-link"
                    aria-label="Promptly on Facebook"
                    title="Facebook (Promptly AI Demo)"
                  >
                    <svg width="16" height="16" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">
                      <path d="M22 12c0-5.523-4.477-10-10-10S2 6.477 2 12c0 4.991 3.657 9.128 8.438 9.878v-6.987h-2.54V12h2.54V9.797c0-2.506 1.492-3.89 3.777-3.89 1.094 0 2.238.195 2.238.195v2.46h-1.26c-1.243 0-1.63.771-1.63 1.562V12h2.773l-.443 2.89h-2.33v6.988C18.343 21.128 22 16.991 22 12z" />
                    </svg>
                  </a>
                  <a
                    href="https://linkedin.com/company/promptly-ai-demo"
                    target="_blank"
                    rel="noopener noreferrer"
                    className="footer-social-link"
                    aria-label="Promptly on LinkedIn"
                    title="LinkedIn (Promptly AI Demo)"
                  >
                    <svg width="15" height="15" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">
                      <path d="M19 3a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h14m-.5 15.5v-5.3a3.26 3.26 0 0 0-3.26-3.26c-.85 0-1.84.52-2.28 1.3v-1.11h-2.79v8.37h2.79v-4.93c0-.77.62-1.4 1.39-1.4a1.4 1.4 0 0 1 1.4 1.4v4.93h2.75M6.88 8.56a1.68 1.68 0 0 0 1.68-1.68c0-.93-.75-1.69-1.68-1.69a1.69 1.69 0 0 0-1.69 1.69c0 .93.76 1.68 1.69 1.68m1.39 9.94v-8.37H5.5v8.37h2.77z" />
                    </svg>
                  </a>
                  <a
                    href="https://instagram.com/promptly.ai.demo"
                    target="_blank"
                    rel="noopener noreferrer"
                    className="footer-social-link"
                    aria-label="Promptly on Instagram"
                    title="Instagram (@promptly.ai.demo)"
                  >
                    <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
                      <rect x="2" y="2" width="20" height="20" rx="5" ry="5" />
                      <path d="M16 11.37A4 4 0 1 1 12.63 8 4 4 0 0 1 16 11.37z" />
                      <line x1="17.5" y1="6.5" x2="17.51" y2="6.5" />
                    </svg>
                  </a>
                </div>
              </li>
            </ul>
          </div>
        </div>

        {/* Bottom Legal + Live SQL Server Status Bar */}
        <div className="footer-bottom">
          <div className="footer-copyright">
            © {new Date().getFullYear()} <strong>Promptly</strong> · AI Projects &amp; Services
            Freelancing Platform
          </div>

          <div className="footer-db-pill mono">
            <Database size={13} />
            {health?.status === 'ok' ? (
              <span className="flex-center" style={{ gap: 5, color: 'var(--emerald)' }}>
                <CheckCircle2 size={13} /> Connected to SQL Server ({health.database?.DatabaseName})
              </span>
            ) : (
              <span className="flex-center" style={{ gap: 5, color: 'var(--amber)' }}>
                <AlertCircle size={13} /> Connecting to SQL Server...
              </span>
            )}
          </div>
        </div>
      </div>
    </footer>
  );
}
