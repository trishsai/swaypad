// The app windows on the laptop's screen are drawn once, as dark ones, and shown as light ones. These are the colours that change.
const INKY = '#1d1029', named = { '#c7adfa': ['#b79af7', '#7446e0'], '#ff8a80': ['#ff8f80', '#d64533'], '#9fe3c8': ['#7fd9b4', '#0f7d58'], '#e79bd8': ['#efa3dc', '#a93a93'], '#a793c4': ['#a793c4', '#6d5d82'], '#a950b7': ['#c98ade', '#9a3fb0'], '#260435': [INKY, INKY], '#f3eafc': ['#ffffff', '#ffffff'], '#f6efff': [INKY, INKY] }, seen = new Map();
const parse = s => { if (s[0] === '#') { const h = s.length < 6 ? [...s.slice(1)].map(x => x + x).join('') : s.slice(1); return [0, 2, 4].map(i => parseInt(h.slice(i, i + 2), 16)).concat(1); } const n = s.match(/[\d.]+/g)?.map(Number); return n && n.length > 2 ? [n[0], n[1], n[2], n[3] ?? 1] : null; };
/** The same colour in a light window. Dark grounds turn to paper, light ink turns dark, and strong colours stay. */
export function tint(s, ink) {
  if (typeof s !== 'string') return s; const key = s + (ink ? '!' : ''), had = seen.get(key); if (had) return had; let out = named[s.toLowerCase()]?.[ink ? 1 : 0];
  if (!out) { const p = parse(s); if (!p) return s; const [r, g, b, a] = p, hi = Math.max(r, g, b) / 255, lo = Math.min(r, g, b) / 255, l = (.3 * r + .5 * g + .2 * b) / 255; out = s;
    if (ink) { if (l > .72) out = `rgba(29,16,41,${a})`; } else if (hi - lo < .31 && l < .24) { const k = l / .24, m = (x, y) => Math.round(x + (y - x) * k); out = `rgba(${m(255, 233)},${m(253, 222)},${m(255, 247)},${a})`; } else if (l > .7 && l < .995 && a < .95) out = `rgba(96,58,150,${a * .8})`; }
  seen.set(key, out); return out;
}
/** Makes a canvas use those colours without the drawings knowing. */
export function dress(c) {
  const P = Object.getPrototypeOf(c), of = n => Object.getOwnPropertyDescriptor(P, n);
  for (const n of ['fillStyle', 'strokeStyle']) { const d = of(n); Object.defineProperty(c, n, { get() { return d.get.call(c); }, set(v) { d.set.call(c, c.raw ? v : tint(v, c.inked)); } }); }
  const sh = of('shadowColor'); Object.defineProperty(c, 'shadowColor', { get() { return sh.get.call(c); }, set(v) { sh.set.call(c, v === 'transparent' ? v : 'rgba(74,34,120,.26)'); } });
  for (const n of ['createLinearGradient', 'createRadialGradient']) c[n] = (...a) => { const g = P[n].apply(c, a), add = g.addColorStop.bind(g); g.addColorStop = (o, v) => add(o, c.raw ? v : tint(v)); return g; };
  return c;
}
