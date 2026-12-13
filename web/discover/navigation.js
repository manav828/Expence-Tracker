(() => {
  const menuButton = document.querySelector(".menu-trigger");
  const mainLinks = document.querySelector("#primary-links");
  function showMenu(open) {
    menuButton.setAttribute("aria-expanded", String(open));
    mainLinks.classList.toggle("open", open);
  }
  menuButton.addEventListener("click", () => showMenu(menuButton.getAttribute("aria-expanded") !== "true"));
  mainLinks.addEventListener("click", () => showMenu(false));

  document.addEventListener("click", event => {
    if (!event.target.closest(".mast") || event.target.closest(".appearance-menu")) showMenu(false);
  });
  document.addEventListener("keydown", event => {
    if (event.key === "Escape" && mainLinks.classList.contains("open")) {
      showMenu(false);
      menuButton.focus();
    }
  });
})();
