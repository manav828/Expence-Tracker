/* Shared with Flutter SharedPreferences on this origin. Runs before styles. */
(() => {
  const key = 'flutter.app_appearance_v1';
  const system = matchMedia('(prefers-color-scheme: dark)');
  let choice = 'system';
  try {
    const stored = JSON.parse(localStorage.getItem(key));
    if (['light', 'dark', 'system'].includes(stored)) choice = stored;
  } catch (_) { /* Private browsing still gets System appearance. */ }

  function apply() {
    const dark = choice === 'dark' || (choice === 'system' && system.matches);
    document.documentElement.dataset.appearance = dark ? 'dark' : 'light';
    document.documentElement.style.colorScheme = dark ? 'dark' : 'light';
    document.querySelectorAll('[data-appearance-choice]').forEach(button => {
      button.setAttribute('aria-pressed', String(button.dataset.appearanceChoice === choice));
    });
    const meta = document.querySelector('meta[name="theme-color"]');
    if (meta) meta.content = dark ? '#101411' : '#f5f6f8';
  }
  apply();
  system.addEventListener('change', apply);
  addEventListener('storage', event => {
    if (event.key !== key) return;
    try {
      const value = JSON.parse(event.newValue);
      choice = ['light', 'dark', 'system'].includes(value) ? value : 'system';
      apply();
    } catch (_) { /* Ignore corrupt storage. */ }
  });
  addEventListener('DOMContentLoaded', () => {
    const header = document.querySelector('.site-header .mast, .guide-header, .topbar, .customer-top');
    if (!header) return; // Flutter has its own native Appearance setting.
    const menu = document.createElement('details');
    menu.className = 'appearance-menu';
    const summary = document.createElement('summary');
    summary.setAttribute('aria-label', 'Appearance');
    summary.title = 'Appearance';
    summary.innerHTML = '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" aria-hidden="true"><circle cx="12" cy="12" r="8"/><path d="M12 4a8 8 0 0 1 0 16Z" fill="currentColor" stroke="none"/></svg>';
    menu.append(summary);
    const panel = document.createElement('div');
    panel.className = 'appearance-options';
    const label = document.createElement('strong');
    label.textContent = 'Appearance';
    panel.append(label);
    ['system', 'light', 'dark'].forEach(mode => {
      const button = document.createElement('button');
      button.type = 'button';
      button.dataset.appearanceChoice = mode;
      button.textContent = mode[0].toUpperCase() + mode.slice(1);
      button.addEventListener('click', () => {
        choice = mode;
        try { localStorage.setItem(key, JSON.stringify(mode)); } catch (_) { /* Session-only choice. */ }
        apply();
        menu.open = false;
        summary.focus();
      });
      panel.append(button);
    });
    menu.append(panel);
    header.append(menu);
    document.addEventListener('click', e => { if (!menu.contains(e.target)) menu.open = false; });
    menu.addEventListener('keydown', e => { if (e.key === 'Escape') { menu.open = false; summary.focus(); } });
    apply();
  });
})();
