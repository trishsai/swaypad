// One drawing of the pad. The 3D trackpad, the guide on the laptop's screen and the layout browser all use it.
import { iconPath } from './icons.js';
export const INK = '#f6efff', LILAC = '#c7adfa', CORAL = '#ff8a80', FONT = '"Funnel Sans", system-ui, sans-serif', MONO = 'ui-monospace, "SF Mono", Menlo, monospace';

export function text(c, s, x, y, size, { weight = 500, color = INK, align = 'left', mono = false, alpha = 1, max, track = 0 } = {}) {
  c.save(); c.globalAlpha *= alpha; c.inked = true; c.fillStyle = color; c.inked = false; c.font = `${weight} ${size}px ${mono ? MONO : FONT}`; c.textAlign = align; c.textBaseline = 'middle'; if (track) c.letterSpacing = `${track}px`;
  if (max) { let t = String(s); while (t.length > 2 && c.measureText(t).width > max) t = t.slice(0, -2) + '…'; s = t; }
  c.fillText(s, x, y); const w = c.measureText(s).width; c.restore(); return w;
}
export function glyph(c, name, x, y, size, { color = INK, alpha = 1, stroke = 1.8 } = {}) {
  c.save(); c.globalAlpha *= alpha; c.translate(x - size / 2, y - size / 2); c.scale(size / 24, size / 24); c.inked = true; c.strokeStyle = color; c.inked = false; c.lineWidth = stroke; c.lineCap = c.lineJoin = 'round'; c.stroke(iconPath(name)); c.restore();
}
export const box = (c, x, y, w, h, r, fill) => { c.beginPath(); c.roundRect(x, y, w, h, r); if (fill) { c.fillStyle = fill; c.fill(); } };

/** What the middle of the pad says while a finger is down. */
export function reading(g) {
  const c = g.control;
  if (g.note) return { title: g.note, sub: '' };
  if (!c) return g.area === 'centre' && g.axis ? { title: 'Nothing here', sub: 'Slide back or let go' } : null;
  if (c.value) return { title: `${Math.round(g.value * 100)}%`, sub: c.label, big: true };
  if (g.phase === 'done') return { title: c.label, sub: c.keys ? `Sent ${c.keys}` : 'Done', icon: c.icon };
  if (g.phase === 'armed') return { title: c.label, sub: c.when === 'confirm' ? 'Click to run it' : 'Let go to run it', icon: c.icon, warm: c.when === 'confirm' };
  if (g.phase === 'stepped') return { title: c.label, sub: c.keys || (g.steps > 1 ? `${g.steps} steps` : '1 step'), icon: c.icon };
  return { title: c.label, sub: 'Keep sliding', icon: c.icon, faint: true };
}

/** Draws labels for `layout` into a w-wide box at 0,0. `g` is the live gesture or null for the resting layout. */
export function drawPad(c, w, layout, g, { alpha = 1, finger = true } = {}) {
  const u = w / 400, h = w * .615, on = g?.held && (g.touching || g.phase === 'done' || g.phase === 'stepped') ? g.area : null, busy = on && (g.axis || g.phase === 'done');
  c.save(); c.globalAlpha = alpha;
  const E = layout.edges;
  for (const k of ['left', 'right', 'top', 'bottom']) {
    const e = E[k]; if (!e) continue;
    const a = !on ? .92 : on === k ? 1 : .2, side = k === 'left' || k === 'right', x = k === 'left' ? 41 * u : k === 'right' ? w - 41 * u : w / 2, y = k === 'top' ? 25 * u : k === 'bottom' ? h - 25 * u : h / 2;
    c.save(); c.globalAlpha *= a;
    // the rail: a filled meter for a value, notches for anything that steps
    const L = (side ? 118 : 150) * u, rx = k === 'left' ? 8 * u : k === 'right' ? w - 8 * u : w / 2 - L / 2, ry = k === 'top' ? 8 * u : k === 'bottom' ? h - 8 * u : h / 2 - L / 2, t = 3 * u;
    if (e.value) {
      const v = on === k ? g.value : (g?.app?.value?.(e.value) ?? .42);
      box(c, rx - t / 2, ry, t, L, t, 'rgba(246,239,255,.2)'); box(c, rx - t / 2, ry + L * (1 - v), t, L * v, t, on === k ? LILAC : INK);
    } else {
      const n = 9, shift = on === k ? ((side ? -g.ty : g.tx) % 34) / 34 : 0;
      for (let i = 0; i < n; i++) { const p = ((i + .5) / n - .5) + shift / n, f = 1 - Math.abs(p) * 1.7; if (f <= 0) continue; c.globalAlpha = a * alpha * f * (on === k ? 1 : .55); c.fillStyle = INK; c.beginPath(); c.arc(side ? rx : w / 2 + p * L, side ? h / 2 - p * L : ry, 1.7 * u, 0, 7); c.fill(); }
      c.globalAlpha = alpha * a;
    }
    if (side) { glyph(c, e.icon, x, y - 9 * u, 17 * u); text(c, e.label, x, y + 9 * u, 10 * u, { align: 'center', weight: 500, max: 58 * u }); }
    else { c.font = `500 ${11 * u}px ${FONT}`; const tw = Math.min(130 * u, c.measureText(e.label).width), s = 15 * u, gap = 6 * u, x0 = w / 2 - (tw + s + gap) / 2; glyph(c, e.icon, x0 + s / 2, y, s); text(c, e.label, x0 + s + gap, y + .5 * u, 11 * u, { max: 130 * u }); }
    c.restore();
  }
  const cx = w / 2, cy = h / 2, say = busy ? reading(g) : null;
  if (say) {
    const col = say.warm ? CORAL : INK;
    if (say.big) { text(c, say.title, cx, cy - 6 * u, 46 * u, { align: 'center', weight: 500, track: -1.4 * u }); text(c, say.sub, cx, cy + 28 * u, 12 * u, { align: 'center', alpha: .72 }); }
    else { if (say.icon) glyph(c, say.icon, cx, cy - 32 * u, 26 * u, { color: col, alpha: say.faint ? .6 : 1 }); text(c, say.title, cx, cy + 2 * u, 20 * u, { align: 'center', weight: 600, color: col, alpha: say.faint ? .6 : 1, max: w * .62, track: -.3 * u }); text(c, say.sub, cx, cy + 25 * u, 11.5 * u, { align: 'center', alpha: .72 }); }
  } else {
    const m = layout.centre, a = !on ? .92 : on === 'centre' ? 1 : .2; c.globalAlpha *= a;
    const spots = { up: [cx, cy - 40 * u], down: [cx, cy + 40 * u], left: [cx - 72 * u, cy], right: [cx + 72 * u, cy] };
    for (const [d, [x, y]] of Object.entries(spots)) { const k = m[d]; if (!k) continue; glyph(c, k.icon, x, y - 8 * u, 15 * u); text(c, k.label, x, y + 8 * u, 10 * u, { align: 'center', max: 84 * u }); }
    if (Object.values(m).some(Boolean)) { c.strokeStyle = 'rgba(246,239,255,.34)'; c.lineWidth = 1.2 * u; c.beginPath(); c.arc(cx, cy, 9 * u, 0, 7); c.stroke(); }
    else if (layout.click) { glyph(c, layout.click.icon, cx, cy - 10 * u, 22 * u); text(c, layout.click.label, cx, cy + 14 * u, 12 * u, { align: 'center' }); text(c, 'Click', cx, cy + 30 * u, 9.5 * u, { align: 'center', alpha: .6 }); }
  }
  c.restore();
  if (finger && g?.touching) {
    const x = g.x * w, y = g.y * h, r = 17 * u, f = c.createRadialGradient(x, y, 0, x, y, r * 2.6); if (!c.raw) { c.raw = true; f.addColorStop(0, `rgba(138,92,240,${.62 * alpha})`); f.addColorStop(.3, `rgba(190,130,240,${.34 * alpha})`); f.addColorStop(1, 'rgba(255,150,140,0)'); c.fillStyle = f; c.beginPath(); c.arc(x, y, r * 2.6, 0, 7); c.fill(); c.raw = false; return; } f.addColorStop(0, `rgba(255,240,255,${.8 * alpha})`); f.addColorStop(.35, `rgba(199,173,250,${.42 * alpha})`); f.addColorStop(1, 'rgba(193,105,206,0)');
    c.fillStyle = f; c.beginPath(); c.arc(x, y, r * 2.6, 0, 7); c.fill();
  }
}
