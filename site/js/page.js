// The layout browser. It works on its own, with or without the 3D around it.
import { drawPad } from './pad.js';
import { Gesture } from './gesture.js';
import { loadLayouts } from './layouts.js';
import { unattended, onWake } from './rest.js';
const $ = s => document.querySelector(s), canvas = $('#layout'), c = canvas.getContext('2d'), body = $('#controls'), picker = $('#picker'), g = new Gesture(), still = matchMedia('(prefers-reduced-motion: reduce)').matches;
const how = { step: 'As you slide', release: 'When you let go', confirm: 'After a click' }, places = { right: 'Right edge', left: 'Left edge', top: 'Top edge', bottom: 'Bottom edge' };
const values = { volume: .42, brightness: .8 }; let layout, light = [.8, .2], raf = 0;
function paint() {
  raf = 0; const w = canvas.width, h = canvas.height, aim = g.touching ? [g.x, g.y] : [.82, .1]; light = light.map((v, i) => v + (aim[i] - v) * (still ? 1 : .22)); if (!still && Math.hypot(aim[0] - light[0], aim[1] - light[1]) > .002) ask();
  let f = c.createLinearGradient(0, h, w, 0); f.addColorStop(0, '#26053a'); f.addColorStop(.5, '#4b0b6b'); f.addColorStop(1, '#7a2f93'); c.fillStyle = f; c.fillRect(0, 0, w, h); const [x, y] = [light[0] * w, light[1] * h]; f = c.createRadialGradient(x, y, 0, x, y, w * .62); f.addColorStop(0, 'rgba(226,190,255,.85)'); f.addColorStop(.22, 'rgba(193,105,206,.6)'); f.addColorStop(1, 'rgba(75,11,107,0)'); c.fillStyle = f; c.fillRect(0, 0, w, h);
  c.fillStyle = 'rgba(30,6,46,.30)'; c.fillRect(0, 0, w, h); drawPad(c, w, layout, g);
}
const ask = () => { raf ||= requestAnimationFrame(paint); }; g.onchange = ask;
const moves = [];
function row(move, ...cells) { const tr = document.createElement('tr'); cells.forEach((t, i) => { const e = document.createElement(i ? 'td' : 'th'); if (!i) e.scope = 'row'; if (i === 2 && t) { const k = document.createElement('kbd'); k.textContent = t; e.append(k); } else if (!i) { const b = document.createElement('button'); b.type = 'button'; b.textContent = t; b.setAttribute('aria-label', `Show ${t}: ${cells[1]}`); e.append(b); } else e.textContent = t; tr.append(e); }); const n = moves.push({ ...move, tr }) - 1; tr.addEventListener('click', () => play(n)); body.append(tr); }
// Where a finger starts and how far it goes, for each place on the pad.
const spot = { right: [.92, .5], left: [.08, .5], top: [.5, .09], bottom: [.5, .91] }, slide = (k, f) => ({ at: spot[k].map((v, i) => v - (i === (k === 'top' || k === 'bottom' ? 0 : 1) ? .22 * f * (i ? -1 : 1) : 0)), by: k === 'top' || k === 'bottom' ? [.44 * f, 0] : [0, -.44 * f] }), aim = { up: [0, -.36], down: [0, .36], left: [-.26, 0], right: [.26, 0] };
function show(l) {
  layout = l; g.use({ profile: l, value: k => values[k], set: (k, v) => { values[k] = v; }, run() {} }); body.replaceChildren(); moves.length = 0;
  for (const [k, name] of Object.entries(places)) { const e = l.edges[k]; if (!e) continue; if (e.value) row({ ...slide(k, .6), back: true }, name, e.label, '', how.step); else for (const [x, f] of [[e.minus, -1], [e.plus, 1]]) if (x) row(slide(k, f), name, x.label, x.keys, how[x.when]); }
  for (const [k, x] of Object.entries(l.centre)) if (x) row({ at: [.5, .5], by: aim[k], click: x.when === 'confirm' }, `Middle, ${k}`, x.label, x.keys, how[x.when]); if (l.click) row({ at: [.5, .5], tap: true }, 'Click', l.click.label, l.click.keys, 'Right away'); $('#layout-name').textContent = `${l.name} layout`; ask(); play();
}
let stop = null, seen = false;
/** Plays the layout, one row after another, until someone takes over. With `only`, plays that row and carries on. */
async function play(only) {
  stop?.abort(); g.cancel(); moves.forEach(m => m.tr.removeAttribute('data-on')); if (!seen || (still && only == null)) return; const { signal } = stop = new AbortController();
  const wait = ms => new Promise((ok, no) => { const t = setTimeout(ok, ms); signal.addEventListener('abort', () => { clearTimeout(t); no(); }, { once: true }); });
  const glide = (dx, dy, ms) => new Promise((ok, no) => { const t0 = performance.now(); let a = 0; const step = now => { if (signal.aborted) return no(); const p = Math.min(1, Math.max(0, now - t0) / ms), e = p < .5 ? 4 * p ** 3 : 1 - (2 - 2 * p) ** 3 / 2; g.move(dx * (e - a), dy * (e - a)); a = e; p < 1 ? requestAnimationFrame(step) : ok(); }; requestAnimationFrame(step); });
  try {
    if (only == null) await wait(900);
    for (let i = only ?? 0; ; i = (i + 1) % moves.length) {
      const m = moves[i]; m.tr.setAttribute('data-on', ''); g.touch(...m.at); await wait(260); if (m.tap) { g.click(); await wait(800); } else { await glide(...m.by, still ? 1 : 850); await wait(420); if (m.back) await glide(-m.by[0], -m.by[1], 850); if (m.click) { g.click(); await wait(700); } }
      g.lift(); await wait(620); g.release(); m.tr.removeAttribute('data-on'); if (still || unattended()) break; await wait(260);
    }
  } catch { moves.forEach(m => m.tr.removeAttribute('data-on')); }
}
let id = null, last; const at = e => { const r = canvas.getBoundingClientRect(); return [(e.clientX - r.left) / r.width, (e.clientY - r.top) / r.height]; };
canvas.addEventListener('pointerdown', e => { if (id !== null) return g.click(); stop?.abort(); g.cancel(); id = e.pointerId; canvas.setPointerCapture(id); last = at(e); g.touch(...last); }); canvas.addEventListener('pointermove', e => { if (e.pointerId !== id) return; const p = at(e); g.move(p[0] - last[0], p[1] - last[1]); last = p; });
for (const t of ['pointerup', 'pointercancel']) canvas.addEventListener(t, e => { if (e.pointerId === id) { id = null; if (!g.axis && g.area === 'centre') g.click(); g.lift(); const k = g.phase === 'done' ? 900 : 200; setTimeout(() => id === null && g.release(), k); } });
onWake((e, rested) => { if (rested && seen && layout && /scroll|wheel|move/.test(e.type)) play(); });
const wake = on => { if (seen === on) return; seen = on; if (layout) on ? play() : (stop?.abort(), g.cancel()); }, film = () => document.documentElement.classList.contains('live');
new IntersectionObserver(([e]) => film() || wake(e.isIntersecting), { threshold: .5 }).observe(canvas); addEventListener('layouts', e => wake(e.detail)); addEventListener('layout:pick', e => { const r = picker.querySelectorAll('input')[e.detail]; if (r && !r.checked) { r.checked = true; r.dispatchEvent(new Event('change')); } });
try {
  const all = await loadLayouts(); await document.fonts.load('500 20px "Funnel Sans"').catch(() => {});
  const first = all.find(l => l.id === 't3code') ?? all[0]; all.forEach((l, i) => { const label = document.createElement('label'), r = document.createElement('input'), t = document.createElement('span'); Object.assign(r, { type: 'radio', name: 'layout', value: l.id, checked: l === first }); t.textContent = l.name; r.addEventListener('change', () => { show(l); dispatchEvent(new CustomEvent('layout', { detail: i })); const to = label.offsetLeft - (picker.clientWidth - label.offsetWidth) / 2; picker.scrollTo({ left: to, behavior: still ? 'auto' : 'smooth' }); }); label.append(r, t); picker.append(label); }); show(first); dispatchEvent(new CustomEvent('layout', { detail: all.indexOf(first) }));
} catch (e) { body.innerHTML = '<tr><td colspan="4">The layouts didn’t load. Check your connection and reload the page.</td></tr>'; console.error(e); }
