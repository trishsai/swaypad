// The gesture rules of the Mac app, with nothing on screen. One finger, nine places, three ways to commit.
// Positions are 0..1 across the pad. Distances are points on a pad 400 wide, so a phone and a desktop feel the same.
export const PAD_W = 400, PAD_H = 246;
const LOCK = 7, FREE = [12, 20], HUB = [22, 34], DETENT = 34, STRIP = 0.18;
const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v));

export class Gesture {
  constructor() { this.app = null; this.onchange = () => {}; this.reset(); }
  reset() { Object.assign(this, { held: false, touching: false, area: 'centre', axis: null, tx: 0, ty: 0, phase: 'ready', control: null, dir: null, value: 0, steps: 0, last: 0, base: 0, x: .5, y: .5, note: null, pick: -1, fx: 0, fy: 0 }); }
  use(app) { if (this.held) this.cancel(); this.app = app; this.reset(); this.onchange(this); }
  areaAt(x, y) {
    const e = this.app.profile.edges, near = [['left', x], ['right', 1 - x], ['top', y], ['bottom', 1 - y]].filter(([k, d]) => d < STRIP && e[k]).sort((a, b) => a[1] - b[1]);
    return near[0]?.[0] ?? 'centre';
  }
  /** The key goes down. */
  hold() { if (this.held) return; const { x, y } = this; this.reset(); Object.assign(this, { held: true, x, y }); this.onchange(this); }
  /** A finger lands. Where it lands decides what it controls until it lifts. */
  touch(x, y) {
    if (!this.held) this.hold();
    const area = this.areaAt(x, y), edge = this.app.profile.edges[area];
    Object.assign(this, { touching: true, x, y, area, axis: null, tx: 0, ty: 0, phase: 'ready', steps: 0, last: 0, note: null, dir: null, pick: -1, fx: 0, fy: 0, control: edge?.value ? edge : null });
    this.base = this.value = edge?.value ? this.app.value(edge.value) : 0; this.onchange(this);
  }
  move(dx, dy) {
    if (!this.touching) return;
    this.x = clamp(this.x + dx, .015, .985); this.y = clamp(this.y + dy, .02, .98); this.tx += dx * PAD_W; this.ty += dy * PAD_H;
    const p = this.app.profile, edge = p.edges[this.area];
    // The Ring: the direction from where the finger landed picks one of eight. Near the start, nothing is picked.
    if (this.app.wheel) {
      const r = Math.hypot(this.tx, this.ty); if (r < HUB[+(this.pick < 0)]) { this.pick = -1; this.control = null; this.phase = 'ready'; this.axis = null; } else { const a = Math.atan2(this.tx, -this.ty) / (Math.PI / 4), d = this.pick < 0 ? 9 : Math.abs(((a - this.pick) % 8 + 12) % 8 - 4); if (d > .655) this.pick = (Math.round(a) + 8) % 8; this.control = this.app.wheel[this.pick]; this.phase = 'armed'; this.axis = 'x'; } return this.onchange(this);
    }
    // Writing: the middle steps in both directions at once, whichever way the finger is mostly going.
    if (p.free && this.area === 'centre') {
      this.fx += dx * PAD_W; this.fy += dy * PAD_H; for (let n = 0; n < 40; n++) { const x = Math.abs(this.fx) / FREE[0], y = Math.abs(this.fy) / FREE[1]; if (Math.max(x, y) < 1) break; const h = x >= y; this.axis = h ? 'x' : 'y'; this.control = p.centre[h ? (this.fx > 0 ? 'right' : 'left') : this.fy > 0 ? 'down' : 'up']; if (h) { this.fx -= Math.sign(this.fx) * FREE[0]; this.fy *= .7; } else { this.fy -= Math.sign(this.fy) * FREE[1]; this.fx *= .7; } this.app.run(this.control); this.steps++; this.phase = 'stepped'; } return this.onchange(this);
    }
    if (!this.axis) {
      const fixed = this.area === 'centre' ? null : this.area === 'left' || this.area === 'right' ? 'y' : 'x';
      if ((fixed ? Math.abs(fixed === 'x' ? this.tx : this.ty) : Math.max(Math.abs(this.tx), Math.abs(this.ty))) < LOCK) return this.onchange(this);
      this.axis = fixed ?? (Math.abs(this.tx) > Math.abs(this.ty) ? 'x' : 'y');
    }
    const travel = this.axis === 'x' ? this.tx : -this.ty;
    if (edge?.value) {                                   // Relative to where it was, so touching the edge never makes it jump.
      this.phase = 'adjusting'; this.value = clamp(this.base + travel / (PAD_H * .62)); this.app.set(edge.value, this.value);
    } else if (edge) {
      const plus = travel > 0, c = plus ? edge.plus : edge.minus;
      if (c?.when === 'step' || edge.plus?.when === 'step') {
        const n = Math.trunc(travel / DETENT);
        if (n !== this.last) {
          const forward = n > this.last; this.note = null;
          for (let i = Math.abs(n - this.last); i--;) this.app.run(forward ? edge.plus : edge.minus);
          this.control = forward ? edge.plus : edge.minus; this.last = n; this.steps = Math.abs(n); this.phase = 'stepped';
        } else if (this.phase !== 'stepped') { this.phase = 'tracking'; this.control = c; }
      } else { this.control = c; this.phase = c && Math.abs(travel) > DETENT * 1.2 ? 'armed' : 'tracking'; }
    } else {
      this.dir = this.axis === 'x' ? (travel > 0 ? 'right' : 'left') : travel > 0 ? 'up' : 'down'; this.control = p.centre[this.dir];
      if (this.control?.when === 'step') {
        const n = Math.trunc(travel / DETENT);
        if (n !== this.last) { const f = n > this.last, pair = this.axis === 'x' ? ['left', 'right'] : ['down', 'up']; this.control = p.centre[pair[+f]] ?? this.control; this.app.run(this.control); this.last = n; this.phase = 'stepped'; }
      } else this.phase = this.control && Math.abs(travel) > DETENT * 1.2 ? 'armed' : 'tracking';
    }
    this.onchange(this);
  }
  fire() { this.phase = 'done'; this.app.run(this.control); }
  /** A click while holding confirms what asked for one, or runs the pad's click. */
  click() {
    if (!this.held) return;
    if (this.phase === 'armed' && this.control.when === 'confirm') this.fire();
    else if (this.phase === 'stepped' && this.app.click) { const said = this.app.click(); if (!said) return; this.phase = 'done'; this.note = said; }
    else if (!this.axis && !this.app.wheel && this.app.profile.click) { this.control = this.app.profile.click; this.fire(); }
    this.onchange(this);
  }
  /** The finger lifts. The key may still be down. */
  lift() {
    if (!this.touching) return;
    if (this.phase === 'armed') { if (this.control.when === 'confirm') this.phase = 'ready'; else this.fire(); }
    this.touching = false; this.onchange(this);
  }
  release() { this.lift(); if (this.held) { this.held = false; this.onchange(this); } }
  cancel() { this.phase = 'ready'; this.touching = false; this.held = false; this.onchange(this); }
}
