import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import { App } from './App';
import './index.css';
import { ConfigError, parseConfig } from './lib/config';
import { createAdminServices } from './services/admin-services';
import { createBrowserClient } from './services/supabase';

const container = document.getElementById('root');
if (!container) throw new Error('Missing #root element');
const root = createRoot(container);
try {
  const config = parseConfig(import.meta.env);
  const services = createAdminServices(createBrowserClient(config), config);
  root.render(
    <StrictMode>
      <App services={services} config={config} />
    </StrictMode>,
  );
} catch (e) {
  const problems = e instanceof ConfigError ? e.problems : ['Unexpected startup error'];
  root.render(
    <main style={{ padding: 24 }}>
      <h1>Admin is misconfigured</h1>
      <ul>{problems.map((p) => <li key={p}>{p}</li>)}</ul>
    </main>,
  );
}
