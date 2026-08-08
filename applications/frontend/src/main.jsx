import React, { useEffect, useState } from 'react';
import { createRoot } from 'react-dom/client';
import './styles.css';

function ServiceCard({ title, endpoint, data, loading, error, onRefresh }) {
  return (
    <section className="card">
      <div className="card-header">
        <div>
          <p className="eyebrow">API SERVICE</p>
          <h2>{title}</h2>
          <code>{endpoint}</code>
        </div>
        <span className={error ? 'badge badge-error' : 'badge badge-ok'}>
          {loading ? 'Loading' : error ? 'Offline' : 'Healthy'}
        </span>
      </div>

      {error ? (
        <div className="error">{error}</div>
      ) : (
        <pre>{loading ? 'Fetching response…' : JSON.stringify(data, null, 2)}</pre>
      )}

      <button type="button" onClick={onRefresh} disabled={loading}>
        Refresh
      </button>
    </section>
  );
}

async function fetchService(path) {
  const response = await fetch(path, { headers: { Accept: 'application/json' } });
  if (!response.ok) throw new Error(`HTTP ${response.status}`);
  return response.json();
}

function App() {
  const [home, setHome] = useState({ data: null, error: null, loading: true });
  const [user, setUser] = useState({ data: null, error: null, loading: true });

  const loadHome = async () => {
    setHome((state) => ({ ...state, loading: true, error: null }));
    try {
      setHome({ data: await fetchService('/home'), error: null, loading: false });
    } catch (error) {
      setHome({ data: null, error: error.message, loading: false });
    }
  };

  const loadUser = async () => {
    setUser((state) => ({ ...state, loading: true, error: null }));
    try {
      setUser({ data: await fetchService('/user'), error: null, loading: false });
    } catch (error) {
      setUser({ data: null, error: error.message, loading: false });
    }
  };

  useEffect(() => {
    loadHome();
    loadUser();
  }, []);

  const healthy = !home.error && !user.error && !home.loading && !user.loading;

  return (
    <main className="page-shell">
      <header className="hero">
        <div>
          <p className="eyebrow">AZURE AKS · VITE · REACT</p>
          <h1>Enterprise Service Dashboard</h1>
          <p className="subtitle">
            A React frontend running on AKS and reaching the Flask services through the same ingress.
          </p>
        </div>
        <div className={healthy ? 'status status-ok' : 'status'}>
          <span className="status-dot" />
          {healthy ? 'All services healthy' : 'Checking services'}
        </div>
      </header>

      <div className="grid">
        <ServiceCard
          title="Home Service"
          endpoint="GET /home"
          {...home}
          onRefresh={loadHome}
        />
        <ServiceCard
          title="User Service"
          endpoint="GET /user"
          {...user}
          onRefresh={loadUser}
        />
      </div>

      <footer>
        <span>Frontend: React + Vite</span>
        <span>Backend: Flask</span>
        <span>Platform: Azure Kubernetes Service</span>
      </footer>
    </main>
  );
}

createRoot(document.getElementById('root')).render(
  <React.StrictMode>
    <App />
  </React.StrictMode>,
);
