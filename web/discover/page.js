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
function renderSubtitle() {
  const cues = track.track.activeCues;
  subtitles.textContent = cues?.[0]?.text || '';
}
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
      const path = 'media/demos/' + button.dataset.demo;
      for (const item of demos) item.setAttribute('aria-pressed', String(item === button));
      document.querySelector('#demo-info').textContent = button.dataset.info;
      tour.setAttribute('aria-label', button.textContent);
      subtitles.textContent = '';
      tour.removeAttribute('poster');
      tour.querySelector('track').src = path + '.vtt';
      tour.src = 'media/tour/' + button.dataset.demo + '.mp4';
    }
    tour.play().catch(() => { tour.controls = true; play.hidden = true; tour.focus(); });
  });
}
const play = document.querySelector('.tour-play');
tour.controls = false;
play.hidden = false;
play.addEventListener('click', () => tour.play().catch(() => { tour.controls = true; play.hidden = true; tour.focus(); }));
tour.addEventListener('play', () => {
  tour.controls = true;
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
