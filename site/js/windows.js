// The desktop, with its windows lifted off the glass. Each is a slab you can see the edge of, and the front one goes where the finger sends it.
import * as T from '../vendor/three.js';
import { SW, SH, drawGuide } from './screens.js';
import { clamp, lerp, ease, seg, canvasTexture } from './kit.js';

export class Windows {
  constructor(world, app) {
    this.w = world; this.app = app; const at = world.gates.screen, i = world.info.screen, lid = world.nodes.Lid, s = new T.Vector3(); lid.getWorldScale(s); this.W = i.w; this.H = i.h; const g = this.group = new T.Group(); g.position.copy(at.o.position); g.rotation.x = Math.PI / 2; g.scale.setScalar(1 / s.x); lid.add(g); g.visible = false; const plane = new T.PlaneGeometry(1, 1), k = this.k = world.small ? .55 : .8;
    this.panes = [...app.windows, { id: 'guide', w: 720, h: 480 }].map((p, n) => {
      const t = canvasTexture(Math.round((p.id === 'music' ? SW : p.w) * k), Math.round((p.id === 'music' ? SH : p.h) * k)); t.t.flipY = true; const o = new T.Group(), face = new T.Mesh(plane, new T.MeshBasicMaterial({ map: t.t, transparent: true, depthWrite: false, toneMapped: false })), edge = p.id === 'guide' ? [] : [1, 2, 3, 4].map(j => { const m = new T.Mesh(plane, new T.MeshBasicMaterial({ map: t.t, transparent: true, depthWrite: false, color: j === 4 ? '#e9d8ff' : '#8f5cc0' })); m.userData.j = j; m.renderOrder = 2 + n; return m; });
      face.renderOrder = 2 + n; o.add(...edge.reverse(), face); g.add(o); return { p, t, o, face, edge, last: 0, seen: '' };
    });
    // The window the camera goes through.
    const b = this.browser = this.panes.find(p => p.p.id === 'page'), hang = new T.Object3D(); b.o.add(hang); world.gates.win = { o: hang, w: 1, h: 1, r: .3, face: 'pane' };
  }
  set(s, dt, g, guide) {
    const on = s.win > .001, w = this.w, t = w.time; this.group.visible = on; if (!on) return; const pop = ease(clamp(s.win)), out = ease(clamp(s.pick)), now = t * 1000, { W, H } = this, gate = w.gates.win;
    this.panes.forEach((q, n) => {
      const { p, o, face } = q; let r, z, a = 1;
      if (p.id === 'music') { const f = this.app.g.at; r = [f.x, f.y, f.w, f.h]; z = 5.6 * pop; a = 1 - seg(out, .1, .7); r[0] -= out * .9; }
      else if (p.id === 'guide') { r = [.5 - p.w / SW / 2, 1 - p.h / SH, p.w / SW, p.h / SH]; z = 8.6 * pop; a = guide * (1 - seg(out, 0, .3)); }
      else { const e = ease(seg(s.win, .12 + n * .10, .75 + n * .10)), c = p.id === 'page' ? out : 0; r = [p.x, p.y, p.w / SW, p.h / SH]; z = lerp(-.6, p.z, e) + c * 5; a = seg(e, .02, .35) * (p.id === 'page' ? 1 : 1 - seg(out, .1, .7)); r[0] = lerp(r[0], .5 - r[2] / 2, c); r[1] = lerp(r[1], .5 - r[3] / 2, c); if (p.id !== 'page') r[0] += out * .8; }
      o.visible = a > .004; if (!o.visible) return; const px = r[2] * SW, py = r[3] * SH, sx = r[2] * W, sy = r[3] * H, sway = w.still ? 0 : pop * (1 - out); o.position.set((r[0] + r[2] / 2 - .5) * W, (.5 - r[1] - r[3] / 2) * H + Math.sin(t * .8 + n * 1.9) * .10 * sway, z + .03 + n * .012); o.rotation.set(Math.sin(t * .6 + n) * .012 * sway, Math.sin(t * .5 + n * 2) * .02 * sway, 0); for (const m of [face, ...q.edge]) { m.scale.set(sx, sy, 1); m.material.opacity = a * (m.userData.j ? Math.min(1, pop * 3) : 1); m.position.z = -(m.userData.j ?? 0) * .055; }
      const key = `${Math.round(px)}x${Math.round(py)}`; if (q.seen !== key || p.id === 'guide' && guide > .01 || p.id === 'music' && now - q.last > 90 && !w.still) { q.seen = key; q.last = now; const { c, el } = q.t; c.setTransform(1, 0, 0, 1, 0, 0); c.clearRect(0, 0, el.width, el.height); c.setTransform(this.k, 0, 0, this.k, 0, 0); if (p.id === 'guide') { c.translate(-(SW - p.w) / 2, -(SH - p.h)); drawGuide(c, this.app, g, 1); } else { p.draw(c, px, py, now); const g = c.createLinearGradient(0, 0, px, py); g.addColorStop(0, 'rgba(240,225,255,.95)'); g.addColorStop(.35, 'rgba(199,173,250,.30)'); g.addColorStop(.7, 'rgba(199,173,250,.12)'); g.addColorStop(1, 'rgba(255,138,128,.75)'); c.strokeStyle = g; c.lineWidth = 4; c.beginPath(); c.roundRect(2, 2, px - 4, py - 4, 19); c.stroke(); } q.t.t.repeat.set(Math.min(1, px * this.k / el.width), Math.min(1, py * this.k / el.height)); q.t.t.offset.set(0, 1 - q.t.t.repeat.y); q.t.t.needsUpdate = true; }
      if (p.id === 'page') { gate.w = sx; gate.h = sy; gate.r = .28; }
    });
  }
}
