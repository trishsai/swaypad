// Things that come and go: a row of glass layouts, a pane that flies to the trackpad, a glass dome, and the mark as a solid object.
import * as T from '../vendor/three.js';
import { CLEAR } from './shaders.js';
import { drawPad, text, INK } from './pad.js';
import { clamp, lerp, ease, seg, canvasTexture, shape, MARK } from './kit.js';

const PW = 16, PH = 9.84;
export function paintPlate(c, W, layout, tone = 0) { const H = W * .615; c.clearRect(0, 0, W, H); c.save(); c.beginPath(); c.roundRect(0, 0, W, H, W * .055); c.clip(); let f = c.createLinearGradient(0, H, W, 0); f.addColorStop(0, '#26053a'); f.addColorStop(.5, '#4b0b6b'); f.addColorStop(1, ['#7a2f93', '#8f3f86', '#5a45b0'][tone % 3]); c.fillStyle = f; c.fillRect(0, 0, W, H); f = c.createRadialGradient(W * .82, H * .08, 0, W * .82, H * .08, W * .62); f.addColorStop(0, 'rgba(226,190,255,.7)'); f.addColorStop(.25, 'rgba(193,105,206,.45)'); f.addColorStop(1, 'rgba(75,11,107,0)'); c.fillStyle = f; c.fillRect(0, 0, W, H); drawPad(c, W, layout, null); c.restore(); }
const flat = (t, o = {}) => new T.MeshBasicMaterial({ map: t, transparent: true, depthWrite: false, toneMapped: false, ...o });

export class Ring {
  constructor(world, layouts, front) {
    this.w = world; this.at = 0; this.to = 0; this.group = new T.Group(); world.scene.add(this.group); this.group.visible = false; const glass = this.glass = new T.ShaderMaterial({ ...CLEAR, transparent: true, depthWrite: false, uniforms: { uCrest: world.uni.uCrest, uWarm: world.uni.uWarm, uA: { value: 1 }, uBase: { value: .05 } } }), slab = new T.RoundedBoxGeometry(PW + .5, PH + .5, .5, 5, .24), face = new T.PlaneGeometry(PW, PH); this.front = new T.CanvasTexture(front); this.front.colorSpace = T.SRGBColorSpace; this.frontEl = front;
    this.plates = layouts.map((l, i) => { const t = canvasTexture(world.small ? 360 : 560, world.small ? 222 : 345); t.t.flipY = true; const g = new T.Group(), a = new T.Mesh(face, flat(t.t)), b = new T.Mesh(slab, glass); a.position.z = .1; b.renderOrder = 6; g.add(a, b); this.group.add(g); return { l, i, t, g, a, b, e: 0, done: false }; });
    this.live = new T.Mesh(face, flat(this.front)); this.live.position.z = .12; this.live.renderOrder = 7; this.pos = [0, 0, 0];
  }
  /** Draws one waiting face per frame, so nothing stutters. */
  paint() { const p = this.plates.find(p => !p.done); if (p) { paintPlate(p.t.c, p.t.el.width, p.l, p.i); p.t.t.needsUpdate = true; p.done = true; } }
  set(s, dt) {
    this.group.visible = s.ring > .001; if (!this.group.visible) return; this.at += (this.to - this.at) * (this.w.still ? 1 : 1 - Math.exp(-dt * 6)); const [gx, gy, gz] = this.pos, n = this.plates.length, t = this.w.time; this.front.needsUpdate = true;
    this.plates.forEach((p, i) => {
      const d = i - this.at, a = Math.abs(d), k = ease(clamp(a)), sd = Math.sign(d), far = Math.max(0, a - 1), e = ease(clamp(s.ring * 1.9 - Math.min(a, 9) * .1)), x = sd * (k * 12.7 + far * 3.0), z = -k * 6 - far * .8, float = this.w.still ? 0 : Math.sin(t * .9 + i) * .08;
      p.g.position.set(lerp(0, gx + x, e), lerp(9, gy + float, e) + Math.sin(e * Math.PI) * 2.5, lerp(-13.5, gz + z, e)); { const s_ = Math.sin(e * Math.PI), th = (1 - e) * (5.2 + i * .28); p.g.position.x += Math.sin(th) * s_ * 15; p.g.position.z += Math.cos(th) * s_ * 9; p.g.position.y += s_ * Math.sin(th * .7 + i) * 3; } p.g.rotation.set(lerp(-.38, 0, e), -sd * k * 1.02 * e + (1 - e) * (3.5 + sd * .3) * Math.sin(e * Math.PI), Math.sin(e * Math.PI) * (i % 2 ? .35 : -.35)); p.g.scale.setScalar(lerp(.16, 1 - k * .12, e)); p.g.visible = e > .005 && a < 10; p.a.material.opacity = clamp(e * 2) * clamp(1.15 - far * .1) * (1 - .35 * k); p.g.renderOrder = -i; p.a.renderOrder = 5 - a * .1; p.near = a;
    });
    const c = this.plates[clamp(Math.round(this.at), 0, n - 1)]; if (this.live.parent !== c.g) c.g.add(this.live); this.live.material.opacity = clamp(1 - Math.abs(c.i - this.at) * 3) * clamp(s.ring * 3 - 2);
  }
  /** Which pane is under the pointer, or -1. */
  hit(ray) { const h = ray.intersectObjects(this.plates.filter(p => p.g.visible).map(p => p.b), false)[0]; return h ? this.plates.findIndex(p => p.b === h.object) : -1; }
}

/** A pane that leaves the laptop's screen, turns over in the air, and lies down on the trackpad. */
export class Flyer {
  constructor(world) {
    this.w = world; const mk = (w, h, cw, ch) => { const t = canvasTexture(cw, ch); t.t.flipY = true; const g = new T.Group(), a = new T.Mesh(new T.PlaneGeometry(w, h), flat(t.t)), b = new T.Mesh(new T.RoundedBoxGeometry(w + .3, h + .3, .32, 4, .15), new T.ShaderMaterial({ ...CLEAR, transparent: true, depthWrite: false, uniforms: { uCrest: world.uni.uCrest, uWarm: world.uni.uWarm, uA: { value: 1 }, uBase: { value: .06 } } })); a.position.z = .1; a.renderOrder = 8; b.renderOrder = 9; g.add(a, b); g.visible = false; world.scene.add(g); return { t, g, a, b, w, h }; };
    this.plate = mk(13.2, 8.12, 1056, 649); this.strip = mk(7.6, 1.25, 760, 125); this.q0 = new T.Quaternion().setFromEuler(new T.Euler(-.385, 0, 0)); this.q1 = new T.Quaternion().setFromEuler(new T.Euler(-Math.PI / 2, 0, 0)); this.qm = new T.Quaternion();
  }
  paint(layout, item) { paintPlate(this.plate.t.c, 1056, layout, 1); this.plate.t.t.needsUpdate = true; const { c, t } = this.strip.t; c.clearRect(0, 0, 760, 125); c.beginPath(); c.roundRect(0, 0, 760, 125, 34); c.fillStyle = '#c7adfa'; c.fill(); text(c, item, 380, 64, 56, { align: 'center', weight: 600, color: '#260435' }); t.needsUpdate = true; }
  one(o, p, from, to, s0) {
    o.g.visible = p > .001 && p < .999; if (!o.g.visible) return; const e = ease(p), turn = ease(seg(p, .30, .95)), g = o.g; g.position.set(lerp(from[0], to[0], e), lerp(from[1], to[1], e) + Math.sin(Math.PI * e) * 6.5, lerp(from[2], to[2], ease(seg(p, 0, .9))) + Math.sin(Math.PI * e) * 5); this.qm.slerpQuaternions(this.q0, this.q1, turn); g.quaternion.copy(this.qm); g.scale.setScalar(lerp(s0, 1, ease(seg(p, .02, .6)))); const a = clamp(p * 14) * (1 - seg(p, .955, .999)); o.a.material.opacity = a; o.b.material.uniforms.uA.value = a;
  }
  set(s) { this.one(this.plate, s.fly, [4.6, 11.8, -14.2], [0, 1.28, 6.6], .42); this.one(this.strip, s.strip, [-4.1, 16.0, -15.6], [0, 1.28, 3.2], .55); }
}

export class Dome {
  constructor(world) {
    this.w = world; const g = this.group = new T.Group(), R = this.R = 25; world.scene.add(g); g.visible = false; this.glass = new T.ShaderMaterial({ ...CLEAR, transparent: true, depthWrite: false, side: T.DoubleSide, uniforms: { uCrest: world.uni.uCrest, uWarm: world.uni.uWarm, uA: { value: 1 }, uBase: { value: .012 } } });
    const d = new T.Mesh(new T.SphereGeometry(R, 72, 40, 0, Math.PI * 2, 0, Math.PI / 2), this.glass); d.scale.y = .98; d.renderOrder = 12; const ring = k => new T.CatmullRomCurve3(Array.from({ length: 48 }, (_, i) => new T.Vector3(Math.cos(i / 48 * Math.PI * 2) * R * k, 0, Math.sin(i / 48 * Math.PI * 2) * R * k)), true), metal = new T.MeshStandardMaterial({ color: '#8c8299', roughness: .25, metalness: 1 }); this.lid = new T.Group(); this.lid.add(d, new T.Mesh(new T.TubeGeometry(ring(1), 160, .38, 14, true), metal)); const knob = new T.Mesh(new T.SphereGeometry(1.15, 32, 20), metal); knob.position.y = R * .98 + .9; this.lid.add(knob); g.add(this.lid);
    this.base = new T.Mesh(new T.CylinderGeometry(R + 1.6, R + 2.4, 1.3, 120), new T.MeshStandardMaterial({ color: '#2a1a3c', roughness: .3, metalness: .7 })); this.base.position.y = -.95; g.add(this.base);
    const N = this.N = world.small ? 90 : 190; this.motes = new T.InstancedMesh(new T.SphereGeometry(.11, 10, 8), new T.MeshBasicMaterial({ color: '#ffffff', toneMapped: false }), N); this.motes.frustumCulled = false; const c = new T.Color(); for (let i = 0; i < N; i++) this.motes.setColorAt(i, c.set(['#e3d0ff', '#c169ce', '#ff9a90', '#c7adfa'][i % 4]).multiplyScalar(1.7)); g.add(this.motes); this.o = new T.Object3D(); this.seeds = Array.from({ length: N }, (_, i) => [Math.sin(i * 12.9898) * 43758.5453 % 1, Math.sin(i * 78.233) * 12543.123 % 1, Math.sin(i * 39.42) * 9631.7 % 1].map(Math.abs));
  }
  set(s) {
    this.group.visible = s.dome > .001; if (!this.group.visible) return; const e = ease(clamp(s.dome)), t = this.w.time, o = this.o; this.lid.position.y = (1 - e) * 62; this.base.scale.setScalar(lerp(.4, 1, ease(seg(s.dome, 0, .6)))); this.base.position.y = lerp(-14, -.95, ease(seg(s.dome, 0, .6)));
    // Each light rises from the trackpad, meets the glass, slides along it, and comes back. None of them gets out.
    this.seeds.forEach(([a, b, c], i) => { const f = (t * (.045 + b * .05) + a) % 1, up = ease(seg(f, 0, .3)), back = ease(seg(f, .72, 1)), th = a * 6.283 + (f - .3) * (1.2 + c * 2), ph = .15 + b * 1.1 + (f - .3) * .35, r = this.R * .965, sx = (a - .5) * 9, sz = 6.6 + (c - .5) * 6, k = up * (1 - back), px = Math.cos(th) * Math.sin(ph) * r, py = Math.max(1.4, Math.cos(ph) * r * .98), pz = Math.sin(th) * Math.sin(ph) * r; o.position.set(lerp(sx, px, k), lerp(1.2, py, Math.sqrt(k)), lerp(sz, pz, k)); o.scale.setScalar((.35 + c * .9) * clamp(f * 12) * clamp((1 - f) * 12) * clamp(e * 3 - 2)); o.updateMatrix(); this.motes.setMatrixAt(i, o.matrix); }); this.motes.instanceMatrix.needsUpdate = true;
  }
}

/** The mark, made solid. It hovers as the app's icon, then lands on the lid. */
export class Mark {
  constructor(world) {
    this.w = world; const g = this.group = new T.Group(); world.scene.add(g); g.visible = false; const lacquer = (c, e) => new T.MeshPhysicalMaterial({ color: c, roughness: .24, metalness: .05, clearcoat: 1, clearcoatRoughness: .12, emissive: e, emissiveIntensity: .55 }), opts = { depth: 15, bevelEnabled: true, bevelThickness: 5, bevelSize: 3.2, bevelOffset: -3.2, bevelSegments: 8, curveSegments: 20 };
    this.halves = MARK.map((d, i) => { const m = new T.Mesh(new T.ExtrudeGeometry(shape(d), opts), lacquer(['#c7adfa', '#ff8a80'][i], ['#7f62b8', '#b3544c'][i])); g.add(m); return m; });
    const s = new T.Shape(), a = 118, r = 58, k = r * .4; s.moveTo(-a + r, -a); s.lineTo(a - r, -a); s.bezierCurveTo(a - k, -a, a, -a + k, a, -a + r); s.lineTo(a, a - r); s.bezierCurveTo(a, a - k, a - k, a, a - r, a); s.lineTo(-a + r, a); s.bezierCurveTo(-a + k, a, -a, a - k, -a, a - r); s.lineTo(-a, -a + r); s.bezierCurveTo(-a, -a + k, -a + k, -a, -a + r, -a);
    this.tile = new T.Mesh(new T.ExtrudeGeometry(s, { depth: 22, bevelEnabled: true, bevelThickness: 9, bevelSize: 9, bevelOffset: -9, bevelSegments: 10, curveSegments: 24 }), new T.MeshPhysicalMaterial({ color: '#4b1f78', roughness: .28, metalness: .35, clearcoat: .8, clearcoatRoughness: .2, emissive: '#3a0d5c', emissiveIntensity: .5 })); this.tile.position.z = -38; g.add(this.tile); this.m = new T.Matrix4(); this.p = new T.Vector3(); this.q = new T.Quaternion(); this.v = new T.Vector3();
  }
  set(s, plate) {
    this.group.visible = s.mark > .001; if (!this.group.visible) return; const t = this.w.time, j = ease(clamp(s.mark)), l = ease(clamp(s.land)), g = this.group, sway = this.w.still ? 0 : 1, at = s.markAt ?? [6, 13, 6];
    this.halves.forEach((h, i) => { const d = i ? 1 : -1; h.position.set(d * (1 - j) * 190, (1 - j) * d * -60, (1 - j) * 120); h.rotation.set((1 - j) * d * 1.6, (1 - j) * d * 2.4, (1 - j) * d * .8); });
    this.tile.scale.setScalar(Math.max(.001, ease(seg(s.mark, .45, 1)) * (1 - ease(seg(s.land, 0, .4))))); this.tile.visible = this.tile.scale.x > .01;
    g.position.set(...at); g.position.y += Math.sin(t * .9) * .25 * sway; g.rotation.set(-.12 + Math.sin(t * .6) * .05 * sway - this.w.lookY * .5, -.34 + Math.sin(t * .45) * .10 * sway + this.w.lookX * .9, 0); let k = lerp(.03, .047, j); g.scale.setScalar(k);
    if (l > 0 && plate) { plate.getWorldPosition(this.p); const e = new T.Matrix4().makeBasis(new T.Vector3(-1, 0, 0), new T.Vector3(0, 0, 1), new T.Vector3(0, 1, 0)); this.q.setFromRotationMatrix(e); this.v.copy(g.position); g.position.lerp(this.p, l); g.position.y += Math.sin(l * Math.PI) * 9; g.quaternion.slerp(this.q, l); g.scale.set(lerp(k, .0218, l), lerp(k, .0218, l), lerp(k, .006, l)); }
  }
}
