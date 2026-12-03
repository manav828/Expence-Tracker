// Keep existing Supabase callback and shared invitation URLs working at /.
(() => {
  if (location.pathname !== '/' && location.pathname !== '/index.html') return;
  const query = new URLSearchParams(location.search);
  const fragment = new URLSearchParams(location.hash.slice(1));
  const appQuery = ['code', 'join', 'split', 'token_hash', 'error_description'];
  const authHash = ['access_token', 'refresh_token', 'error_description'];
  const legacyInvite = /^#\/(?:split)?\?/.test(location.hash);
  if (appQuery.some(key => query.has(key)) || authHash.some(key => fragment.has(key)) || legacyInvite) {
    location.replace('/app/' + location.search + location.hash);
    return;
  }
  // Earlier Flutter deployments used a root-scoped worker. Retire that worker
  // while preserving localStorage, IndexedDB and the existing signed-in session.
  if ('serviceWorker' in navigator) {
    navigator.serviceWorker.getRegistrations().then(registrations => {
      for (const registration of registrations) {
        const script = registration.active?.scriptURL || registration.waiting?.scriptURL;
        if (script && new URL(script).pathname === '/flutter_service_worker.js') registration.unregister();
      }
    }).catch(() => {});
  }
})();
