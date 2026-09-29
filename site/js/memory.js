// Boxes that fill with blocks. One block is a quarter of a megabyte, and every box is the same size, so the picture is the data.
const root = document.querySelector('#memory-boxes');
const { apps, date, macOS } = await (await fetch('data/memory.json')).json();
const reduced = matchMedia('(prefers-reduced-motion: reduce)');
const most = Math.max(...apps.map(a => a.mb));
const PER_MB = 4, COLS = 14, ROWS = Math.ceil(most * PER_MB / COLS) + 1;
const ours = apps.find(a => a.name === 'Swaypad');
const css = getComputedStyle(document.documentElement), ink = css.getPropertyValue('--ink').trim(), lamp = css.getPropertyValue('--lamp').trim();
const tones = [ink, '#35316e', '#4a4687', '#6761a3'];
// The same tidy scatter every time, so nothing depends on chance.
const noise = (i, k) => { const x = Math.sin(i * 127.1 + k * 311.7) * 43758.5453; return x - Math.floor(x); };

root.style.setProperty('--shape', `${COLS} / ${ROWS}`);
const order = [ours, ...apps.filter(a => a !== ours).sort((a, b) => a.mb - b.mb)];
const boxes = order.map(app => {
  const fig = document.createElement('figure'), canvas = document.createElement('canvas'), cap = document.createElement('figcaption');
  fig.className = app === ours ? 'box ours' : 'box'; canvas.setAttribute('aria-hidden', 'true');
  const mb = document.createElement('strong'), name = document.createElement('span'); mb.textContent = `${app.mb} MB`; name.textContent = app.name;
  cap.append(mb, name);
  if (app.note) { const note = document.createElement('small'); note.textContent = app.note; cap.append(note); } fig.append(canvas, cap); root.append(fig);
  const n = Math.max(1, Math.round(app.mb * PER_MB));
  const blocks = Array.from({ length: n }, (_, i) => {
    const row = Math.floor(i / COLS), start = row * 40 + noise(i, 1) * 90;
    return { col: i % COLS, row, start, spin: (noise(i, 2) - .5) * 1.6, tone: app === ours ? lamp : tones[Math.floor(noise(i, 3) * tones.length)] };
  });
  return { app, canvas, blocks, done: false };
});
function draw(box, t) {
  const { canvas, blocks } = box, w = canvas.clientWidth, dpr = Math.min(2, devicePixelRatio), h = canvas.clientHeight, pad = 7, cell = (w - pad * 2) / COLS;
  if (canvas.width !== Math.round(w * dpr)) { canvas.width = Math.round(w * dpr); canvas.height = Math.round(h * dpr); }
  const c = canvas.getContext('2d'); c.setTransform(dpr, 0, 0, dpr, 0, 0); c.clearRect(0, 0, w, h);
  let moving = false;
  for (const b of blocks) {
    const rest = h - pad - (b.row + 1) * cell, fall = 420, since = t - b.start;
    if (since < 0) { moving = true; continue; }
    let y = rest, turn = 0;
    if (since < fall) { const p = since / fall; y = -cell + (rest + cell) * p * p; turn = b.spin * (1 - p); moving = true; }
    else if (since < fall + 190) { const p = (since - fall) / 190; y = rest - Math.sin(p * Math.PI) * cell * .55; turn = b.spin * .08 * Math.sin(p * Math.PI); moving = true; }
    c.save(); c.translate(pad + (b.col + .5) * cell, y + cell / 2); c.rotate(turn); c.fillStyle = b.tone;
    const s = cell * .84; c.beginPath(); c.roundRect(-s / 2, -s / 2, s, s, cell * .22); c.fill(); c.restore();
  }
  return moving;
}
const still = 1e9, all = t => boxes.map(b => draw(b, t)).some(Boolean);
let t0 = 0;
const frame = now => { if (all(now - t0)) requestAnimationFrame(frame); };
if (reduced.matches) all(still);
else new IntersectionObserver((es, io) => { if (es[0].isIntersecting) { io.disconnect(); t0 = performance.now(); requestAnimationFrame(frame); } }, { threshold: .3 }).observe(root);
let last = innerWidth; addEventListener('resize', () => { if (innerWidth !== last) { last = innerWidth; all(still); } });
document.querySelector('#memory-text').textContent = `${order.map(a => `${a.name} ${a.version}: ${a.mb} MB${a.note ? ` (${a.note.toLowerCase()})` : ''}`).join(', ')}.`;
document.querySelector('#memory-when').textContent = `${new Date(date + 'T12:00').toLocaleDateString('en', { day: 'numeric', month: 'long', year: 'numeric' })} on macOS ${macOS}`;
