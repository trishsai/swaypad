// The same instrument as the Mac app's FieldView, drawn for the web.
export const W = 364, H = 244, R = 30, REACH = 13;

/** Port of SwellShape.swift. Every side is one bow; corners share the bows' tangents. */
export function outline(dx = 0, dy = 0, x0 = 0, y0 = 0, w = W, h = H, radius = R, reach = REACH) {
  const c = Math.min(radius, Math.min(w, h) / 2.2), x1 = x0 + w, y1 = y0 + h;
  const push = v => (v > 0 ? v * reach : v * reach * 0.3);
  const sides = [
    { a: [x0 + c, y0], b: [x1 - c, y0], t: [1, 0], o: [0, -1], p: push(dy) },
    { a: [x1, y0 + c], b: [x1, y1 - c], t: [0, 1], o: [1, 0], p: push(dx) },
    { a: [x1 - c, y1], b: [x0 + c, y1], t: [-1, 0], o: [0, 1], p: push(-dy) },
    { a: [x0, y1 - c], b: [x0, y0 + c], t: [0, -1], o: [-1, 0], p: push(-dx) },
  ];
  const at = (p, d, t, o, u) => `${(p[0] + d[0] * t + o[0] * u).toFixed(2)} ${(p[1] + d[1] * t + o[1] * u).toFixed(2)}`;
  const run = s => Math.abs(s.b[0] - s.a[0]) + Math.abs(s.b[1] - s.a[1]);
  let d = `M${sides[0].a.join(' ')}`;
  sides.forEach((s, i) => {
    const n = sides[(i + 1) % 4], handle = run(s) * 0.36, lift = (s.p * 4) / 3, k = c * 0.62;
    d += `C${at(s.a, s.t, handle, s.o, lift)},${at(s.b, s.t, -handle, s.o, lift)},${s.b.join(' ')}`;
    d += `C${at(s.b, s.t, k, s.o, (-k * lift) / handle)},${at(n.a, n.t, -k, n.o, (-k * n.p * 4) / 3 / (run(n) * 0.36))},${n.a.join(' ')}`;
  });
  return d + 'Z';
}

// One small stroke set, one weight.
const paths = {
  up: 'M4 9v6h4l5 4V5L8 9zM17 8.5a5 5 0 0 1 0 7M19.8 5.5a9 9 0 0 1 0 13', down: 'M4 9v6h4l5 4V5L8 9zM17 9.500a4 4 0 0 1 0 5',
  prev: 'M19 6v12l-8-6zM11 6v12l-8-6z', next: 'M5 6v12l8-6zM13 6v12l8-6z', play: 'M4 6v12l8-6zM16 6v12M20 6v12',
  left: 'M15 5l-7 7 7 7', right: 'M9 5l7 7-7 7', chevUp: 'M5 15l7-7 7 7', chevDown: 'M5 9l7 7 7-7',
  zoomIn: 'M10.500 4a6.500 6.500 0 1 0 0 13 6.500 6.500 0 0 0 0-13zM15.500 15.500 20 20M10.500 8v5M8 10.500h5',
  zoomOut: 'M10.500 4a6.500 6.500 0 1 0 0 13 6.500 6.500 0 0 0 0-13zM15.500 15.500 20 20M8 10.500h5',
  back: 'M20 12H5M11 6l-6 6 6 6', forward: 'M4 12h15M13 6l6 6-6 6', undo: 'M9 14 4 9l5-5M4 9h10a6 6 0 0 1 0 12h-3',
  bigger: 'M4 18 9 6l5 12M5.700 14h6.600M18 7v6M15 10h6', smaller: 'M4 18 9 6l5 12M5.700 14h6.600M15 10h6',
  open: 'M7 17 17 7M9 7h8v8', diff: 'M12 4v9M7.500 8.500h9M7.500 18h9', bell: 'M6 16V11a6 6 0 0 1 12 0v5l2 2H4zM10 21h4',
  test: 'M5 12.500 10 17 19 7', key: 'M5 8h14v9H5zM8 11h.01M12 11h.01M16 11h.01M9 14h6', window: 'M4 6h16v12H4zM12 6v12', full: 'M4 6h16v12H4zM8 10h8v4H8z', stop: 'M7 7h10v10H7z', top: 'M5 5h14M12 20V9M7 14l5-5 5 5', bottom: 'M5 19h14M12 4v11M7 10l5 5 5-5', mark: 'M7 4h10v16l-5-4-5 4z', term: 'M4 6h16v12H4zM7.500 10l2.500 2-2.500 2M12.500 14h4', plain: 'M7 5v14l11-7z', search: 'M10.500 4a6.500 6.500 0 1 0 0 13 6.500 6.500 0 0 0 0-13zM15.500 15.500 20 20',
  dots: 'M12 4.500v.1M17.300 6.700v.1M19.500 12v.1M17.300 17.300v.1M12 19.500v.1M6.700 17.300v.1M4.500 12v.1M6.700 6.700v.1', file: 'M7 4h7l4 4v12H7zM10 12h5M10 16h5', msg: 'M4 5h16v11h-8l-4 4v-4H4zM8 9h8M8 12h5', plus: 'M4 6h16v12H4zM12 9v6M9 12h6', alert: 'M12 4a8 8 0 1 0 0 16 8 8 0 0 0 0-16zM12 8v5M12 16v.1',
  mic: 'M12 4a3 3 0 0 1 3 3v4a3 3 0 0 1-6 0V7a3 3 0 0 1 3-3zM6 11a6 6 0 0 0 12 0M12 17v3', camera: 'M4 7h11v10H4zM15 11l5-3v8l-5-3z',
  share: 'M4 6h16v11H4zM12 14V9M9.500 11 12 8.500l2.500 2.500', sun: 'M12 8a4 4 0 1 0 0 8 4 4 0 0 0 0-8zM12 3v1.500M12 19.500V21M3 12h1.500M19.500 12H21M5.600 5.600l1 1M17.400 17.400l1 1M18.400 5.600l-1 1M6.600 17.400l-1 1',
  hand: 'M7 12V7a1.500 1.500 0 0 1 3 0V5a1.500 1.500 0 0 1 3 0v1a1.500 1.500 0 0 1 3 0v8c0 4-2 6-5 6s-4-1-6-5l-1-2c0-1.500 2-1.500 3 0z', tabs: 'M8 8h12v12H8zM4 16V4h12', stack: 'M4 10h16v9H4zM6 7h12M8 4h8', brush: 'M20 4 10 14M10 14c-3-1-5 1-5 5 4 0 6-2 5-5z', frame: 'M4 6h16v12H4zM9 6v12M15 6v12', warn: 'M12 4 21 19H3zM12 10v4M12 16.500v.1',
};
export const icon = (name, size = 16) => `<svg width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="${paths[name] || paths.key}"/></svg>`;

const DIRS = ['up', 'down', 'left', 'right'], EDGES = ['left', 'right', 'top', 'bottom'];

/** Draws a profile and a state into `root`. `state`: {phase,dir,x,y,value,steps,title,detail} */
export class FieldView {
  constructor(root) {
    this.root = root;
    root.classList.add('field');
    root.innerHTML = `<svg class="slab" viewBox="0 0 ${W} ${H}" aria-hidden="true">
      <path class="ink"/><path class="rim"/></svg>
      <div class="strips">${EDGES.map(e => `<div class="strip ${e}"><i></i><div></div></div>`).join('')}</div>
      <div class="legend">${DIRS.map(d => `<div class="slot ${d}"></div>`).join('')}<div class="puck"></div></div>
      <div class="reading"><strong></strong><span></span></div><div class="commit"><div class="ci"></div><b></b><span></span></div><div class="touch"></div>`;
    this.$ = s => root.querySelector(s);
    this.shapes = root.querySelectorAll('.slab path');
    this.puck = this.$('.puck'); this.touch = this.$('.touch'); this.strips = this.$('.strips'); 
    this.draw(0, 0);
  }
  /** p: {name, centre:{up,down,left,right}, edges:{left,...}: {label, icon, pair?|value?}, click} */
  profile(p) {
    this.p = p;
    DIRS.forEach(d => { const c = p.centre?.[d]; this.$(`.slot.${d}`).innerHTML = c ? `${icon(c.icon)}<span>${c.label}</span>` : ''; });
    EDGES.forEach(e => { const c = p.edges?.[e], el = this.$(`.strip.${e}`); el.hidden = !c; el.lastElementChild.innerHTML = c ? `${icon(c.icon, 14)}<span>${c.label}</span>` : ''; });
    this.puck.innerHTML = p.click ? icon(p.click.icon, 15) : ''; this.puck.classList.toggle('has', !!p.click);
  }
  /** x, y: swell. touch: [0..1 from left, 0..1 from top] or null. */
  draw(x, y, touch) {
    const d = outline(x, y);
    this.shapes.forEach(s => s.setAttribute('d', d));
    this.strips.style.transform = `translate(${x * 4}px, ${-y * 4}px)`;
    this.touch.style.opacity = touch ? 1 : 0;
    if (touch) this.touch.style.transform = `translate(${14 + touch[0] * (W - 28)}px, ${14 + touch[1] * (H - 28)}px)`;
  }
  /** s: {phase, area, control, value, steps, title, detail} */
  state(s) {
    const { phase, area, control: c } = s, r = this.root;
    r.dataset.phase = phase; r.dataset.area = area;
    if (phase === 'adjusting') {
      this.$('.reading strong').textContent = Math.round(s.value * 100);
      this.$('.reading span').textContent = c.label;
      this.$(`.strip.${area} > i`).style.setProperty('--level', s.value);
    }
    if (c && ['armed', 'stepped', 'done'].includes(phase)) {
      const key = c.icon + phase;
      if (this.ci !== key) { this.$('.ci').innerHTML = icon(phase === 'done' ? 'test' : c.icon, 28); this.ci = key; }
      this.$('.commit b').textContent = s.title || c.label;
      this.$('.commit span').textContent = s.detail || (phase === 'armed' ? c.confirm ? 'Click while holding to run. Let go to cancel.' : 'Release to run. Move back to cancel.' : phase === 'done' ? 'Done' : s.steps > 1 ? `${s.steps} times` : 'Move back to reverse');
    }
  }
}
