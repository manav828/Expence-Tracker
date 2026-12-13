/* Progressive enhancement: all article text and links work without JavaScript. */
document.querySelectorAll('[data-marker]').forEach(button => {
  button.addEventListener('click', () => {
    const section = button.closest('.screen-section');
    const number = button.dataset.marker;
    section.querySelectorAll('[data-marker]').forEach(item => {
      const active = item.dataset.marker === number;
      item.classList.toggle('is-highlighted', active);
      item.setAttribute('aria-pressed', String(active));
    });
  });
});
// Use one reading line so long sections stay selected between headings.
const contents = document.querySelector('.article-toc nav');
if (contents) {
  const items = [...contents.querySelectorAll('a[href^="#"]')]
    .map(link => ({link, section: document.getElementById(link.hash.slice(1))}))
    .filter(item => item.section);
  let scheduled = false;
  function updateLocation() {
    scheduled = false;
    const line = Math.max(120, Math.min(200, innerHeight * 0.24));
    let current = items[0];
    for (const item of items) {
      if (item.section.getBoundingClientRect().top <= line) current = item;
    }
    for (const item of items) {
      if (item === current) item.link.setAttribute('aria-current', 'location');
      else item.link.removeAttribute('aria-current');
    }
  }
  function schedule() {
    if (!scheduled) requestAnimationFrame(updateLocation);
    scheduled = true;
  }
  for (const event of ['scroll', 'resize', 'pageshow', 'hashchange', 'load']) {
    window.addEventListener(event, schedule, {passive: true});
  }
  if ('ResizeObserver' in window) new ResizeObserver(schedule).observe(document.querySelector('.article-body'));
  updateLocation();
}
// Keep captions readable without covering the controls in a narrow player.
const player = document.querySelector('.guide-player video');
if (player && player.textTracks.length) {
  const track = player.textTracks[0];
  const caption = document.createElement('p');
  caption.className = 'guide-caption';
  caption.hidden = true;
  player.closest('.guide-player').after(caption);
  const compact = matchMedia('(max-width: 650px)');
  function showCue() {
    const visible = compact.matches && !player.ended && track.mode === 'hidden';
    const text = visible ? track.activeCues?.[0]?.text : '';
    caption.hidden = !text;
    caption.textContent = text || '';
  }
  function setCaptionMode() {
    if (track.mode !== 'showing') track.mode = compact.matches ? 'hidden' : 'disabled';
    showCue();
  }
  player.addEventListener('play', setCaptionMode);
  player.addEventListener('ended', showCue);
  track.addEventListener('cuechange', showCue);
  player.textTracks.addEventListener('change', showCue);
  compact.addEventListener('change', setCaptionMode);
}
const filters = document.querySelectorAll('[data-filter]');
if (filters.length) {
  let selected = 'all';
  const search = document.querySelector('.guide-search input');
  const cards = [...document.querySelectorAll('.feature-card')];
  function update() {
    const query = search.value.trim().toLowerCase();
    let count = 0;
    cards.forEach(card => {
      const show = (selected === 'all' || card.dataset.category === selected) && card.textContent.toLowerCase().includes(query);
      card.hidden = !show;
      if (show) count++;
    });
    document.querySelector('.filter-status').textContent = `Showing ${count} of ${cards.length} feature guides`;
    document.querySelector('.no-results').hidden = count !== 0;
  }
  filters.forEach(button => button.addEventListener('click', () => {
    selected = button.dataset.filter;
    filters.forEach(b => b.setAttribute('aria-pressed', String(b === button)));
    update();
  }));
  search.addEventListener('input', update);
}
