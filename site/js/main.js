// The conductor. Scroll position decides where the camera is; the finger, real or shown, decides what the laptop does.
import * as T from '../vendor/three.js';
import { Windows } from './windows.js';
import { World, REST, mixStage } from './world.js';
import { TOOLS } from './inside.js';
import { Ring } from './props.js';
import { Eight, Loupe } from './eight.js';
import { opening, LENGTH, WORDS, NAME } from './intro.js';
import { STAR } from './star.js';
import { Pace } from './pace.js';
import { Gesture } from './gesture.js';
import { QUIET, since, unattended, onWake } from './rest.js';
import { loadLayouts } from './layouts.js';
import { makeApps, PROMPTS, FILES, LOGIC, wrap } from './screens.js';
import { reading } from './pad.js';
import { icon } from './icons.js';

const $ = (s, r = document) => r.querySelector(s), $$ = (s, r = document) => [...r.querySelectorAll(s)];
const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v)), lerp = (a, b, t) => a + (b - a) * t, seg = (t, a, b) => clamp((t - a) / (b - a)), smooth = x => x * x * x * (x * (x * 6 - 15) + 10);
const touch = matchMedia('(pointer: coarse)').matches, still = matchMedia('(prefers-reduced-motion: reduce)').matches, small = innerWidth < 820 || matchMedia('(pointer: coarse)').matches && innerWidth < 1000, portrait = () => stage.clientWidth / stage.clientHeight < .95, query = new URLSearchParams(location.search);

// ---------------------------------------------------------------- the camera's stops
// pos, look, fov, shift (how far to push the picture across the frame, so words have room)
const S = (pos, look, fov, shift = [0, 0], sway = 1.6, more) => ({ pos, look, fov, shift, sway, ...more });
const L = [.9, 0, 0, 0], R = [0, .9, 0, 0];   // where the shade behind the words is
const WIDE = {
  hero: S([-23, 30, 49], [0, 5.4, -3], 30, [.21, -.05], 2.6, { scrim: [.35, 0, .82, 0] }), hold: S([1.8, 9.2, 14.6], [7.1, 2.7, .9], 28, [-.24, -.01], .7, { scrim: [0, 1.15, 0, 0] }), windows: S([-38, 25, 47], [1.5, 9.6, -3], 31, [.232, .02], 1.8, { scrim: L }), volume: S([-12.7, 32, 50.5], [0, 6.2, -3.5], 31, [.235, .035], 1.8, { scrim: L }), tabs: S([12.7, 32.5, 50.5], [0, 6.2, -3.5], 31, [-.235, .035], 1.8, { scrim: R }),
  write: S([-7.8, 24.6, 54.5], [0, 8.2, -4.6], 31, [.225, .018], 1.6, { scrim: L }), t3: S([7.5, 29, 52.5], [0, 7.4, -4], 33.2, [-.222, .015], 1.6, { scrim: [0, .97, .4, 0] }), claude: S([-8.5, 28, 52.5], [0, 7.4, -4], 33.2, [.222, .015], 1.6, { scrim: L }), term: S([10.7, 30, 51.5], [0, 7.2, -4], 33.2, [-.218, .015], 1.6, { scrim: [0, .97, .4, 0] }), eight: S([-9, 27, 54], [0, 10.4, 0], 31, [.225, .015], 1.8, { scrim: L }),
  agents: S([0, 15, 60], [0, 9.4, -2], 32, [0, -.10], 2.2, { scrim: [0, 0, 1.1, 0] }), tools: S([0, 31, 35], [0, .4, -1.4], 33, [0, -.10], 1.6, { scrim: [0, 0, 1.05, 0] }), stack: S([-22, 24.5, 36.5], [0, 4.4, 6.6], 30, [.105, .04], 1.6, { scrim: [1.12, 0, 0, 0] }),
  inside: S([-4, 45, 28], [0, 0, .4], 34, [.225, .02], 1.4, { scrim: L }), ram: S([-4.6, 15.5, 11.5], [2.9, 8.0, -1.3], 30, [-.225, .0], .7, { scrim: [0, 1.05, 0, 0] }), memory: S([0, -61, 27], [0, -67.4, 0], 27, [0, .13], 1.2, { scrim: [0, 0, .75, .5] }), all: S([0, -57, 61], [0, -67.4, 0], 27, [0, .10], 1.6, { scrim: [0, 0, 1, .5] }),
  layouts: S([0, 16, 56], [0, 12.2, 4], 30, [-.19, .055], 1.4, { scrim: [0, .55, .9, .7] }), ask: S([-9, 25, 52], [0, 7.4, -4], 31, [.225, .02], 1.6, { scrim: L }), menu: S([9, 26, 52], [0, 7.2, -4], 31, [-.225, .02], 1.6, { scrim: R }),
  privacy: S([0, 17, 98], [0, 9.6, 0], 33, [.215, .02], 2, { scrim: L }), stop: S([-17, 20, 15.5], [-7.2, 1, -3.2], 31, [-.215, .0], .8, { scrim: R }), download: S([-5, 24, 72], [1.6, 9.6, 0], 31, [.215, .02], 2.4, { scrim: L }), end: S([0, 40, -44], [0, 3, -2], 32, [0, .06], 1.8, { scrim: [0, 0, 1, 0] }),
};
const T_ = [0, 0, 0, .9], TALL = {
  hero: S([-18, 62, 78], [0, 5, -3], 33, [.02, .235], 1, { scrim: T_ }), hold: S([2, 12, 25], [7.1, 2.2, .9], 32, [0, .19], .4, { scrim: [0, 0, 0, 1.16] }), windows: S([-27, 50, 104], [0, 7, -2], 32, [0, .235], .8, { scrim: T_ }), volume: S([-9, 62, 80], [0, 5, -3], 32, [0, .235], .8, { scrim: T_ }), tabs: S([9, 62, 80], [0, 5, -3], 32, [0, .24], .8, { scrim: T_ }),
  write: S([-4, 44, 92], [0, 7, -3], 32, [0, .25], .8, { scrim: T_ }), eight: S([-4, 46, 92], [0, 9, 0], 32, [0, .22], .8, { scrim: T_ }), t3: S([-5, 54, 97], [0, 5, -3], 32, [0, .345], .8, { scrim: T_ }), claude: S([5, 54, 97], [0, 5, -3], 32, [0, .36], .8, { scrim: T_ }), term: S([-5, 55, 97], [0, 5, -3], 32, [0, .36], .8, { scrim: T_ }),
  agents: S([0, 34, 100], [0, 9, -2], 32, [0, .22], .8, { scrim: T_ }), tools: S([0, 62, 66], [0, 0, 0], 33, [0, .21], .6, { scrim: [0, 0, 0, 1.08] }), stack: S([-30, 44, 64], [0, 3, 6.6], 32, [-.06, .20], .8, { scrim: T_ }),
  inside: S([-4, 104, 62], [0, 0, 0], 32, [0, .15], .6, { scrim: T_ }), ram: S([-4, 20, 17], [2.9, 7.6, -1.3], 32, [0, .19], .4, { scrim: T_ }), memory: S([0, -58, 52], [0, -67.4, 0], 30, [0, .14], .6, { scrim: T_ }), all: S([0, -62, 84], [0, -76.6, 0], 30, [0, .135], .6, { scrim: [0, 0, .5, .9] }),
  layouts: S([0, 16, 76], [0, 12, 4], 30, [0, -.03], .6, { scrim: [0, 0, .8, .8] }), ask: S([-5, 58, 94], [0, 5, -3], 32, [0, .30], .8, { scrim: T_ }), menu: S([5, 56, 84], [0, 5, -3], 32, [0, .24], .8, { scrim: T_ }),
  privacy: S([0, 30, 150], [0, 10, 0], 32, [0, .19], .8, { scrim: T_ }), stop: S([-12, 32, 24], [-7.2, 1, -3.0], 33, [0, .20], .4, { scrim: T_ }), download: S([0, 26, 118], [0, 11, 0], 32, [0, .30], 1, { scrim: [0, 0, 0, 1.22] }), end: S([0, 86, -107], [0, 4, -2], 32, [0, .02], .6, { scrim: [0, 0, .8, 0] }),
};

// ---------------------------------------------------------------- the film
// `out` says how a scene hands over to the next: fly there, dive into a face where the next one is waiting, or pull back to find this one was a picture hanging in the next.
const BEATS = [
  { id: 'hero', len: 1.25, out: ['fly', .6], app: 'system', pal: 'violet' }, { id: 'hold', len: 1.7, out: ['dive', .85, 'key'], app: 'system', pal: 'plum' }, { id: 'volume', len: 1.35, out: ['fly', .5], app: 'system', pal: 'violet' }, { id: 'windows', len: 2.2, out: ['dive', .9, 'win'], app: 'room', pal: 'magenta' }, { id: 'tabs', len: 1.9, out: ['dive', .85, 'screen'], app: 'safari', pal: 'plum' },
  { id: 'write', len: 2.1, out: ['dive', .85, 'screen'], app: 'writing', pal: 'indigo' }, { id: 't3', len: 2.0, out: ['dive', .85, 'screen'], app: 't3code', pal: 'magenta' }, { id: 'claude', len: 2.0, out: ['dive', .85, 'screen'], app: 'claude-code-terminal', pal: 'coral' }, { id: 'term', len: 2.0, out: ['pull', .9, 'screen'], app: 'terminal', pal: 'plum' }, { id: 'eight', len: 2.4, out: ['fly', .8], app: 'eight', pal: 'violet' },
  { id: 'agents', len: 2.2, out: ['dive', .85, 'pad'], app: 'agents', pal: 'coral' }, { id: 'tools', len: 2.0, out: ['pull', .85, 'pad'], app: 'terminal', pal: 'magenta' }, { id: 'stack', len: 1.8, out: ['fly', .9], app: 'terminal', pal: 'indigo' },
  { id: 'inside', len: 1.6, out: ['fly', .7], app: 'terminal', pal: 'plum' }, { id: 'ram', len: 1.7, out: ['dive', .9, 'die'], app: 'terminal', pal: 'violet' }, { id: 'memory', len: 2.9, out: ['pull', 1.0, 'screen'], app: 'terminal', pal: 'night' },
  { id: 'layouts', len: 2.5, out: ['fly', .8], app: 'system', pal: 'violet' }, { id: 'ask', len: 2.0, out: ['fly', .55], app: 'ask', pal: 'magenta' }, { id: 'menu', len: 2.0, out: ['fly', .8], app: 'menu', pal: 'indigo' },
  { id: 'privacy', len: 1.6, out: ['fly', .8], app: 'terminal', pal: 'violet' }, { id: 'stop', len: 1.7, out: ['fly', .8], app: 'terminal', pal: 'coral' }, { id: 'download', len: 1.7, out: ['fly', .9], app: 'system', pal: 'violet' }, { id: 'end', len: .5, app: 'system', pal: 'violet' },
];
let run = 0; for (const b of BEATS) { b.from = run; b.stay = b.len - (b.out?.[1] ?? 0); run += b.len; } const total = run, last_ = BEATS.at(-1);
/** What each scene looks like, u viewport heights after it began. Before 0 it is on its way in. */
const SCENES = {
  windows: (u, b) => ({ win: Math.max(.002, seg(u, -.22, .42)), pick: seg(u, b.stay - .22, b.stay + b.out[1] * .42) }),
  write: u => ({ loupe: seg(u, -.10, .40) }), eight: u => ({ eight: seg(u, -.12, .62) }), hold: () => ({ key: 1 }), agents: u => ({ cards: seg(u, -.42, .34) }), tools: u => ({ laptop: 0, hub: Math.max(.002, seg(u, -.12, .62)) }), stack: u => ({ stack: smooth(seg(u, -.1, .4)) }), inside: u => ({ lift: 1, cells: seg(u, -.12, .5) }), ram: u => ({ lift: 1, cells: 1, live: 1.5, ram: seg(u, -.45, .6) }),
  memory: (u, b) => { const p = Math.max(.0001, still ? 1 : seg(u, -.1, b.stay - .1) * .96), P = poses(); return { laptop: 0, pour: p, pose: p > .42 ? mixStage({ ...REST, pal: ['night'], pose: P.memory }, { ...REST, pal: ['night'], pose: P.all }, smooth(seg(p, .42, .72))).pose : P.memory }; },
  layouts: u => ({ ring: seg(u, -.18, .55), sink: smooth(seg(u, -.12, .45)) * (portrait() ? 62 : 34) }), ask: u => ({ fly: seg(u, .08, .72), hold: smooth(seg(u, .66, .8)) }), menu: u => ({ strip: seg(u, .08, .66), hold: smooth(seg(u, .6, .74)) }), privacy: () => ({ dome: 1 }), stop: u => ({ dark: smooth(seg(u, .44, .6)) }), download: () => ({ mark: 1, markAt: portrait() ? [0, 13, 6] : [11, 18.6, 2] }), end: () => ({ mark: 1, land: 1, lid: 0, markAt: portrait() ? [0, 13, 6] : [11, 18.6, 2] }),
};
const scene = (b, t) => ({ ...REST, app: apps[b.app], pal: [b.pal], pose: poses()[b.id], ...SCENES[b.id]?.(t - b.from, b), spin: t * .13, drift: -t * .028 });
const steady = x => x < .5 ? 2 * x * x : 1 - (2 - 2 * x) ** 2 / 2;
/** The picture for a moment on the timeline. */
function view(t) {
  const i = Math.max(0, BEATS.findLastIndex(b => t >= b.from - 1e-4)), b = BEATS[i], n = BEATS[i + 1], x = b.out ? clamp((t - b.from - b.stay) / b.out[1]) : 0; if (!x || !n) return { b, x: 0, a: scene(b, t) };
  if (still) return x < .5 ? { b, x: 0, a: scene(b, b.from + b.stay) } : { b: n, x: 0, a: scene(n, Math.max(t, n.from + Math.min(.6, n.stay * .5))) };
  const [kind, , gate] = b.out, A = scene(b, t), N = scene(n, t); if (kind === 'fly') return { b, n, x, a: mixStage(A, N, smooth(x)), pane: b.id === 'ask' && !still ? seg(x, .05, .95) : 0 };
  const e = steady(x), near = kind === 'dive' ? e : 1 - e, inner = kind === 'dive' ? N : A, outer = kind === 'dive' ? A : N; inner.pose = { ...inner.pose, dolly: 1 + .55 * (1 - near) };
  return { b, n, x, a: outer, b_: inner, gate, e: near, open: smooth(seg(near, 0, .42)), k: smooth(seg(near, .62, 1)) };
}

// Where a finger starts, and how far it goes, as shares of the pad.
const up = (x, d, ms = 1100) => ({ at: [x, .5 + d / 2], by: [0, -d], ms }), along = (y, d, ms = 1200) => ({ at: [.5 - d / 2, y], by: [d, 0], ms }), mid = (dx, dy, ms = 620) => ({ at: [.5 - dx * .5, .5 - dy * .5], by: [dx, dy], ms });
const DEMOS = {
  hero: [{ ...up(.93, .2, 1500), back: .6 }, along(.08, .3)], hold: [{ press: true, ms: 2600 }], volume: [{ ...up(.93, .24, 1700), back: .85 }],
  windows: [mid(-.42, 0, 760), mid(.42, 0, 760), mid(0, -.42, 760)],
  tabs: [along(.08, .22, 1100), along(.08, -.22, 1100), { ...mid(-.3, 0, 700), cancel: true }],
  write: [{ at: [.3, .42], by: [.34, 0], ms: 1700 }, { at: [.62, .3], by: [-.18, .42], ms: 1700 }, along(.08, .36, 1500), along(.92, .36, 1500)], eight: [3, 6, 1, 5].map(i => ({ at: [.5, .5], by: [Math.sin(i * Math.PI / 4) * .26, -Math.cos(i * Math.PI / 4) * .42], ms: 700 })),
  t3: [along(.08, .20, 1200), mid(.3, 0), mid(0, .42), { tap: true }], claude: [mid(0, -.42), along(.92, -.24, 1300), { tap: true }, { ...mid(0, .42), cancel: true }], term: [{ ...along(.08, .1, 700), back: 1 }, { ...mid(0, -.42), twice: true }, up(.07, .44, 1300), { tap: true }],
  agents: [{ ...along(.08, .19, 1300) }, along(.92, .24, 1300), { ...up(.07, .34, 1200), click: true }, { tap: true }], stack: [{ at: [.3, .6], by: [.4, -.3], ms: 2400 }], ask: [along(.08, .26, 1200), mid(0, -.42), { tap: true }], menu: [along(.08, .24, 1200), { ...up(.93, .2, 1300), back: .8 }, along(.08, .24, 1200)],
};

// ---------------------------------------------------------------- state
const g = new Gesture(); let chosen = 4, apps, world, beat = null, playing = null, t = 0, seen = false, user = 0, visible = true;
const film = $('#film'), stage = $('.stage'), canvas = $('#world'), padEl = $('#pad'), readout = $('#readout'), meter = $('#meter'), chapters = $$('#chapters a'), panels = Object.fromEntries($$('[data-beat]').map(e => [e.dataset.beat, e]));

// The width the page is laid out at. innerWidth can lie on a phone while something wide is still loading.
const wide = () => document.documentElement.clientWidth || innerWidth;
/** The stage is the window as it is with a phone's bars showing. The canvas may reach past it, behind them. */
function measure() { const a = canvas.getBoundingClientRect(), b = stage.getBoundingClientRect(); world?.resize(a.width, a.height, b.top - a.top, b.height); fit(); for (const el of Object.values(panels)) el._w = undefined; place(true); }
const span = () => film.offsetHeight - stage.clientHeight;
const aimOf = (id, p = .62) => { const b = BEATS.find(b => b.id === id); return b && (id === 'hero' ? 0 : b.from + b.stay * p); };
/** Goes to a scene. Near ones are flown to. Far ones cut through a flash of light, because rushing past ten scenes helps nobody. */
const goTo = id => {
  const to = aimOf(id); if (to == null || !world) return false; const top = film.offsetTop + to / total * span(), far = Math.abs(to - t) > 3.4; if (!far || still) { scrollTo({ top, behavior: still ? 'auto' : 'smooth' }); return true; }
  jump = { to, from: performance.now(), done: false, top }; return true;
}; let jump = null;

// ---------------------------------------------------------------- rest
// With nobody there, the showing finger finishes its move, the light slows, and nothing more is drawn until someone is back.
const SLOW = 900; let raf = 0, busy = 0;
onWake(e => { if (raf || !seen) return; if (/scroll|wheel|move/.test(e.type)) playing = null; raf = requestAnimationFrame(now => { last = now; frame(now); }); });

// ---------------------------------------------------------------- the finger that shows how
let script;
function stopScript() { clearTimeout(rest.t); if (!script) return; script.abort(); script = null; g.cancel(); }
async function play(id, only) {
  stopScript(); playing = id; if (!world?.ready || document.hidden) return; const app = apps[beat.app], moves = DEMOS[id] ?? []; if (!moves.length) return; const { signal } = script = new AbortController();
  const wait = ms => new Promise((ok, no) => { const i = setTimeout(ok, ms); signal.addEventListener('abort', () => { clearTimeout(i); no(signal.reason); }, { once: true }); });
  const glide = (dx, dy, ms) => new Promise((ok, no) => { const t0 = performance.now(); let a = 0; const step = now => { if (signal.aborted) return no(signal.reason); const p = Math.min(1, (now - t0) / ms), e = p < .5 ? 4 * p ** 3 : 1 - (-2 * p + 2) ** 3 / 2; g.move(dx * (e - a), dy * (e - a)); a = e; p < 1 ? requestAnimationFrame(step) : ok(); }; requestAnimationFrame(step); });
  const mark = i => $$('[data-move]', panels[id]).forEach(e => { const on = +e.dataset.move === i; e.toggleAttribute('data-on', on); if (on) e.style.setProperty('--ms', `${(moves[i].ms ?? 500) + 1500}ms`); });
  try {
    await wait(only == null ? 650 : 120); app.back(); app.set('volume', .42);
    for (let round = 0; ; round++) {
      if (only == null) app.set('volume', .42);
      for (let i = only ?? 0; i < moves.length; i++) {
        const m = moves[i]; mark(i); g.hold(); await wait(m.press ? m.ms : 380);
        if (m.press) { g.release(); await wait(900); continue; }
        if (m.tap) { g.touch(.5, .5); await wait(260); g.click(); await wait(1500); }
        else for (let k = m.twice ? 2 : 1; k--;) {
          g.touch(...m.at); await wait(200); await glide(...m.by, still ? 1 : m.ms); await wait(m.click ? 1100 : 420); if (m.click) { g.click(); await wait(1300); }
          if (m.cancel) { await wait(500); await glide(-m.by[0], -m.by[1], 620); await wait(350); } else if (m.back) { await wait(300); await glide(-m.by[0] * m.back, -m.by[1] * m.back, m.ms); await wait(420); }
          g.lift(); await wait(k ? 520 : 900);
        }
        g.release(); await wait(only == null ? 520 : 900); if (only != null || unattended()) break;
      }
      if (only != null) { await wait(700); only = null; }
      if (still || unattended()) break; app.back(); await wait(900);
    }
    script = null; if (!still) mark(-1);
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
addEventListener('pointermove', e => { world?.pointer.set(e.clientX / innerWidth, 1 - e.clientY / innerHeight); if (world) { world.mouse = [e.clientX, e.clientY]; world.aimX = e.clientX / innerWidth - .5; world.aimY = .5 - e.clientY / innerHeight; } if (option) { const x = e.clientX / innerWidth, y = e.clientY / innerHeight; g.touching ? g.move(x - lx, y - ly) : g.touch(x, y); [lx, ly] = [x, y]; } }, { passive: true });
addEventListener('pointerdown', () => option && g.click()); const letGo = () => { if (option) { option = false; document.documentElement.toggleAttribute('data-option', false); g.release(); rest(); } }; addEventListener('keyup', e => e.key === 'Alt' && letGo()); addEventListener('blur', letGo);
const arrows = { ArrowUp: [0, -1], ArrowDown: [0, 1], ArrowLeft: [-1, 0], ArrowRight: [1, 0] };
padEl.addEventListener('keydown', e => {
  if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); takeOver(); if (!g.touching) g.touch(.5, .5); g.click(); return; } const a = arrows[e.key]; if (!a) return; e.preventDefault(); takeOver();
  if (e.shiftKey) { const area = a[0] ? [.5, .08] : [.93, .5]; if (!g.touching || g.area === 'centre') g.touch(...area); g.move(a[0] * .087, a[1] * .045); } else { g.touch(.5, .5); g.move(a[0] * .2, a[1] * .33); }
});
padEl.addEventListener('keyup', e => { if (arrows[e.key] && !e.shiftKey || e.key === 'Shift' || e.key === 'Enter') { g.release(); rest(); } });

let lastRead = '', tapped = '';
g.onchange = s => {
  if (!world) return; if (s.phase === 'stepped' || s.phase === 'done') { const id = `${s.phase}${s.steps}${s.control?.label}`; if (id !== tapped && s.control) { if (s.control.keys) world.tap(s.control.keys); world.sparks.fire(s.x, s.y, s.control.when === 'confirm' || s.phase === 'done' && beat?.id === 'claude'); } tapped = id; } else tapped = ''; if (option) document.documentElement.dataset.area = s.area; world.holdTo = s.held ? 1 : 0; const r = s.held && s.axis ? reading(s) : null, name = { left: 'Left edge', right: 'Right edge', top: 'Top edge', bottom: 'Bottom edge', centre: s.app?.wheel ? 'The Ring' : 'Middle' }[s.area];
  const line = !s.held ? (touch ? 'Slide on the trackpad' : 'Hold ⌥ Option and move, or press the trackpad') : r ? `${name}: ${s.control?.value ? `${s.control.label} ${r.title}` : r.title}` : 'Holding'; if (line !== lastRead) { readout.textContent = lastRead = line; }
};

// ---------------------------------------------------------------- scroll
function enter(b) {
  const from = beat; beat = b; stopScript(); playing = null; g.release(); const app = apps[b.app]; if (g.app !== app) g.use(app); if (b.id === 'agents') app.under = apps.t3code; world.show(app, from?.out?.[0] !== 'fly' && b.app !== from?.app); world.shiftTo = b.id === 'agents' ? 1 : 0; g.onchange(g); if (from && from.app !== b.app) apps[from.app].back();
  chapters.forEach(a => a.toggleAttribute('aria-current', a.dataset.for.split(' ').includes(b.id))); const now = chapters.find(a => a.hasAttribute('aria-current')); if (now) { const p = now.parentElement; p.style.setProperty('--x', `${now.offsetLeft}px`); p.style.setProperty('--w', `${now.offsetWidth}px`); } document.documentElement.toggleAttribute('data-past', !now); document.documentElement.dataset.scene = b.id;
  if (b.id === 'stop' || b.id === 'eight') chord = 0; dispatchEvent(new CustomEvent('layouts', { detail: b.id === 'layouts' }));
}
let exact = 0, moved = 0; function place(cut) { const v = clamp((scrollY - film.offsetTop) / span()) * total; if (Math.abs(v - exact) > 1e-4) moved = performance.now(); exact = v; if (cut) t = v; }
for (const p of Object.values(WIDE)) p.shift = [p.shift[0], p.shift[1] + .028];
/** The stops, fitted to the canvas. Where the canvas runs on behind a phone's bars, the picture grows and what you look at stays where it was. */
let fitted; const poses = () => fitted ?? (portrait() ? TALL : WIDE);
/** A phone on its side. */
const short = () => !portrait() && stage.clientHeight < 480;
function fit() { if (!world) return; const wide_ = (p, k) => k === 'memory' || k === 'all' ? below(p, k, [1440, 900], { [k]: 255 }, { [k]: 745 }) : k === 'layouts' && short() ? below({ ...p, shift: [-.4, p.shift[1]] }, k, [1440, 900], { layouts: 255 }, { layouts: 640 }) : beside(p, k); fitted = Object.fromEntries(Object.entries(portrait() ? TALL : WIDE).map(([k, p]) => [k, bleed((portrait() ? below : wide_)(p, k))])); world.spread = clamp(world.w / PAGE[0] / (fitted.all.by ?? 1), 1, 1.7); }
/** On a wide screen the laptop sits next to the words. This keeps all of it in the space between them, the bar on top and the edges, whatever the window's shape. */
const CORNERS = [-15.7, 15.7].flatMap(x => [[x, 0, 11.2], [x, 1.2, 11.2], [x, 0, -11.2], [x, 21.9, -19.2]]), LAPTOPS = ['hero', 'volume', 'windows', 'tabs', 'write', 't3', 'claude', 'term', 'eight', 'agents', 'ask', 'menu', 'download'];
function beside(p, k) {
  if (short() && k === 'tools') return { ...p, fov: 42, shift: [.22, .04], scrim: [.9, 0, 0, 0] }; if (!LAPTOPS.includes(k)) return p; const { w, view } = world, eye = new T.Vector3(...p.pos), z = eye.clone().sub(new T.Vector3(...p.look)).normalize(), x = new T.Vector3(0, 1, 0).cross(z).normalize(), y = z.clone().cross(x), f = view / 2 / Math.tan(p.fov * Math.PI / 360);
  const seen_ = (k === 'download' ? [...CORNERS, [21, 25, -8]] : CORNERS).map(c => { const d = new T.Vector3(...c).sub(eye), q = f / -d.dot(z); return [d.dot(x) * q, -d.dot(y) * q]; }), [x0, x1, y0, y1] = [0, 1].flatMap(i => [Math.min(...seen_.map(c => c[i])), Math.max(...seen_.map(c => c[i]))]);
  const box = stage.getBoundingClientRect(), words = [...panels[k].children].filter(c => c.offsetHeight).map(c => c.getBoundingClientRect()), low = k === 'agents' && !short(), right = p.shift[0] > 0 || k === 'agents', edge = view * .025;
  const L = low ? edge : k === 'hero' && !short() ? w * .36 : right ? Math.max(...words.map(r => r.right)) - box.left + edge * 1.4 : edge, R = low || right ? w - edge * 1.4 : Math.min(...words.map(r => r.left)) - box.left - edge * 1.4, top = bar.getBoundingClientRect().bottom - box.top + edge * .8, end = low ? Math.min(...words.map(r => r.top)) - box.top + edge : view - edge;
  const s = Math.min((R - L) / (x1 - x0), (end - top) / (y1 - y0), 1.1), into = (at, a, b, lo, hi) => clamp(at, lo - a * s, Math.max(lo - a * s, hi - b * s));
  return { ...p, scrim: short() ? right ? [.9, 0, 0, 0] : [0, .9, 0, 0] : p.scrim, fov: Math.atan(Math.tan(p.fov * Math.PI / 360) / s) * 360 / Math.PI, shift: [into(w * (.5 + p.shift[0]), x0, x1, L, R) / w - .5, into(view * (.5 + p.shift[1]), y0, y1, top, end) / view - .5] };
}
/** The upright stops were composed on a 390 by 844 screen, with the words ending at these heights. Wherever they end on this screen, the picture is scaled to the room that is left. */
const PAGE = [390, 844], ENDS = { hero: 312, hold: 277, volume: 250, windows: 250, tabs: 250, write: 319, t3: 416, claude: 442, term: 416, eight: 303, agents: 368, tools: 341, stack: 277, inside: 250, ram: 250, memory: 213, all: 240, ask: 346, menu: 250, privacy: 372, stop: 261, download: 478, layouts: 240 }, CLOSE = ['hold', 'stack', 'ram', 'stop', 'layouts'], LOW = { t3: 900, claude: 912, term: 900 };
function below(p, k, [W, H] = PAGE, ends = ENDS, lows = { ...LOW, layouts: 529 }) {
  const panel = panels[k === 'all' ? 'memory' : k];
  const { w, view } = world, was = ends[k] ?? 0, at = (el, side) => el.getBoundingClientRect()[side] - stage.getBoundingClientRect().top, list = k === 'layouts' && $(short() ? '#picker' : '.scroll', panel);
  const now = list ? at($('.head', panel), 'bottom') : was ? Math.max(...[...panel.children].filter(c => c.offsetHeight && getComputedStyle(c).position !== 'absolute').map(c => at(c, 'bottom'))) : 0;
  const tall = (lows[k] ?? H) - was, room = (list ? at(list, 'top') : view) - now, s = Math.min(w / (was && !CLOSE.includes(k) ? W * 1.06 : W), room / tall), y = now + (room - tall * s) / 2 + (H * (.5 + p.shift[1]) - was) * s;
  return { ...p, by: s, fov: Math.atan(Math.tan(p.fov * Math.PI / 360) * view / (H * s)) * 360 / Math.PI, shift: [p.shift[0] * W * s / w, y / view - .5], scrim: p.scrim && was ? [...p.scrim.slice(0, 3), CLOSE.includes(k) ? p.scrim[3] : p.scrim[3] > 1 ? p.scrim[3] + clamp(now / view - was / H, 0, .3) : p.scrim[3] * (now / view) / (was / H)] : p.scrim };
}
const bleed = p => { const { h, top, view } = world; return view === h ? p : { ...p, fov: Math.atan(Math.tan(p.fov * Math.PI / 360) * h / view) * 360 / Math.PI, shift: [p.shift[0], (p.shift[1] * view + top + view / 2 - h / 2) / h] }; };
/** A scene change is never left half done: when scrolling stops inside one, it settles on the nearer side. */
let frozen = false; function rest_(now) { if (still || frozen || now - moved < 170) return exact; const b = BEATS.findLast(b => exact >= b.from - 1e-4) ?? BEATS[0], x = b.out ? (exact - b.from - b.stay) / b.out[1] : 0; return x <= 0 ? exact : x < .42 ? b.from + b.stay : b.from + b.len + .02; }
let last = 0, pace, calm = 1e9, chord = 0, intro = null, hurry = false, again = false;
const RAM_AT = BEATS.find(b => b.id === 'ram').from, READY = { eight: .5, write: .3, ask: .82, menu: .78 };
function frame(now) {
  raf = requestAnimationFrame(frame); const gap = now - last, dt = clamp(gap / 1000 || .016, 0, .034); last = now; if (!world?.ready || document.hidden) return;
  place(); let flash = 0; if (jump) { const k = (now - jump.from) / 1000; if (k > .34 && !jump.done) { jump.done = true; scrollTo({ top: jump.top, behavior: 'instant' }); place(true); if (jump.to === 0) { intro = 0; again = true; hurry = false; delete document.documentElement.dataset.open; } } flash = k < .34 ? smooth(k / .34) : 1 - smooth(clamp((k - .40) / .6)); if (k > 1.05) jump = null; }
  const goal = rest_(now), rate = goal === exact ? 7 : 3.4; t = still ? exact : t + (goal - t) * (1 - Math.exp(-dt * rate)); if (Math.abs(t - goal) < .0004) t = goal;
  const v = view(t), on = v.n && v.x > (v.b_ ? .8 : .6) ? v.n : v.b, u = t - on.from; if (on !== beat) enter(on);
  // The opening plays over the first scene. Scrolling, a click or a key hurries it along.
  if (intro != null) { intro += (frozen ? 0 : dt) * (t > .05 || hurry ? 3.5 : 1); if (intro >= WORDS) document.documentElement.dataset.open = ''; if (intro >= LENGTH || v.b_ || still) { intro = null; hurry = false; document.documentElement.dataset.open = ''; } else v.a = opening(v.a, intro, portrait(), bleed); }
  if (beat.id === 'stop') { const down = u > .26 && u < beat.stay + .3; if (down && !chord) { chord = 1; world.tap('stop'); world.down.forEach(d => { d.hold = 1e9; }); } if (!down && chord) { chord = 0; world.down.forEach(d => { d.hold = 0; }); } } else if (beat.id === 'eight') { const k = g.held ? 1 : 0; if (k !== chord) { chord = k; if (k) world.down = [{ k: world.info.keys.find(q => q.id === 'cmdR'), at: world.time, v: 0, hold: 1e9 }]; else world.down.forEach(d => { d.hold = 0; }); } } else if (chord) { chord = 0; world.down.forEach(d => { d.hold = 0; }); }
  if (seen && intro == null && playing !== beat.id && !script && id_ == null && !option && u > (READY[beat.id] ?? -.04) && u < beat.stay + .05 && (DEMOS[beat.id] ?? []).length) play(beat.id); if (script && u > beat.stay + .12 && beat.out) { stopScript(); g.release(); }
  world.lookX += ((world.aimX ?? 0) - world.lookX) * (still ? 0 : 1 - Math.exp(-dt * 4)); world.lookY += ((world.aimY ?? 0) - world.lookY) * (still ? 0 : 1 - Math.exp(-dt * 4)); world.canPlay = v.a.laptop && v.a.lift < .01 && v.a.lid > .9 && !v.a.ring && !(v.x > .1) && v.a.dark < .1 && !(v.a.dome > .2) && intro == null; document.documentElement.toggleAttribute('data-idle', !world.canPlay);
  if (world.ring) { world.ring.pos = portrait() ? [0, 13.4, 5] : [0, 12.6, 5]; if (t > RAM_AT) world.ring.paint(); }
  world.drawCards(apps.agents, { wrap }); world.final.material.uniforms.uFlash.value = flash; const m = world.mouse; world.near = m && world.canPlay && !touch ? world.keyAt(...m) : null; world.render(dt * clamp((Math.max(since() + QUIET, busy) + SLOW - now) / SLOW), now, apps[beat.app], g, { id: v.b_ ? v.b.id : '', a: v.a, b: v.b_, gate: v.gate, self: v.self, e: v.e ?? 0, open: v.open ?? 0, k: v.k ?? 0, pane: v.pane });
  words(t, dt); overlay(v); meter.style.setProperty('--p', (exact / total).toFixed(4));
  if (now > calm && !jump) { pace ??= new Pace(q => { world.quality = q; world.resize(world.w, world.h); }, small ? 4 : 2); pace.frame(gap, now - moved > 500); }
  if (intro != null || script || g.held || jump || t !== goal) busy = now;
  if (now > Math.max(since() + QUIET, busy) + SLOW) { cancelAnimationFrame(raf); raf = 0; }
}
/** Builds words out of small squares, left to right. `p` is how much of them is there. */
function squares(el, p, w) { if (el._p === p) return; el._p = p; const part = p > 0 && p < 1; el.toggleAttribute('data-mix', part); el.style.opacity = p > 0 ? 1 : 0; if (part) el.style.setProperty('--x', `${(p * (w + 900) - 576).toFixed(0)}px`); el.style.setProperty('--go', smooth(p).toFixed(3)); }
const steps = p => 1 - (1 - p) ** 1.6, word = $('.word'), bar = $('#top');
/** Scenes own their words. Arriving in one builds them, leaving takes them apart again, and only one set is ever being built. */
function words(t, dt) {
  const all = BEATS.map(b => [b, panels[b.id]]).filter(([, el]) => el); let busy = all.some(([b, el]) => (el._k ?? 0) > .3 && !inside(b, t));
  for (const [b, el] of all) { const on = inside(b, t), k = el._k ?? 0; el._k = still ? +on : clamp(k + (on ? busy && !k ? 0 : dt / 1.05 : -dt / .42)); squares(el, steps(el._k), el._w ??= Math.max(el.offsetWidth, $('h1, h2', el)?.scrollWidth ?? 0)); el.toggleAttribute('data-away', el._k < .5); }
  bar._k = clamp((bar._k ?? 0) + (intro == null || intro > WORDS + .25 ? dt / .9 : -dt / .3)); squares(bar, still ? 1 : steps(bar._k), wide());
  const w = intro == null ? 0 : steps(seg(intro, NAME[0], NAME[1])) * (1 - seg(intro, NAME[2], NAME[3])); word.hidden = !w; squares(word, w, wide() * .8);
}
const inside = (b, t) => { const u = t - b.from; return b === BEATS[0] ? u < b.stay + .02 && (intro == null || !again || intro > WORDS) : u > (BEATS[BEATS.indexOf(b) - 1].out[0] === 'fly' ? -.12 : -.05) && (!b.out || u < b.stay + .02); };

// ---------------------------------------------------------------- real text and real controls laid over the picture
const q = {}, tags = $$('[data-tag]'), plate = $('.plate'); let boxTags, plugTags;
function overlay(v) {
  const w = world, a = v.a, i = w.info.pad, y = i.z + w.parts[0].y * a.stack, c = [[-.5, -.5], [.5, -.5], [.5, .5], [-.5, .5]].map(([a, b]) => { w.project(a * i.w, y, -i.y + b * i.d, q); return [q.x, q.y]; });
  if (w.canPlay) { const x0 = Math.min(...c.map(p => p[0])), x1 = Math.max(...c.map(p => p[0])), y0 = Math.min(...c.map(p => p[1])), y1 = Math.max(...c.map(p => p[1])); Object.assign(padEl.style, { display: '', left: `${x0}px`, top: `${y0}px`, width: `${x1 - x0}px`, height: `${y1 - y0}px`, clipPath: `polygon(${c.map(p => `${p[0] - x0}px ${p[1] - y0}px`).join(',')})` }); const h = $('#hint'); h.style.transform = `translate(${(c[2][0] + c[3][0]) / 2}px, ${Math.max(c[2][1], c[3][1]) + 14}px) translateX(-50%)`; } else padEl.style.display = 'none';
  const layers = { glass: 0, film: 1, sensor: 2, haptic: 4 }; for (const el of tags) { const k = layers[el.dataset.tag], part = w.parts[k]; w.project(portrait() ? -2 : 6.2, i.z + part.y * a.stack - .1, -i.y + (portrait() ? 4 : 1.5), q); el.style.transform = `translate(${q.x}px, ${q.y}px)`; el.style.opacity = a.lift > .02 ? 0 : clamp((a.stack - .75) * 4); }
  if (w.boxes) { boxTags ??= w.boxes.map(b => { const el = document.createElement('div'); el.className = `boxtag${b.ours ? ' ours' : ''}`; el.innerHTML = `<strong></strong><span></span>`; el.firstChild.textContent = `${b.app.mb} MB`; el.lastChild.textContent = b.app.name; $('#boxtags').append(el); return el; }); const on = a.pour > .001 && !v.b_; $('#boxtags').hidden = !on; if (on) w.boxes.forEach((b, n) => { w.project(b.g.position.x, -70 + b.g.position.y - .55, 2.2, q); boxTags[n].style.transform = `translate(${q.x}px, ${q.y}px) translateX(-50%)`; boxTags[n].style.opacity = b.g.visible ? b.show * seg(a.pour, .02, .08) : 0; }); }
  if (w.inside) { plugTags ??= w.inside.plugs.map((p, n) => { const el = document.createElement('p'); el.textContent = TOOLS[n][0]; $('#plugtags').append(el); return el; }); const on = a.hub > .3 && !v.b_; $('#plugtags').hidden = !on; if (on) w.inside.plugs.forEach((p, n) => { w.project(p.g.position.x + p.out.x * 1.5, p.g.position.y + 1.1, p.g.position.z + p.out.z * 1.5, q); q.x = clamp(q.x, 70, w.w - 70); const el = plugTags[n]; el.style.transform = `translate(${q.x}px, ${q.y}px) translate(-50%, -100%)`; el.style.opacity = (portrait() || short()) && w.inside.hubNow !== n ? 0 : seg(p.e, .85, 1); el.toggleAttribute('data-on', w.inside.hubNow === n); }); }
  // The pane in front is the layout browser's own canvas, so this puts the real control exactly over the picture of it.
  if (w.ring && beat.id === 'layouts') { const [x, y, z] = w.ring.pos; w.project(x - 8, y + 4.92, z, q); const x0 = q.x, y0 = q.y; w.project(x + 8, y - 4.92, z, q); Object.assign(plate.style, { left: `${x0}px`, top: `${y0}px`, width: `${q.x - x0}px`, height: `${q.y - y0}px`, visibility: a.ring > .95 && !v.x ? 'visible' : 'hidden' }); }
}

// ---------------------------------------------------------------- start
function lists() {
  // Every shortcut named on the page is read from the layouts file.
  const where = { right: 'Right edge', left: 'Left edge', top: 'Top edge', bottom: 'Bottom edge' };
  for (const ol of $$('[data-moves]')) { const id = ol.dataset.moves, L = apps[BEATS.find(b => b.id === id).app].profile; ol.replaceChildren(...JSON.parse(ol.dataset.list).map(([area, dir, say], i) => { const c = area === 'click' ? L.click : area === 'centre' ? L.centre[dir] : L.edges[area][dir]; const li = document.createElement('li'), b = document.createElement('button'); b.type = 'button'; b.dataset.move = i; b.innerHTML = `${icon(c.icon, 22)}<span><strong></strong><small></small></span>`; $('strong', b).textContent = say ?? c.label; $('small', b).textContent = area === 'click' ? 'Click' : area === 'centre' ? `Middle, ${dir}` : where[area]; if (c.keys) { const k = document.createElement('kbd'); k.textContent = area !== 'click' && area !== 'centre' && L.edges[area].minus?.keys ? `${L.edges[area].minus.keys}  ${L.edges[area].plus.keys}` : c.keys; b.append(k); } b.addEventListener('click', () => { user = 0; play(id, i); }); li.append(b); return li; })); }
}
/** Draws the opening and the first scene where nobody can see it, so every texture and shader is ready before it is needed. */
async function rehearse() {
  const { time } = world; for (const at of [1.1, 1.4, 2.1, 2.45, 2.9, 4.2, 5.2, LENGTH]) { const v = view(t); world.drawCards(apps.agents, { wrap }); world.render(0, 0, apps[BEATS[0].app], g, { ...v, id: '', b: null, a: opening(v.a, at, portrait(), bleed), e: 0, open: 0, k: 0 }); await 0; }
  for (const x of [world.labels, world.screenFor(apps.system)]) world.renderer.initTexture(x.t); world.time = time;
}
async function start() {
  const root = document.documentElement, sky = window.sky; if (!sky) return root.classList.add('flat');
  // The sky and the headline go up before any of the 3D world is set up.
  await new Promise(done => { requestAnimationFrame(() => setTimeout(done)); setTimeout(done, 400); });
  try {
    if (!document.createElement('canvas').getContext('webgl2')) return sky.flat('no WebGL 2');
    const layouts = loadLayouts(), memory = fetch('data/memory.json').then(r => r.json()), fonts = Promise.all(['500 20px "Funnel Sans"', '680 20px "Funnel Display"'].map(f => document.fonts.load(f))).catch(() => {}); let show = false;
    world = new World(canvas, { small, still }); await world.load('', [layouts, memory, fonts], () => { place(true); show = t < .1 && !still && !location.hash && !query.has('t') && !('slow' in root.dataset); if (show) sky.go(); });
    apps = makeApps(await layouts); Object.assign(apps.agents, { prompts: PROMPTS, files: FILES }); lists(); world.agent = apps.agents; world.fillMemory((await memory).apps); world.flyer.paint(LOGIC, 'Show Reader'); world.windows = new Windows(world, apps.room); world.eight = new Eight(world, apps.eight); world.loupe = new Loupe(world, apps.writing); world.ring = new Ring(world, await layouts, $('#layout')); world.ring.at = world.ring.to = chosen;
    measure(); await world.prepare(); const at = aimOf(location.hash.slice(1)); if (at != null) scrollTo({ top: film.offsetTop + at / total * span(), behavior: 'instant' }); place(true); if (show) await rehearse();
    // The star is on its way. Step in just before it lands, on the same clock as the sky that is already showing.
    if (show) { while (sky.clock().t < STAR[1] - .06) await new Promise(requestAnimationFrame); const c = sky.clock(); intro = Math.min(c.t, STAR[1]); world.time = c.time; } else { root.dataset.open = ''; if ('slow' in root.dataset) bar._k = 1; }
    if (inside(BEATS[0], t)) panels.hero._k = 1;   // the headline has been up since the first paint, so it stays
    world.final.material.uniforms.uFade.value = 1; seen = true; enter(BEATS.findLast(b => t >= b.from) ?? BEATS[0]); calm = performance.now() + 6000; requestAnimationFrame(now => { last = now; frame(now); root.dataset.ready = ''; sky.end(show ? 0 : 450); });
    Object.assign(window, query.has('debug') ? { intro_: v => { intro = v; }, world, apps, g, BEATS, goTo, WIDE, TALL, total, film_: film, hold_: v => { frozen = v; }, at_: () => t } : {});
    await world.loadInside('').catch(e => console.error('The inside of the laptop did not load', e)); await world.upload();
  } catch (e) { console.error(e); sky.flat(e.message); }
}
let iw = 0; addEventListener('resize', () => { if (wide() === iw && small) return; iw = wide(); measure(); });
document.addEventListener('click', e => { const a = e.target.closest('a[href^="#"]'); if (a && goTo(a.hash.slice(1))) { e.preventDefault(); history.replaceState(null, '', a.hash); } });
document.addEventListener('focusin', e => { const p = e.target.closest('[data-beat]'); if (p && p.dataset.beat !== beat?.id && e.target.matches(':focus-visible')) goTo(p.dataset.beat); });
document.addEventListener('visibilitychange', () => { if (document.hidden) { stopScript(); g.release(); } else if (beat && seen) play(beat.id); });
meter.addEventListener('pointerdown', e => { meter.setPointerCapture(e.pointerId); const to = e => { const r = meter.getBoundingClientRect(); scrollTo({ top: film.offsetTop + clamp((e.clientY - r.top) / r.height) * span() }); }; to(e); meter.onpointermove = to; meter.onpointerup = meter.onpointercancel = () => { meter.onpointermove = null; }; });
for (const on of ['pointerdown', 'keydown']) addEventListener(on, () => { hurry = intro != null && intro > .3; });
addEventListener('layout', e => { chosen = e.detail; if (world?.ring) world.ring.to = chosen; });
$('#layouts').addEventListener('click', e => { if (e.target.id !== 'layouts' || !world?.ring) return; const r = world.ray ??= new T.Raycaster(); r.setFromCamera({ x: e.clientX / innerWidth * 2 - 1, y: 1 - (e.clientY + world.top) / world.h * 2 }, world.camera); const i = world.ring.hit(r); if (i >= 0) dispatchEvent(new CustomEvent('layout:pick', { detail: i })); });
start();
