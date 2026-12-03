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
const video = document.querySelector('.guide-player video');
if (video) {
  let chapterOnly = true;
  const start = Number(video.dataset.start);
  const end = Number(video.dataset.end);
  video.addEventListener('loadedmetadata', () => {
    if (chapterOnly && Math.abs(video.currentTime - start) > 1) video.currentTime = start;
  });
  video.addEventListener('timeupdate', () => {
    if (chapterOnly && video.currentTime >= end) video.pause();
  });
  video.addEventListener('play', () => {
    if (chapterOnly && (video.currentTime >= end || video.currentTime < start - 0.5)) video.currentTime = start;
  });
  document.querySelector('[data-full-video]').addEventListener('click', event => {
    chapterOnly = !chapterOnly;
    if (!chapterOnly) {
      // Remove the media fragment's playback window for the full walkthrough.
      video.querySelector('source').src = video.querySelector('source').src.split('#')[0];
      video.load();
    }
    video.currentTime = chapterOnly ? start : 0;
    event.currentTarget.textContent = chapterOnly ? 'Watch the whole feature walkthrough ↗' : 'Return to this feature chapter ↩';
    video.play().catch(() => {});
  });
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
