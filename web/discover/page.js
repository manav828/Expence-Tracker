const eachShare = document.querySelector("#each");
const rupees = new Intl.NumberFormat("en-IN", {
  style: "currency",
  currency: "INR",
  maximumFractionDigits: 0,
});
document.querySelectorAll('input[name="people"]').forEach((input) => {
  input.addEventListener("change", () => {
    const share = 1200 / Number(input.value);
    eachShare.value = rupees.format(share);
    document.querySelector("#owed").value = rupees.format(1200 - share);
  });
});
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
const memberCount = document.querySelector("#family-count");
memberCount.addEventListener("change", () => {
  document.querySelector("#family-price").value = rupees.format(
    399 + Number(memberCount.value) * 349,
  );
});
const tour = document.querySelector("#tour");
if (matchMedia("(max-width:600px)").matches) tour.poster = "record-entries.webp";
const chapters = [...document.querySelectorAll(".film-chapters button")];
for (const chapter of chapters) {
  chapter.addEventListener("click", () => {
    const seek = () => {
      tour.currentTime = Number(chapter.dataset.time);
    };
    if (tour.readyState >= 1) seek();
    else tour.addEventListener("loadedmetadata", seek, { once: true });
    tour.play().catch(() => tour.focus());
  });
}
tour.addEventListener("timeupdate", () => {
  const index = chapters.filter(chapter => tour.currentTime >= Number(chapter.dataset.time)).length - 1;
  chapters.forEach((chapter, i) =>
    chapter.setAttribute("aria-current", String(i === index)),
  );
});
const theatre = document.querySelector(".theatre");
const motion = matchMedia("(prefers-reduced-motion: reduce)");
let queued = false;
function moveBackdrop() {
  queued = false;
  const distance = Math.max(0, -theatre.getBoundingClientRect().top);
  theatre.style.setProperty(
    "--drift",
    motion.matches ? "0px" : Math.min(40, distance * 0.13) + "px",
  );
}
window.addEventListener(
  "scroll",
  () => {
    if (!queued && !motion.matches) {
      queued = true;
      requestAnimationFrame(moveBackdrop);
    }
  },
  { passive: true },
);
motion.addEventListener("change", moveBackdrop);
const purchases = [...document.querySelectorAll(".entry-demo input")];
for (const purchase of purchases) {
  purchase.addEventListener("change", () => {
    const total = purchases.reduce(
      (sum, entry) => sum + (entry.checked ? Number(entry.value) : 0),
      0,
    );
    document.querySelector("#morning-total").value = rupees.format(total);
  });
}
document.querySelector(".film-link").addEventListener("click", () => {
  tour.play().catch(() => tour.focus());
});
const menuButton = document.querySelector(".menu-trigger");
const mainLinks = document.querySelector("#primary-links");
function showMenu(open) {
  menuButton.setAttribute("aria-expanded", String(open));
  mainLinks.classList.toggle("open", open);
}
menuButton.addEventListener("click", () => showMenu(menuButton.getAttribute("aria-expanded") !== "true"));
mainLinks.addEventListener("click", () => showMenu(false));
document.addEventListener("click", event => {
  if (!event.target.closest(".mast")) showMenu(false);
});
document.addEventListener("keydown", event => {
  if (event.key === "Escape" && mainLinks.classList.contains("open")) {
    showMenu(false);
    menuButton.focus();
  }
});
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
