// Motion explains a section's arrival, runs once, and never gates interaction.
(() => {
  const preference = matchMedia('(prefers-reduced-motion: reduce)');
  const elements = document.querySelectorAll('.cinema,.chapter,.group-guide,.insights,.extras,.utility,.plans,.blog-section,.questions');
  let observer;
  function configure() {
    observer?.disconnect();
    if (preference.matches || !('IntersectionObserver' in window)) return;
    observer = new IntersectionObserver(entries => {
      entries.forEach(entry => {
        if (!entry.isIntersecting) return;
        entry.target.classList.add('revealed');
        observer.unobserve(entry.target);
      });
    }, {threshold:.07});
    elements.forEach(element => {
      element.dataset.reveal = '';
      if (!element.classList.contains('revealed')) observer.observe(element);
    });
  }
  configure();
  preference.addEventListener('change', configure);
})();
