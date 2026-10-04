// The conductor. Scroll position decides where the camera is; the finger, real or shown, decides what the laptop does.
import { World } from './world.js';
import { Gesture } from './gesture.js';
import { loadLayouts } from './layouts.js';
import { makeApps, PROMPTS, FILES, wrap } from './screens.js';
import { reading } from './pad.js';
import { icon } from './icons.js';

const $ = (s, r = document) => r.querySelector(s), $$ = (s, r = document) => [...r.querySelectorAll(s)];
const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v)), lerp = (a, b, t) => a + (b - a) * t, seg = (t, a, b) => clamp((t - a) / (b - a)), smooth = x => x * x * x * (x * (x * 6 - 15) + 10);
const touch = matchMedia('(pointer: coarse)').matches, still = matchMedia('(prefers-reduced-motion: reduce)').matches, small = innerWidth < 820 || matchMedia('(pointer: coarse)').matches && innerWidth < 1000, portrait = () => innerWidth / innerHeight < .95, query = new URLSearchParams(location.search);

// ---------------------------------------------------------------- the camera's stops, one per beat
// pos, look, fov, shift (how far to push the picture across the frame, so words have room)
const S = (pos, look, fov, shift = [0, 0], sway = 1.6, more) => ({ pos, look, fov, shift, sway, ...more });
const L = [.9, 0, 0, 0], R = [0, .9, 0, 0], B = [0, 0, .9, 0];   // where the shade behind the words is
const WIDE = {
  hero: S([-23, 30, 49], [0, 5.4, -3], 30, [.21, -.05], 2.6, { scrim: [.35, 0, .82, 0] }), hold: S([0, 16, 25.5], [7, 1, .3], 27, [-.25, .0], 1.2, { scrim: R }), volume: S([-12.7, 32, 50.5], [0, 6.2, -3.5], 31, [.235, .035], 1.8, { scrim: L }), tabs: S([12.7, 32.5, 50.5], [0, 6.2, -3.5], 31, [-.235, .035], 1.8, { scrim: R }),
  t3: S([-7.5, 29, 52.5], [0, 6.8, -4], 31, [.235, .035], 1.6, { scrim: L }), claude: S([8.5, 28, 52.5], [0, 6.8, -4], 31, [-.235, .035], 1.6, { scrim: R }), term: S([-10.7, 30, 51.5], [0, 6.6, -4], 31, [.235, .035], 1.6, { scrim: L }),
  agents: S([0, 15, 60], [0, 9.4, -2], 32, [0, -.10], 2.2, { scrim: [0, 0, 1.1, 0] }), stack: S([-22, 24, 35], [0, 4.4, 6.6], 30, [.115, .04], 1.6, { screen: false, scrim: L }), memory: S([0, -61, 27], [0, -67.4, 0], 27, [0, .13], 1.2, { screen: false }), all: S([0, -57, 61], [0, -67.4, 0], 27, [0, .10], 1.6, { screen: false }), end: S([0, 40, -44], [0, 3, -2], 32, [0, .10], 1.8, { scrim: [0, 0, .9, 0] }),
};
const T_ = [0, 0, 0, .9], TALL = {
  hero: S([-18, 62, 78], [0, 5, -3], 33, [.02, .235], 1, { scrim: T_ }), hold: S([6, 24, 34], [4.4, 1, 1], 30, [0, .22], .6, { scrim: T_ }), volume: S([-9, 62, 80], [0, 5, -3], 32, [0, .235], .8, { scrim: T_ }), tabs: S([9, 62, 80], [0, 5, -3], 32, [0, .24], .8, { scrim: T_ }),
  t3: S([-5, 56, 84], [0, 5, -3], 32, [0, .25], .8, { scrim: T_ }), claude: S([5, 56, 84], [0, 5, -3], 32, [0, .25], .8, { scrim: T_ }), term: S([-5, 58, 83], [0, 5, -3], 32, [0, .25], .8, { scrim: T_ }),
  agents: S([0, 34, 100], [0, 9, -2], 32, [0, .22], .8, { scrim: T_ }), stack: S([-30, 44, 64], [0, 3, 6.6], 32, [-.06, .20], .8, { screen: false, scrim: T_ }), memory: S([0, -58, 52], [0, -67.4, 0], 30, [0, .14], .6, { screen: false }), all: S([0, -62, 84], [0, -76.6, 0], 30, [0, .135], .6, { screen: false }), end: S([0, 62, -74], [0, 4, -2], 32, [0, .04], .6, { scrim: [0, 0, .7, 0] }),
};
const BEATS = [
  { id: 'hero', len: 1.0, app: 'system', palette: 'violet' }, { id: 'hold', len: 1.15, app: 'system', palette: 'plum' }, { id: 'volume', len: 1.1, app: 'system', palette: 'violet' }, { id: 'tabs', len: 1.2, app: 'safari', palette: 'indigo' },
  { id: 't3', len: 1.5, app: 't3code', palette: 'magenta' }, { id: 'claude', len: 1.5, app: 'claude-code-terminal', palette: 'coral' }, { id: 'term', len: 1.4, app: 'terminal', palette: 'plum' },
  { id: 'agents', len: 2.0, app: 'agents', palette: 'coral' }, { id: 'stack', len: 1.4, app: 'terminal', palette: 'indigo' }, { id: 'memory', len: 2.2, app: 'terminal', palette: 'night' },
];
const total = BEATS.reduce((a, b) => a + b.len, 0); let run = 0; for (const b of BEATS) { b.from = run; run += b.len; }

// Where a finger starts, and how far it goes, as shares of the pad.
const up = (x, d, ms = 1100) => ({ at: [x, .5 + d / 2], by: [0, -d], ms }), along = (y, d, ms = 1200) => ({ at: [.5 - d / 2, y], by: [d, 0], ms }), mid = (dx, dy, ms = 620) => ({ at: [.5 - dx * .5, .5 - dy * .5], by: [dx, dy], ms });
const DEMOS = {
  hero: [{ ...up(.93, .2, 1500), back: .6 }, along(.08, .3)], hold: [{ press: true, ms: 2600 }], volume: [{ ...up(.93, .24, 1700), back: .85 }],
  tabs: [along(.08, .22, 1100), along(.08, -.22, 1100), { ...mid(-.3, 0, 700), cancel: true }],
  t3: [along(.08, .20, 1200), mid(.3, 0), mid(0, .42), { tap: true }], claude: [mid(0, -.42), along(.92, -.24, 1300), { tap: true }, { ...mid(0, .42), cancel: true }], term: [{ ...along(.08, .1, 700), back: 1 }, { ...mid(0, -.42), twice: true }, up(.07, .44, 1300), { tap: true }],
  agents: [{ ...along(.08, .19, 1300) }, along(.92, .24, 1300), { ...up(.07, .34, 1200), click: true }, { tap: true }], stack: [{ at: [.3, .6], by: [.4, -.3], ms: 2400 }], memory: [],
};

// ---------------------------------------------------------------- state
const g = new Gesture(); let apps, world, beat = null, t = 0, seen = false, user = 0, visible = true;
const film = $('#film'), canvas = $('#world'), padEl = $('#pad'), readout = $('#readout'), meter = $('#meter'), chapters = $$('#chapters a'), panels = Object.fromEntries($$('[data-beat]').map(e => [e.dataset.beat, e]));

function measure() { const h = innerHeight; film.style.height = `${(total + .35) * 100}svh`; world?.resize(innerWidth, h); place(true); }
const span = () => film.offsetHeight - innerHeight * 1.35;
const goTo = (id, p = .34) => { const b = BEATS.find(b => b.id === id); if (!b) return false; scrollTo({ top: film.offsetTop + (b.from + b.len * (id === 'hero' ? 0 : p)) / total * span(), behavior: still ? 'auto' : 'smooth' }); return true; };

// ---------------------------------------------------------------- the finger that shows how
let script;
function stopScript() { clearTimeout(rest.t); if (!script) return; script.abort(); script = null; g.cancel(); }
async function play(id, only) {
  stopScript(); if (!world?.ready || document.hidden) return; const app = apps[beat.app], moves = DEMOS[id] ?? []; if (!moves.length) return; const { signal } = script = new AbortController();
  const wait = ms => new Promise((ok, no) => { const i = setTimeout(ok, ms); signal.addEventListener('abort', () => { clearTimeout(i); no(signal.reason); }, { once: true }); });
  const glide = (dx, dy, ms) => new Promise((ok, no) => { const t0 = performance.now(); let a = 0; const step = now => { if (signal.aborted) return no(signal.reason); const p = Math.min(1, (now - t0) / ms), e = p < .5 ? 4 * p ** 3 : 1 - (-2 * p + 2) ** 3 / 2; g.move(dx * (e - a), dy * (e - a)); a = e; p < 1 ? requestAnimationFrame(step) : ok(); }; requestAnimationFrame(step); });
  const mark = i => $$('[data-move]', panels[id]).forEach(e => { const on = +e.dataset.move === i; e.toggleAttribute('data-on', on); if (on) e.style.setProperty('--ms', `${(moves[i].ms ?? 500) + 1500}ms`); });
  try {
    await wait(only == null ? 650 : 120); app.back(); app.set('volume', .42);
    for (let round = 0; ; round++) {
      for (let i = only ?? 0; i < moves.length; i++) {
        const m = moves[i]; mark(i); g.hold(); world.holdTo = 1; await wait(m.press ? m.ms : 380);
        if (m.press) { g.release(); await wait(900); continue; }
        if (m.tap) { g.touch(.5, .5); await wait(260); g.click(); await wait(1500); }
        else for (let k = m.twice ? 2 : 1; k--;) {
          g.touch(...m.at); await wait(200); await glide(...m.by, still ? 1 : m.ms); await wait(m.click ? 1100 : 420); if (m.click) { g.click(); await wait(1300); }
          if (m.cancel) { await wait(500); await glide(-m.by[0], -m.by[1], 620); await wait(350); } else if (m.back) { await wait(300); await glide(-m.by[0] * m.back, -m.by[1] * m.back, m.ms); await wait(420); }
          g.lift(); await wait(k ? 520 : 900);
        }
        g.release(); await wait(only == null ? 520 : 900); if (only != null) break;
      }
      if (only != null) { await wait(700); only = null; }
      if (still) break; app.back(); await wait(900);
    }
  } catch (e) { if (!signal.aborted) throw e; }
}

// ---------------------------------------------------------------- the visitor's own finger
let id_ = null, lx = 0, ly = 0, option = false; const takeOver = () => { stopScript(); if (g.held && id_ == null && !option) g.cancel(); user = performance.now(); document.documentElement.dataset.played = ''; };
const rest = () => { clearTimeout(rest.t); rest.t = setTimeout(() => { if (id_ == null && !option && beat && seen) play(beat.id); }, 5200); };
padEl.addEventListener('pointerdown', e => { if (e.button) return; if (id_ != null && e.pointerId !== id_) return g.click(); const p = world.padAt(e.clientX, e.clientY); if (!p) return; e.preventDefault(); takeOver(); padEl.setPointerCapture(e.pointerId); id_ = e.pointerId; [lx, ly] = [p.u, p.v]; g.touch(p.u, p.v); });
padEl.addEventListener('pointermove', e => { if (e.pointerId !== id_) return; const p = world.padAt(e.clientX, e.clientY, true); if (!p) return; g.move(p.u - lx, p.v - ly); [lx, ly] = [p.u, p.v]; });
const lift = e => { if (e.pointerId !== id_) return; id_ = null; const quiet = !g.axis; if (quiet && g.area === 'centre') g.click(); g.release(); rest(); };
padEl.addEventListener('pointerup', lift); padEl.addEventListener('pointercancel', lift);
// The real thing: hold Option on your own keyboard and slide.
addEventListener('keydown', e => { if (e.key !== 'Alt' || e.repeat || !world?.ready || !visible || option) return; option = true; takeOver(); document.documentElement.toggleAttribute('data-option', true); g.hold(); });
addEventListener('pointermove', e => { world?.pointer.set(e.clientX / innerWidth, 1 - e.clientY / innerHeight); if (world) { world.aimX = e.clientX / innerWidth - .5; world.aimY = .5 - e.clientY / innerHeight; } if (option) { const x = e.clientX / innerWidth, y = e.clientY / innerHeight; g.touching ? g.move(x - lx, y - ly) : g.touch(x, y); [lx, ly] = [x, y]; } }, { passive: true });
addEventListener('pointerdown', () => option && g.click()); const letGo = () => { if (option) { option = false; document.documentElement.toggleAttribute('data-option', false); g.release(); rest(); } }; addEventListener('keyup', e => e.key === 'Alt' && letGo()); addEventListener('blur', letGo);
const arrows = { ArrowUp: [0, -1], ArrowDown: [0, 1], ArrowLeft: [-1, 0], ArrowRight: [1, 0] };
padEl.addEventListener('keydown', e => {
  if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); takeOver(); if (!g.touching) g.touch(.5, .5); g.click(); return; } const a = arrows[e.key]; if (!a) return; e.preventDefault(); takeOver();
  if (e.shiftKey) { const area = a[0] ? [.5, .08] : [.93, .5]; if (!g.touching || g.area === 'centre') g.touch(...area); g.move(a[0] * .087, a[1] * .045); } else { g.touch(.5, .5); g.move(a[0] * .2, a[1] * .33); }
});
padEl.addEventListener('keyup', e => { if (arrows[e.key] && !e.shiftKey || e.key === 'Shift' || e.key === 'Enter') { g.release(); rest(); } });

let lastRead = '';
g.onchange = s => {
  if (!world) return; if (option) document.documentElement.dataset.area = s.area; world.holdTo = s.held || beat?.id === 'stack' ? 1 : 0; const r = s.held && s.axis ? reading(s) : null, name = { left: 'Left edge', right: 'Right edge', top: 'Top edge', bottom: 'Bottom edge', centre: 'Middle' }[s.area];
  const line = !s.held ? (touch ? 'Slide on the trackpad' : 'Hold ⌥ Option and move, or press the trackpad') : r ? `${name}: ${s.control?.value ? `${s.control.label} ${r.title}` : r.title}` : 'Holding'; if (line !== lastRead) { readout.textContent = lastRead = line; }
};

// ---------------------------------------------------------------- scroll
function enter(b) {
  const from = beat; beat = b; stopScript(); g.release(); const app = apps[b.app]; if (g.app !== app) g.use(app); if (b.id === 'agents') { app.under = apps.t3code; } world.show(app); world.palette = b.palette; world.shiftTo = b.id === 'agents' ? 1 : 0; g.onchange(g);
  if (from) from.app !== b.app && apps[from.app].back(); chapters.forEach(a => a.toggleAttribute('aria-current', a.dataset.for.split(' ').includes(b.id))); const now = chapters.find(a => a.hasAttribute('aria-current')); if (now) { const p = now.parentElement; p.style.setProperty('--x', `${now.offsetLeft}px`); p.style.setProperty('--w', `${now.offsetWidth}px`); }
  if (seen) play(b.id);
}
let exact = 0;
function place(jump) { exact = clamp((scrollY - film.offsetTop) / span()) * total; if (jump) t = exact; }
const poses = () => (portrait() ? TALL : WIDE);
function mixPose(a, b, e) {
  const o = {}, da = a.pos.map((v, i) => v - a.look[i]), db = b.pos.map((v, i) => v - b.look[i]), la = Math.hypot(...da), lb = Math.hypot(...db), look = a.look.map((v, i) => lerp(v, b.look[i], e)), dir = da.map((v, i) => lerp(v / la, db[i] / lb, e)), n = Math.hypot(...dir), len = Math.exp(lerp(Math.log(la), Math.log(lb), e)) * (1 + Math.sin(e * Math.PI) * .06);
  o.look = look; o.pos = dir.map((v, i) => look[i] + v / n * len); o.fov = lerp(a.fov, b.fov, e); o.shift = a.shift.map((v, i) => lerp(v, b.shift[i], e)); o.sway = lerp(a.sway, b.sway, e); o.screen = a.screen !== false || b.screen !== false; o.scrim = [0, 1, 2, 3].map(i => lerp(a.scrim?.[i] ?? 0, b.scrim?.[i] ?? 0, e)); return o;
}
let last = 0, slow = 0, endP = 0;
function frame(now) {
  requestAnimationFrame(frame); const dt = Math.min(.034, (now - last) / 1000 || .016), gap = now - last; last = now; if (!world?.ready || document.hidden) return;
  const y = scrollY, end = $('#end').getBoundingClientRect(), inFilm = y < film.offsetTop + film.offsetHeight - innerHeight * .02, inEnd = end.top < innerHeight; visible = inFilm || inEnd; canvas.style.visibility = visible ? '' : 'hidden'; document.documentElement.toggleAttribute('data-past', !inFilm); if (chapters.past !== !inFilm) { chapters.past = !inFilm; chapters.forEach(a => a.toggleAttribute('data-off', !inFilm)); } place(); if (!visible) { padEl.style.display = 'none'; if (script) { stopScript(); g.release(); } return; }
  t = still ? exact : t + (exact - t) * (1 - Math.exp(-dt * 7)); if (Math.abs(t - exact) < .0004) t = exact;
  let b = BEATS.findLast(b => t >= b.from - .001) ?? BEATS[0]; const i = BEATS.indexOf(b), next = BEATS[i + 1], p = clamp((t - b.from) / b.len), leave = next ? smooth(seg(p, .74, 1)) : 0, P = poses(), showing = p > .87 && next ? next : b;
  endP = inEnd && !inFilm ? 1 : 0;
  if (endP) { if (world.palette !== 'violet') world.palette = 'violet'; const e = still ? 1 : smooth(seg(1 - end.top / innerHeight, .1, 1)); world.lidTo = 1 - e; world.pour = 0; world.stack = 0; world.cards = 0; world.pane = 0; world.holdTo = 0; world.shot(P.end); if (script) { stopScript(); g.release(); } if (world.now !== apps.system) world.show(apps.system); }
  else {
    if (showing !== beat) enter(showing); world.lidTo = 1; world.palette = beat.palette; world.shot(b.id === 'memory' ? mixPose(P.memory, P.all, smooth(seg(p, .42, .72))) : mixPose(P[b.id], P[next.id], leave));
    const local = id => { const q = BEATS.find(x => x.id === id); return (t - q.from) / q.len; }, sp = local('stack'), ap = local('agents'), mp = local('memory');
    world.stack = still ? +(sp > 0 && sp < 1) : smooth(seg(sp, -.02, .34)) * (1 - smooth(seg(sp, .70, .92))); if (beat.id === 'stack') world.holdTo = 1; world.cards = smooth(seg(ap, .02, .24)) * (1 - smooth(seg(ap, .80, .96))); world.pour = mp > -.22 ? Math.max(.0001, still ? 1 : seg(mp, 0, .96)) : 0; world.drift = -t * .035; world.spin = t * .16;
    // The fluted pane crosses where one app hands over to another.
    const cross = [4, 5, 6].map(k => BEATS[k].from).find(f => Math.abs(t - f) < .34); world.pane = cross == null || still ? 0 : seg(t, cross - .34, cross + .22);
  }
  world.lookX += ((world.aimX ?? 0) - world.lookX) * (still ? 0 : 1 - Math.exp(-dt * 4)); world.lookY += ((world.aimY ?? 0) - world.lookY) * (still ? 0 : 1 - Math.exp(-dt * 4)); world.canPlay = !endP && beat?.id !== 'memory'; document.documentElement.toggleAttribute('data-idle', !world.canPlay);
  world.render(dt, now, apps[beat?.app ?? 'system'], g);
  // words
  for (const q of BEATS) { const el = panels[q.id], lp = (t - q.from) / q.len, a = q.id === 'hero' ? 1 - seg(lp, .5, .78) : seg(lp, .0, .16) * (1 - (q === BEATS.at(-1) ? 0 : seg(lp, .72, .88))), shown = a > .002 && !endP; if (el._a !== (shown ? a : 0)) { el._a = shown ? a : 0; el.style.opacity = el._a; el.style.visibility = shown ? 'visible' : 'hidden'; el.style.setProperty('--go', q.id === 'hero' ? 1 : smooth(seg(lp, -.02, .26)).toFixed(3)); el.style.setProperty('--y', `${still ? 0 : ((1 - seg(lp, 0, .2)) * (q.id === 'hero' ? 0 : 28) - seg(lp, .7, .9) * 34).toFixed(1)}px`); el.inert = a < .5; } }
  overlay(); meter.style.setProperty('--p', (exact / total).toFixed(4));
  if (gap > 26 && gap < 120) { if (++slow > 50 && (world.quality ?? 1) > .6) { world.quality = (world.quality ?? 1) - .2; world.resize(innerWidth, innerHeight); slow = 0; } } else slow = Math.max(0, slow - .5);
}

// ---------------------------------------------------------------- real text and real controls laid over the picture
const q = {}, tags = $$('[data-tag]'); let boxTags;
function overlay() {
  const w = world, i = w.info.pad, y = i.z + w.parts[0].y * w.stack, c = [[-.5, -.5], [.5, -.5], [.5, .5], [-.5, .5]].map(([a, b]) => { w.project(a * i.w, y, -i.y + b * i.d, q); return [q.x, q.y]; });
  if (w.canPlay) { const x0 = Math.min(...c.map(p => p[0])), x1 = Math.max(...c.map(p => p[0])), y0 = Math.min(...c.map(p => p[1])), y1 = Math.max(...c.map(p => p[1])); Object.assign(padEl.style, { display: '', left: `${x0}px`, top: `${y0}px`, width: `${x1 - x0}px`, height: `${y1 - y0}px`, clipPath: `polygon(${c.map(p => `${p[0] - x0}px ${p[1] - y0}px`).join(',')})` }); const h = $('#hint'); h.style.transform = `translate(${(c[2][0] + c[3][0]) / 2}px, ${Math.max(c[2][1], c[3][1]) + 14}px) translateX(-50%)`; } else padEl.style.display = 'none';
  const layers = { glass: 0, film: 1, sensor: 2, haptic: 4 }; for (const el of tags) { const k = layers[el.dataset.tag], part = w.parts[k]; w.project(portrait() ? -2 : 6.2, i.z + part.y * w.stack - .1, -i.y + (portrait() ? 4 : 1.5), q); el.style.transform = `translate(${q.x}px, ${q.y}px)`; el.style.opacity = clamp((w.stack - .75) * 4); }
  if (w.boxes) { boxTags ??= w.boxes.map(b => { const el = document.createElement('div'); el.className = `boxtag${b.ours ? ' ours' : ''}`; el.innerHTML = `<strong></strong><span></span>`; el.firstChild.textContent = `${b.app.mb} MB`; el.lastChild.textContent = b.app.name; $('#boxtags').append(el); return el; }); const on = w.pour > .001 && !endP; $('#boxtags').hidden = !on; if (on) w.boxes.forEach((b, n) => { w.project(b.g.position.x, -70 + b.g.position.y - .55, 2.2, q); boxTags[n].style.transform = `translate(${q.x}px, ${q.y}px) translateX(-50%)`; boxTags[n].style.opacity = b.g.visible ? b.show * seg(w.pour, .02, .08) : 0; }); }
}

// ---------------------------------------------------------------- start
function lists() {
  // Every shortcut named on the page is read from the layouts file.
  const where = { right: 'Right edge', left: 'Left edge', top: 'Top edge', bottom: 'Bottom edge' };
  for (const ol of $$('[data-moves]')) { const id = ol.dataset.moves, L = apps[BEATS.find(b => b.id === id).app].profile; ol.replaceChildren(...JSON.parse(ol.dataset.list).map(([area, dir, say], i) => { const c = area === 'click' ? L.click : area === 'centre' ? L.centre[dir] : L.edges[area][dir]; const li = document.createElement('li'), b = document.createElement('button'); b.type = 'button'; b.dataset.move = i; b.innerHTML = `${icon(c.icon, 22)}<span><strong></strong><small></small></span>`; $('strong', b).textContent = say ?? c.label; $('small', b).textContent = area === 'click' ? 'Click' : area === 'centre' ? `Middle, ${dir}` : where[area]; if (c.keys) { const k = document.createElement('kbd'); k.textContent = area !== 'click' && area !== 'centre' && L.edges[area].minus?.keys ? `${L.edges[area].minus.keys}  ${L.edges[area].plus.keys}` : c.keys; b.append(k); } b.addEventListener('click', () => { user = 0; play(id, i); }); li.append(b); return li; })); }
}
async function start() {
  const flat = why => { document.documentElement.classList.add('flat'); console.info('Showing the still version:', why); };
  try {
    const layouts = await loadLayouts(); apps = makeApps(layouts); Object.assign(apps.agents, { prompts: PROMPTS, files: FILES }); lists();
    const probe = document.createElement('canvas').getContext('webgl2'); if (!probe || query.has('flat')) return flat('no WebGL 2'); await document.fonts.load('500 20px "Swaypad Sans"').catch(() => {});
    world = new World(canvas, { small, still }); world.agent = apps.agents; await world.load(''); world.fillMemory((await (await fetch('data/memory.json')).json()).apps);
    const draw = world.drawCards.bind(world), tick = world.render.bind(world); world.render = (...a) => { draw(apps.agents, { wrap }); tick(...a); };
    measure(); seen = true; t = exact; enter(BEATS.findLast(b => t >= b.from) ?? BEATS[0]); document.documentElement.classList.add('live'); requestAnimationFrame(frame);
    if (location.hash) { const b = BEATS.find(b => `#${b.id}` === location.hash); if (b) goTo(b.id); }
    Object.assign(window, query.has('debug') ? { world, apps, g, BEATS, goTo, WIDE, TALL } : {});
  } catch (e) { console.error(e); flat(e.message); }
}
let iw = innerWidth; addEventListener('resize', () => { if (innerWidth === iw && small) return; iw = innerWidth; measure(); });
document.addEventListener('click', e => { const a = e.target.closest('a[href^="#"]'); if (a && goTo(a.hash.slice(1))) { e.preventDefault(); history.replaceState(null, '', a.hash); } });
document.addEventListener('focusin', e => { const p = e.target.closest('[data-beat]'); if (p && p.dataset.beat !== beat?.id && e.target.matches(':focus-visible')) goTo(p.dataset.beat); });
document.addEventListener('visibilitychange', () => { if (document.hidden) { stopScript(); g.release(); } else if (beat && seen) play(beat.id); });
meter.addEventListener('pointerdown', e => { meter.setPointerCapture(e.pointerId); const to = e => { const r = meter.getBoundingClientRect(); scrollTo({ top: film.offsetTop + clamp((e.clientY - r.top) / r.height) * span() }); }; to(e); meter.onpointermove = to; meter.onpointerup = meter.onpointercancel = () => { meter.onpointermove = null; }; });
start();
