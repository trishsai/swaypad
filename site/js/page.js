// The layout browser under the film. It works on its own, with or without the 3D.
import { drawPad } from './pad.js';
import { Gesture } from './gesture.js';
import { loadLayouts } from './layouts.js';
const $ = s => document.querySelector(s), canvas = $('#layout'), c = canvas.getContext('2d'), body = $('#controls'), picker = $('#picker'), g = new Gesture(), still = matchMedia('(prefers-reduced-motion: reduce)').matches;
const how = { step: 'As you slide', release: 'When you let go', confirm: 'After a click' }, places = { right: 'Right edge', left: 'Left edge', top: 'Top edge', bottom: 'Bottom edge' };
const values = { volume: .42, brightness: .8 }; let layout, light = [.8, .2], raf = 0;
function paint() {
  raf = 0; const w = canvas.width, h = canvas.height, aim = g.touching ? [g.x, g.y] : [.82, .1]; light = light.map((v, i) => v + (aim[i] - v) * (still ? 1 : .22)); if (!still && Math.hypot(aim[0] - light[0], aim[1] - light[1]) > .002) ask();
  let f = c.createLinearGradient(0, h, w, 0); f.addColorStop(0, '#26053a'); f.addColorStop(.5, '#4b0b6b'); f.addColorStop(1, '#7a2f93'); c.fillStyle = f; c.fillRect(0, 0, w, h); const [x, y] = [light[0] * w, light[1] * h]; f = c.createRadialGradient(x, y, 0, x, y, w * .62); f.addColorStop(0, 'rgba(226,190,255,.85)'); f.addColorStop(.22, 'rgba(193,105,206,.6)'); f.addColorStop(1, 'rgba(75,11,107,0)'); c.fillStyle = f; c.fillRect(0, 0, w, h);
  c.fillStyle = 'rgba(30,6,46,.34)'; c.fillRect(0, 0, w, h); drawPad(c, w, layout, g);
}
const ask = () => { raf ||= requestAnimationFrame(paint); }; g.onchange = ask;
function row(...cells) { const tr = document.createElement('tr'); cells.forEach((t, i) => { const e = document.createElement(i ? 'td' : 'th'); if (!i) e.scope = 'row'; if (i === 2 && t) { const k = document.createElement('kbd'); k.textContent = t; e.append(k); } else e.textContent = t; tr.append(e); }); body.append(tr); }
function show(l) {
  layout = l; g.use({ profile: l, value: k => values[k], set: (k, v) => { values[k] = v; }, run() {} }); body.replaceChildren();
  for (const [k, name] of Object.entries(places)) { const e = l.edges[k]; if (!e) continue; if (e.value) row(name, e.label, '', how.step); else for (const x of [e.minus, e.plus]) if (x) row(name, x.label, x.keys, how[x.when]); }
  for (const [k, x] of Object.entries(l.centre)) if (x) row(`Middle, ${k}`, x.label, x.keys, how[x.when]); if (l.click) row('Click', l.click.label, l.click.keys, 'Right away'); $('#layout-name').textContent = `${l.name} layout`; ask();
}
let id = null, last; const at = e => { const r = canvas.getBoundingClientRect(); return [(e.clientX - r.left) / r.width, (e.clientY - r.top) / r.height]; };
canvas.addEventListener('pointerdown', e => { if (id !== null) return g.click(); id = e.pointerId; canvas.setPointerCapture(id); last = at(e); g.touch(...last); }); canvas.addEventListener('pointermove', e => { if (e.pointerId !== id) return; const p = at(e); g.move(p[0] - last[0], p[1] - last[1]); last = p; });
for (const t of ['pointerup', 'pointercancel']) canvas.addEventListener(t, e => { if (e.pointerId === id) { id = null; if (!g.axis && g.area === 'centre') g.click(); g.lift(); const k = g.phase === 'done' ? 900 : 200; setTimeout(() => id === null && g.release(), k); } });
try {
  const all = await loadLayouts(); await document.fonts.load('500 20px "Swaypad Sans"').catch(() => {});
  all.forEach((l, i) => { const label = document.createElement('label'), r = document.createElement('input'), t = document.createElement('span'); Object.assign(r, { type: 'radio', name: 'layout', value: l.id, checked: !i }); t.textContent = l.name; r.addEventListener('change', () => show(l)); label.append(r, t); picker.append(label); }); show(all[0]);
  const n = $('#count'); if (n) n.textContent = `${all.length} layouts`;
} catch (e) { body.innerHTML = '<tr><td colspan="4">The layouts didn’t load. Check your connection and reload the page.</td></tr>'; console.error(e); }
