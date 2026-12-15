const player = document.querySelector('.family-player video');
const cueTrack = player.querySelector('track');
const caption = document.querySelector('.family-caption');
const target = document.querySelector('.family-player .tap-point');
const chapters = document.querySelectorAll('[data-chapter]');
const panels = document.querySelectorAll('.chapter-copy');
const playChapter = document.querySelector('#play-chapter');
const seekChapter = document.querySelector('#chapter-time');
const silent = document.querySelector('#chapter-mute');

function displayCue() {
  const cue = cueTrack.track.activeCues?.[0];
  caption.textContent = cue?.text || '';
  const [, x, y] = cue?.id.split('-').map(Number) || [];
  target.hidden = !x || !y;
  if (!target.hidden) {
    target.style.left = x / 412 * 100 + '%';
    target.style.top = y / 842 * 100 + '%';
  }
}
function playVideo() {
  player.play().catch(error => {
    if (error.name !== 'AbortError') player.controls = true;
  });
}
function updateButton() {
  playChapter.textContent = player.ended ? 'Replay' : player.paused ? '▶ Play' : 'Pause';
}
cueTrack.track.mode = 'hidden';
cueTrack.addEventListener('cuechange', displayCue);
player.controls = false;
player.addEventListener('play', updateButton);
player.addEventListener('pause', updateButton);
player.addEventListener('ended', updateButton);
player.addEventListener('timeupdate', () => {
  seekChapter.value = player.duration ? player.currentTime * 100 / player.duration : 0;
  displayCue();
});
seekChapter.oninput = () => {
  if (player.duration) player.currentTime = player.duration * seekChapter.value / 100;
};
silent.onclick = () => {
  player.muted = !player.muted;
  silent.textContent = player.muted ? 'Unmute' : 'Mute';
};
player.onclick = playChapter.onclick = () => player.paused ? playVideo() : player.pause();
chapters.forEach((button, index) => {
  button.onclick = () => {
    chapters.forEach(item => item.setAttribute('aria-pressed', String(item === button)));
    panels.forEach((panel, i) => panel.hidden = i !== index);
    player.pause();
    player.removeAttribute('poster');
    player.setAttribute('aria-label', button.textContent);
    target.hidden = true;
    caption.textContent = '';
    const path = 'media/tour/family-' + button.dataset.chapter;
    cueTrack.src = path + '.vtt';
    player.src = path + '.mp4';
    cueTrack.track.mode = 'hidden';
    playVideo();
  };
});
document.querySelector('#start-story').onclick = () => {
  document.querySelector('#walkthrough').scrollIntoView();
  chapters[0].click();
};
