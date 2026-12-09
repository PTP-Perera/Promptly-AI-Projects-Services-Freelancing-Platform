import React, { useEffect, useState, useCallback } from 'react';
import { apiFetch, getToken, setToken } from './api/client';

import Navbar from './components/Navbar';
import Footer from './components/Footer';
import AuthModal from './components/AuthModal';
import MarketplaceView from './components/MarketplaceView';
import FreelancerDetailModal from './components/FreelancerDetailModal';
import ProjectDetailModal from './components/ProjectDetailModal';
import OrderServiceModal from './components/OrderServiceModal';
import FreelancerWorkspace from './components/FreelancerWorkspace';
import ClientWorkspace from './components/ClientWorkspace';
import AdminWorkspace from './components/AdminWorkspace';
import ManagerWorkspace from './components/ManagerWorkspace';

export default function App() {
  const [activeTab, setActiveTab] = useState('marketplace');
  const [user, setUser] = useState(null);
  const [meta, setMeta] = useState({ categories: [], skills: [], settings: {} });
  const [publicStats, setPublicStats] = useState(null);
  const [demoAccounts, setDemoAccounts] = useState([]);
  const [health, setHealth] = useState(null);

  const [authModalMode, setAuthModalMode] = useState(null);
  const [selectedFreelancerId, setSelectedFreelancerId] = useState(null);
  const [selectedProjectId, setSelectedProjectId] = useState(null);
  const [orderingService, setOrderingService] = useState(null);
  const [refreshTick, setRefreshTick] = useState(0);
  const [toasts, setToasts] = useState([]);

  const notify = useCallback((message, type = 'info') => {
    const id = Date.now() + Math.random();
    setToasts((prev) => [...prev, { id, message, type }]);
    setTimeout(() => {
      setToasts((prev) => prev.filter((t) => t.id !== id));
    }, 5200);
  }, []);

  const loadBootstrap = useCallback(async () => {
    try {
      const [hRes, mRes, sRes, dRes] = await Promise.all([
        apiFetch('/api/health'),
        apiFetch('/api/marketplace/meta'),
        apiFetch('/api/reports/public-stats'),
        apiFetch('/api/auth/demo-accounts'),
      ]);
      setHealth(hRes);
      setMeta(mRes);
      setPublicStats(sRes);
      setDemoAccounts(dRes.accounts || []);
    } catch (err) {
      notify(`SQL Server API connection issue: ${err.message}`, 'error');
    }
  }, [notify]);

  useEffect(() => {
    loadBootstrap();
    if (getToken()) {
      apiFetch('/api/auth/me')
        .then((res) => setUser(res.user))
        .catch(() => setToken(null));
    }
  }, [loadBootstrap]);

  function handleAuthSuccess({ token, user: signedInUser }) {
    setToken(token);
    setUser(signedInUser);
    setAuthModalMode(null);
    setActiveTab('workspace');
    notify(`Signed in as ${signedInUser.DisplayName} (${signedInUser.UserRole})`, 'success');
    loadBootstrap();
  }

  async function handleQuickSwitch(email) {
    try {
      const data = await apiFetch('/api/auth/login', {
        method: 'POST',
        body: { email, password: 'Password@123' },
      });
      handleAuthSuccess(data);
    } catch (err) {
      notify(err.message, 'error');
    }
  }

  function handleLogout() {
    setToken(null);
    setUser(null);
    if (activeTab === 'workspace') setActiveTab('marketplace');
    notify('Signed out cleanly.', 'info');
  }

  function handleGlobalRefresh() {
    setRefreshTick((n) => n + 1);
    loadBootstrap();
    if (getToken()) {
      apiFetch('/api/auth/me')
        .then((res) => setUser(res.user))
        .catch(() => {});
    }
  }

  return (
    <div className="app-shell">
      {/* Global Fixed Ambient Background Video & Dark Overlay */}
      <div className="fixed-bg-stage" aria-hidden="true">
        <video
          className="fixed-bg-video"
          src="/videos/bg-loop.mp4"
          autoPlay
          loop
          muted
          playsInline
        />
        <div className="fixed-bg-overlay" />
      </div>

      <Navbar
        activeTab={activeTab}
        onNavigate={setActiveTab}
        user={user}
        demoAccounts={demoAccounts}
        onQuickSwitch={handleQuickSwitch}
        onOpenAuth={(mode) => setAuthModalMode(mode)}
        onLogout={handleLogout}
      />

      <main className="app-main">
        {activeTab !== 'workspace' && (
          <MarketplaceView
            key={refreshTick}
            mode={activeTab}
            meta={meta}
            publicStats={publicStats}
            user={user}
            onNavigate={setActiveTab}
            onOpenAuth={(mode) => setAuthModalMode(mode)}
            onSelectFreelancer={setSelectedFreelancerId}
            onSelectProject={setSelectedProjectId}
            onOrderService={setOrderingService}
          />
        )}

        {activeTab === 'workspace' && user?.UserRole === 'Freelancer' && (
          <FreelancerWorkspace
            user={user}
            meta={meta}
            notify={notify}
            onOpenProject={setSelectedProjectId}
            onGlobalRefresh={handleGlobalRefresh}
          />
        )}

        {activeTab === 'workspace' && user?.UserRole === 'Client' && (
          <ClientWorkspace
            user={user}
            meta={meta}
            notify={notify}
            onOpenProject={setSelectedProjectId}
            onGlobalRefresh={handleGlobalRefresh}
          />
        )}

        {activeTab === 'workspace' && user?.UserRole === 'Admin' && (
          <AdminWorkspace
            user={user}
            meta={meta}
            notify={notify}
            onGlobalRefresh={handleGlobalRefresh}
          />
        )}

        {activeTab === 'workspace' && user?.UserRole === 'Manager' && (
          <ManagerWorkspace
            user={user}
            meta={meta}
            notify={notify}
            onOpenProject={setSelectedProjectId}
          />
        )}
      </main>

      <Footer
        user={user}
        health={health}
        categories={meta.categories}
        onNavigate={setActiveTab}
        onOpenAuth={(mode) => setAuthModalMode(mode)}
      />

      {authModalMode && (
        <AuthModal
          initialMode={authModalMode}
          skills={meta.skills}
          onClose={() => setAuthModalMode(null)}
          onSuccess={handleAuthSuccess}
        />
      )}

      {selectedFreelancerId && (
        <FreelancerDetailModal
          freelancerId={selectedFreelancerId}
          user={user}
          onClose={() => setSelectedFreelancerId(null)}
          onOrderService={(svc) => {
            setSelectedFreelancerId(null);
            setOrderingService(svc);
          }}
          onRequireClientAuth={() => {
            setSelectedFreelancerId(null);
            setAuthModalMode('login');
          }}
        />
      )}

      {orderingService && (
        <OrderServiceModal
          service={orderingService}
          user={user}
          onClose={() => setOrderingService(null)}
          notify={notify}
          onSuccess={() => {
            setOrderingService(null);
            handleGlobalRefresh();
            setActiveTab('workspace');
          }}
        />
      )}

      {selectedProjectId && (
        <ProjectDetailModal
          projectId={selectedProjectId}
          user={user}
          onClose={() => setSelectedProjectId(null)}
          onMutated={handleGlobalRefresh}
          notify={notify}
        />
      )}

      <div className="toast-container" role="status" aria-live="polite">
        {toasts.map((t) => (
          <div key={t.id} className={`toast ${t.type}`}>
            <span>{t.message}</span>
          </div>
        ))}
      </div>
    </div>
  );
}
