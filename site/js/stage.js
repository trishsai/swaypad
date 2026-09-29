import { FieldView } from './field.js';
import { apps } from './apps.js';

const reduced = matchMedia('(prefers-reduced-motion: reduce)');
const clamp = (v, a, b) => Math.min(b, Math.max(a, v));
const $ = (s, r = document) => r.querySelector(s);

const stage = $('#stage'), pad = $('#pad'), finger = $('#finger'), hudEl = $('#hud');
const hud = new FieldView($('#hud .field'));
const headline = $('h1');

const LOCK = 7, DETENT = 30, STRIP = 0.18; // edge strips are 18% of the pad, as in the app

const s = { app: null, held: false, area: 'centre', control: null, axis: null, tx: 0, ty: 0, phase: 'ready', value: 0, steps: 0, last: 0, base: 0 };
// Two independent springs so x and y never drag each other around.
const spring = { x: 0, y: 0, vx: 0, vy: 0 };
let raf = 0, prev = 0, fx = 0, fy = 0;

const lean = { left: [-0.5, 0], right: [0.5, 0], top: [0, 0.5], bottom: [0, -0.5], centre: [0, 0] };
function target() {
  const soft = v => Math.sign(v) * (1 - 1 / (1 + Math.abs(v) * 1.5)) * 1.35;
  if (!s.held || reduced.matches) return [0, 0];
  let [x, y] = s.axis || s.area !== 'centre' ? lean[s.area] : [0, 0];
  const k = s.area === 'centre' ? 1 : 0.35;
  if (s.axis === 'x') x += clamp(soft(s.tx / 60), -1, 1) * k;
  if (s.axis === 'y') y += clamp(soft(-s.ty / 70), -1, 1) * k;
  return [x, y];
}
function frame(now) {
  const dt = Math.min(0.032, (now - prev) / 1000 || 0.016); prev = now;
  const [tx, ty] = target();
  // Tight while the finger is down, a little give once it has let go.
  const response = s.held ? 0.1 : 0.34, damping = s.held ? 1 : 0.72, w = (2 * Math.PI) / response;
  // Small steps, or a slow frame rate makes the tight spring fly apart.
  const n = Math.ceil(dt / 0.004), h = dt / n;
  for (let i = 0; i < n; i++) {
    spring.vx += (w * w * (tx - spring.x) - 2 * damping * w * spring.vx) * h; spring.x += spring.vx * h;
    spring.vy += (w * w * (ty - spring.y) - 2 * damping * w * spring.vy) * h; spring.y += spring.vy * h;
  }
  hud.draw(spring.x, spring.y, s.held ? [clamp(fx / pad.clientWidth, 0, 1), clamp(fy / pad.clientHeight, 0, 1)] : null);
  headline.style.setProperty('--sway', (spring.x * -11).toFixed(2));
  const still = Math.abs(tx - spring.x) + Math.abs(ty - spring.y) + (Math.abs(spring.vx) + Math.abs(spring.vy)) * 0.01 < 0.002;
  raf = still ? 0 : requestAnimationFrame(frame);
}
const wake = () => { if (!raf) { prev = performance.now(); raf = requestAnimationFrame(frame); } };

function render() {
  hud.state({ ...s, title: s.note ?? s.app.title?.(s.area), detail: s.app.detail?.(s.area) });
  stage.dataset.held = s.held; stage.dataset.phase = s.phase; stage.dataset.area = s.held ? s.area : '';
}
function moveFinger(x, y) { fx = x; fy = y; finger.style.transform = `translate(${x}px, ${y}px)`; }

// ---- The gesture. Pointer, keyboard and the demo script all go through these three calls. ----
function areaAt(x, y) {
  const u = x / pad.clientWidth, v = y / pad.clientHeight, e = s.app.profile.edges;
  const near = [['left', u], ['right', 1 - u], ['top', v], ['bottom', 1 - v]].filter(([k, d]) => d < STRIP && e[k]).sort((a, b) => a[1] - b[1]);
  return near[0]?.[0] ?? 'centre';
}
function press(x, y) {
  moveFinger(x, y);
  const area = areaAt(x, y);
  Object.assign(s, { held: true, area, control: s.app.profile.edges[area] ?? null, axis: null, tx: 0, ty: 0, phase: 'ready', steps: 0, last: 0, note: null });
  s.app.begin?.();
  s.base = s.value = s.app.value ?? volume(); render(); wake();
}
const volume = () => apps.music.value;
function move(dx, dy) {
  if (!s.held) return;
  s.tx += dx; s.ty += dy;
  const p = s.app.profile, edge = p.edges[s.area];
  if (!s.axis) {
    const fixed = s.area === 'centre' ? null : s.area === 'left' || s.area === 'right' ? 'y' : 'x';
    if ((fixed ? Math.abs(fixed === 'x' ? s.tx : s.ty) : Math.max(Math.abs(s.tx), Math.abs(s.ty))) < LOCK) return wake();
    s.axis = fixed ?? (Math.abs(s.tx) > Math.abs(s.ty) ? 'x' : 'y');
  }
  const travel = s.axis === 'x' ? s.tx : -s.ty;
  if (edge?.kind === 'value') {
    // Relative to where the value was, so touching the edge never makes it jump.
    s.control = edge; s.phase = 'adjusting'; s.value = clamp(s.base + travel / (pad.clientHeight * 0.6), 0, 1); apps.music.set(s.value);
  } else if (edge?.once) {
    // One action per slide: arms, fires on release, sliding back cancels.
    const plus = travel > 0; s.dir = plus ? 1 : -1; s.control = plus ? edge.plus : edge.minus; s.phase = Math.abs(travel) > DETENT * 1.2 ? 'armed' : 'tracking';
  } else if (edge) {
    const n = Math.trunc(travel / DETENT);
    if (n !== s.last) {
      const forward = n > s.last;
      s.note = null; for (let i = 0; i < Math.abs(n - s.last); i++) s.app.step(s.area, forward ? 1 : -1);
      s.control = forward ? edge.plus : edge.minus; s.last = n; s.steps = Math.abs(n); s.phase = 'stepped';
    } else if (s.phase !== 'stepped') { s.phase = 'tracking'; s.control = travel > 0 ? edge.plus : edge.minus; }
  } else {
    const dir = s.axis === 'x' ? (travel > 0 ? 'right' : 'left') : travel > 0 ? 'up' : 'down';
    s.dir = dir; s.control = p.centre[dir]; s.phase = s.control && Math.abs(travel) > DETENT * 1.2 ? 'armed' : 'tracking';
  }
  render(); wake();
}
const fire = () => { s.area === 'centre' ? s.app.run(s.dir) : s.app.step(s.area, s.dir); s.phase = 'done'; };
// A click while holding: confirms what asked for one, or sends and opens in the agent layer.
function click() {
  if (!s.held) return;
  if (s.phase === 'armed' && s.control.confirm) fire(); else { const said = s.phase === 'stepped' && s.app.click?.(); if (!said) return; s.phase = 'done'; s.note = said; }
  render();
}
let hideTimer;
function release() {
  if (!s.held) return;
  if (s.phase === 'armed') { if (s.control.confirm) s.phase = 'ready'; else fire(); }
  render();
  s.held = false; stage.dataset.held = false; wake();
  stage.dataset.linger = true; clearTimeout(hideTimer);
  hideTimer = setTimeout(() => { delete stage.dataset.linger; }, ['done', 'stepped'].includes(s.phase) ? 520 : 240);
}

// ---- Real input ----
let touched = false;
function takeOver() { touched = true; script?.abort(); stage.dataset.user = true; }
let id = null, lx = 0, ly = 0;
pad.addEventListener('pointerdown', e => {
  if (id !== null && e.pointerId !== id) return click(); // a second finger is the click
  if (e.button || optionHeld) return;
  takeOver(); pad.setPointerCapture(e.pointerId); id = e.pointerId; lx = e.clientX; ly = e.clientY;
  const r = pad.getBoundingClientRect();
  press(e.clientX - r.left, e.clientY - r.top); e.preventDefault(); pad.focus({ preventScroll: true });
});
pad.addEventListener('pointermove', e => {
  if (e.pointerId !== id) return;
  const r = pad.getBoundingClientRect();
  moveFinger(clamp(e.clientX - r.left, 4, r.width - 4), clamp(e.clientY - r.top, 4, r.height - 4));
  move(e.clientX - lx, e.clientY - ly); lx = e.clientX; ly = e.clientY;
});
for (const t of ['pointerup', 'pointercancel']) pad.addEventListener(t, e => { if (e.pointerId === id) { id = null; release(); } });

// On a laptop the visitor can do the real thing: hold Option and slide on their own trackpad.
let optionHeld = false;
addEventListener('keydown', e => {
  if (e.key !== 'Alt' || e.repeat || id !== null || !visible) return;
  optionHeld = true; takeOver(); const r = pad.getBoundingClientRect(); press(r.width / 2, r.height / 2);
});
addEventListener('pointermove', e => {
  if (!optionHeld || id !== null) return;
  const r = pad.getBoundingClientRect();
  moveFinger(clamp(fx + e.movementX * 0.6, 10, r.width - 10), clamp(fy + e.movementY * 0.6, 10, r.height - 10)); move(e.movementX, e.movementY);
});
addEventListener('pointerdown', () => { if (optionHeld) click(); });
const letGo = () => { if (optionHeld) { optionHeld = false; release(); } };
addEventListener('keyup', e => { if (e.key === 'Alt') letGo(); }); addEventListener('blur', letGo);

// Keyboard: arrows work the middle; hold Shift and they work the edges.
const arrows = { ArrowUp: [0, -1, 'up'], ArrowDown: [0, 1, 'down'], ArrowLeft: [-1, 0, 'left'], ArrowRight: [1, 0, 'right'] };
pad.addEventListener('keydown', e => {
  if (e.key === 'Enter' && s.held) return click();
  const a = arrows[e.key]; if (!a) return;
  e.preventDefault(); takeOver();
  const w = pad.clientWidth, h = pad.clientHeight;
  if (!s.held) press(e.shiftKey ? (a[0] ? w / 2 : w * 0.94) : w / 2, e.shiftKey && a[0] ? h * 0.06 : h / 2);
  const n = s.area === 'centre' ? DETENT * 1.4 : a[0] ? DETENT * 1.02 : 10;
  if (s.area === 'centre') { s.axis = null; s.tx = s.ty = 0; }
  moveFinger(clamp(fx + a[0] * n * 0.6, 6, w - 6), clamp(fy + a[1] * n * 0.6, 6, h - 6)); move(a[0] * n, a[1] * n);
});
pad.addEventListener('keyup', e => { if (arrows[e.key] || e.key === 'Shift') release(); });

// ---- Demo script: one finger, played once per app, dropped the moment someone touches it ----
let script, visible = true;
async function play(app) {
  script?.abort(); if (touched || document.hidden) return;
  if (reduced.matches) return press(pad.clientWidth * 0.93, pad.clientHeight * 0.5); // the guide as a still
  const ctl = (script = new AbortController()), { signal } = ctl;
  const wait = ms => new Promise((ok, no) => { const t = setTimeout(ok, ms); signal.addEventListener('abort', () => { clearTimeout(t); no(signal.reason); }, { once: true }); });
  const glide = (dx, dy, ms) => new Promise((ok, no) => {
    const t0 = performance.now(), x0 = fx, y0 = fy; let px = 0, py = 0;
    const tick = now => {
      if (signal.aborted) return no(signal.reason);
      const p = Math.min(1, (now - t0) / ms), e = p < 0.5 ? 4 * p ** 3 : 1 - (-2 * p + 2) ** 3 / 2;
      const x = dx * e * pad.clientWidth, y = dy * e * pad.clientHeight;
      moveFinger(x0 + x, y0 + y); move(x - px, y - py); px = x; py = y;
      p < 1 ? requestAnimationFrame(tick) : ok();
    };
    requestAnimationFrame(tick);
  });
  const at = (u, v) => press(pad.clientWidth * u, pad.clientHeight * v);
  try { await wait(700); for (;;) { await app.demo({ at, glide, wait, release, click }); if (!app.loop) break; await wait(2200); } } catch { if (s.held && id === null && !optionHeld) release(); }
}

// ---- Foreground app follows the scroll ----
function activate(name) {
  if (s.app?.name === name) return;
  if (s.held) release();
  script?.abort(); touched = false;
  s.app = apps[name];
  stage.dataset.app = name; $('#frontapp').textContent = s.app.front;
  document.querySelectorAll('[data-screen]').forEach(el => { const on = el.dataset.screen === name; el.classList.toggle('on', on); el.inert = !on; });
  hud.profile(s.app.profile); s.phase = 'ready'; render();
  play(s.app);
}
const io = new IntersectionObserver(es => es.forEach(e => e.isIntersecting && activate(e.target.dataset.chapter)), { rootMargin: matchMedia('(max-width: 900px)').matches ? '-72% 0px -27% 0px' : '-50% 0px -50% 0px' });
document.querySelectorAll('[data-chapter]').forEach(c => io.observe(c));
new IntersectionObserver(([e]) => { visible = e.isIntersecting; if (!visible) script?.abort(); }).observe(stage);

new ResizeObserver(([e]) => { const w = e.contentRect.width; hudEl.style.setProperty('--s', w < 520 ? clamp(w / 560, 0.55, 0.9) : clamp(w / 860, 0.72, 1.1)); }).observe($('#display'));
activate('music');
