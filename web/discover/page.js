if (
  "IntersectionObserver" in window &&
  !matchMedia("(prefers-reduced-motion: reduce)").matches
) {
  const observer = new IntersectionObserver(
    (entries) => {
      for (const entry of entries) {
        if (!entry.isIntersecting) continue;
        entry.target.classList.add("entered");
        observer.unobserve(entry.target);
      }
    },
    { threshold: 0.22 },
  );
  document
    .querySelectorAll(".chapter, .group-guide, .insights, .plans")
    .forEach((chapter) => observer.observe(chapter));
}

const downloadUrl = document.querySelector(
  'meta[name="android-download-url"]',
).content;
if (downloadUrl.startsWith("https://")) {
  const launch = document.querySelector("#launch");
  const webAlternative = document.createElement("a");
  webAlternative.href = launch.href;
  webAlternative.textContent = "Use the web app instead";
  document.querySelector("#platform").replaceChildren(webAlternative);
  for (const link of [
    launch,
    ...document.querySelectorAll('a.btn[href="/#get"], a[data-acquire]'),
  ]) {
    link.href = downloadUrl;
    link.firstChild.textContent = "Download for Android ";
  }
}
const tour = document.querySelector("#tour");
const subtitles = document.querySelector('.tour-subtitle');
const track = tour.querySelector('track');
// Keep each original WebVTT cue for fullscreen. On narrow screens divide
// it into short phrases, timed in proportion to their word counts.
const scene = tour.closest('.tour-scene');
const measure = document.createElement('canvas').getContext('2d');
const tap = document.querySelector('.tap-point');
let activeCue;
let phrases = [];
function renderSubtitle() {
  const cue = track.track.activeCues?.[0];
  if (cue !== activeCue) {
    activeCue = cue;
    const [, x, y] = cue?.id.split('-').map(Number) || [];
    tap.hidden = !x || !y;
    if (!tap.hidden) {
      tap.style.left = x / 412 * 100 + '%';
      tap.style.top = y / 842 * 100 + '%';
    }
    phrases = [];
    if (cue) {
      const style = getComputedStyle(subtitles);
      measure.font = style.fontWeight + ' ' + style.fontSize + ' ' + style.fontFamily;
      const words = cue.text.trim().split(/\s+/);
      const limit = scene.clientWidth - 54;
      let start = 0;
      while (start < words.length) {
        let end = start + 1;
        while (end < words.length &&
          measure.measureText(words.slice(start, end + 1).join(' ')).width <= limit) end++;
        if (end === words.length - 1 && end - start > 2) end--;
        phrases.push({
          text: words.slice(start, end).join(' '),
          until: cue.startTime + (cue.endTime - cue.startTime) * end / words.length,
        });
        start = end;
      }
    }
  }
  const line = phrases.find(part => tour.currentTime < part.until)?.text || '';
  if (subtitles.textContent !== line) subtitles.textContent = line;
}
function reflowCaptions() {
  activeCue = null;
  renderSubtitle();
}
new ResizeObserver(reflowCaptions).observe(scene);
document.fonts.ready.then(reflowCaptions);
tour.addEventListener('timeupdate', renderSubtitle);
function enableCaptions() {
  track.track.mode = 'hidden';
  renderSubtitle();
}
track.track.addEventListener('cuechange', renderSubtitle);
track.addEventListener('load', enableCaptions);
tour.addEventListener('loadedmetadata', enableCaptions);
document.addEventListener('fullscreenchange', () => {
  track.track.mode = document.fullscreenElement === tour ? 'showing' : 'hidden';
});
enableCaptions();
const demos = document.querySelectorAll('[data-demo]');
for (const button of demos) {
  button.addEventListener('click', () => {
    if (button.getAttribute('aria-pressed') !== 'true') {
      const path = 'media/tour/' + button.dataset.demo;
      for (const item of demos) item.setAttribute('aria-pressed', String(item === button));
      document.querySelector('#demo-info').textContent = button.dataset.info;
      tour.setAttribute('aria-label', button.textContent);
      tap.hidden = true;
      subtitles.textContent = '';
      tour.removeAttribute('poster');
      tour.querySelector('track').src = path + '.vtt';
      tour.src = 'media/tour/' + button.dataset.demo + '.mp4';
    }
    tour.play().catch(() => { tour.controls = true; play.hidden = true; tour.focus(); });
  });
}
const play = document.querySelector('.tour-play');
const tools = document.querySelector('.tour-tools');
const [pauseButton, soundButton] = tools.querySelectorAll('button');
const seek = tools.querySelector('input');
const film = document.querySelector('#film');
if (document.fullscreenEnabled) {
  const expand = document.createElement('button');
  expand.type = 'button';
  expand.textContent = '⛶';
  expand.setAttribute('aria-label', 'Full screen');
  expand.onclick = () => document.fullscreenElement ? document.exitFullscreen() : film.requestFullscreen();
  document.addEventListener('fullscreenchange', () => {
    expand.setAttribute('aria-label', document.fullscreenElement ? 'Exit full screen' : 'Full screen');
  });
  tools.append(expand);
}
tour.controls = false;
tools.hidden = false;
function syncPlayback() {
  pauseButton.textContent = tour.paused ? '▶' : 'Ⅱ';
  pauseButton.setAttribute('aria-label', tour.paused ? 'Play' : 'Pause');
}
syncPlayback();
pauseButton.onclick = tour.onclick = () => tour.paused ? tour.play() : tour.pause();
soundButton.onclick = () => {
  tour.muted = !tour.muted;
  soundButton.textContent = tour.muted ? 'Sound off' : 'Sound on';
  soundButton.setAttribute('aria-label', tour.muted ? 'Unmute' : 'Mute');
};
seek.oninput = () => {
  if (Number.isFinite(tour.duration)) tour.currentTime = tour.duration * seek.value / 100;
};
tour.addEventListener('timeupdate', () => {
  seek.value = tour.duration ? tour.currentTime / tour.duration * 100 : 0;
});
tour.addEventListener('pause', syncPlayback);
play.hidden = false;
play.addEventListener('click', () => tour.play().catch(() => { tour.controls = true; play.hidden = true; tour.focus(); }));
tour.addEventListener('play', () => {
  syncPlayback();
  play.hidden = true;
  tour.closest('.print').classList.add('playing');
});
tour.addEventListener('pause', () => tour.closest('.print').classList.remove('playing'));
tour.addEventListener('error', () => { play.hidden = true; });
const mainLinks = document.querySelector("#primary-links");
const primarySections = [...mainLinks.querySelectorAll('a')].filter(link => link.hash).map(link => ({
  link, section: document.querySelector(link.hash)
})).filter(item => item.section);
function markCurrentSection() {
  const current = primarySections.reduce((last, item) =>
    item.section.getBoundingClientRect().top <= 130 ? item : last, null);
  for (const item of primarySections) {
    if (item === current) item.link.setAttribute("aria-current", "location");
    else item.link.removeAttribute("aria-current");
  }
}
let navFrame = 0;
window.addEventListener("scroll", () => {
  if (navFrame) return;
  navFrame = requestAnimationFrame(() => {
    markCurrentSection();
    navFrame = 0;
  });
}, { passive: true });
markCurrentSection();
const capture = document.querySelector(".ledger-capture img");
const screenButtons = document.querySelectorAll(".screen-switch button");
for (const button of screenButtons) {
  button.addEventListener("click", () => {
    const home = button.dataset.screen === "home";
    capture.src = home ? "record-home.webp" : "record-analytics.webp";
    capture.alt = home ? "Home after saving two expenses, showing ₹220 spent and both recent transactions." :
      "Analytics showing the ₹220 total and both Food and Dining ledger entries.";
    for (const tab of screenButtons) tab.setAttribute("aria-pressed", String(tab === button));
  });
}

document.querySelector('#watch-family').addEventListener('click', () => {
  document.querySelector('#film').scrollIntoView();
  document.querySelector('[data-demo="family-finance"]').click();
});
