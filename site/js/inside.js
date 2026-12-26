// What is under the keyboard: battery, circuit board, fans and memory, plus the switch under one key and the hub the coding tools plug into.
// The parts come from /model/inside.py. The light on the board is drawn here.
import * as T from '../vendor/three.js';
import { TRACES_HEAD, TRACES, CABLE } from './shaders.js';
import { text, box, glyph, INK, CORAL, LILAC } from './pad.js';
import { Breeze } from './air.js';
import { clamp, lerp, ease, seg, canvasTexture, pivot, MARK, breathe } from './kit.js';

/** Which of the nine tools can do what. The table on the comparison page says the same in full. */
export const TOOLS = [
  ['Claude Code', 'Reads its permission requests to you'], ['Codex', 'Reads its permission requests to you'], ['T3 Code', 'Opens threads and sends saved prompts'], ['Grok Build', 'Shows which session is waiting'], ['GitHub Copilot CLI', 'Shows which session is waiting'], ['Droid', 'Shows which session is waiting'], ['Kiro', 'Reads its permission requests to you'], ['Antigravity', 'Shows its status and what’s left'], ['OpenCode', 'Shows which session is waiting'],
];

function traces(small) {
  const W = small ? 1024 : 2048, H = Math.round(W * 9.2 / 18), t = canvasTexture(W, H, true), c = t.c, k = W / 18, X = x => (x + 9) * k, Y = y => H - (y - 1) * k; t.t.colorSpace = T.NoColorSpace; c.fillStyle = '#000'; c.fillRect(0, 0, W, H); c.lineCap = c.lineJoin = 'round';
  let r = 7; const rnd = () => (r = r * 16807 % 2147483647) / 2147483647;
  const lane = (p, w = .035, m = 1, ph = rnd()) => {
    const len = p.slice(1).map((q, i) => Math.hypot(q[0] - p[i][0], q[1] - p[i][1])), all = len.reduce((a, b) => a + b, 0); let at = 0; c.lineWidth = w * k;
    p.slice(1).forEach((q, i) => { const n = Math.max(1, Math.round(len[i] * 5)); for (let j = 0; j < n; j++) { const a = j / n, b = (j + 1) / n, f = (at + len[i] * (a + b) / 2) / all; c.strokeStyle = `rgb(${255 * m},${255 * m * f},${255 * m * ph})`; c.beginPath(); c.moveTo(X(lerp(p[i][0], q[0], a)), Y(lerp(p[i][1], q[1], a))); c.lineTo(X(lerp(p[i][0], q[0], b)), Y(lerp(p[i][1], q[1], b))); c.stroke(); } at += len[i]; });
    for (const [q, f] of [[p[0], 0], [p.at(-1), 1]]) { c.fillStyle = `rgb(${255 * m},${255 * m * f},${255 * m * ph})`; c.beginPath(); c.arc(X(q[0]), Y(q[1]), w * 1.5 * k, 0, 7); c.fill(); }
  };
  // Tracks run straight, then at 45 degrees, then straight again.
  const route = (a, b, f = .5) => { const dx = b[0] - a[0], dy = b[1] - a[1], s = Math.min(Math.abs(dx), Math.abs(dy)), sx = Math.sign(dx) || 1, sy = Math.sign(dy) || 1; if (Math.abs(dx) >= Math.abs(dy)) { const q = (Math.abs(dx) - s) * f; return [a, [a[0] + sx * q, a[1]], [a[0] + sx * (q + s), b[1]], b]; } const q = (Math.abs(dy) - s) * f; return [a, [a[0], a[1] + sy * q], [b[0], a[1] + sy * (q + s)], b]; };
  const bus = (n, a, b, da, db, f = .5, ph = rnd()) => { for (let i = 0; i < n; i++) { const o = i - (n - 1) / 2; lane(route([a[0] + da[0] * o, a[1] + da[1] * o], [b[0] + db[0] * o, b[1] + db[1] * o], clamp(f + o * .02)), .03, 1, (ph + i * .013) % 1); } };
  for (const x of [-1, 1]) { bus(14, [x * 1.75, 4.5], [x * 3.1, 3.0], [0, .07], [0, .1], .3); bus(14, [x * 1.75, 5.8], [x * 3.1, 5.05], [0, .07], [0, .1], .5); bus(9, [x * 1.1, 7.0], [x * 8.0, 9.0], [.09, 0], [0, .085], .7); bus(6, [x * 5.6, 3.0], [x * 6.35, 1.5], [0, .08], [.07, 0], .4); bus(6, [x * 5.6, 5.0], [x * 5.95, 6.9], [0, .09], [.07, 0], .5); }
  bus(12, [-1.2, 3.4], [-1.4, 2.6], [.1, 0], [.12, 0], .4); bus(12, [.5, 3.4], [.5, 2.6], [.1, 0], [.12, 0], .4); bus(9, [2.15, 2.0], [3.3, 1.78], [0, .07], [.09, 0], .5); bus(9, [2.3, 2.42], [4.62, 1.78], [.05, .03], [.09, 0], .8); bus(8, [-1.9, 1.5], [-4.6, 1.5], [0, .06], [0, .06], .5); bus(7, [0, 7.0], [1.9, 8.4], [.1, 0], [.1, 0], .4); bus(7, [-.7, 7.0], [-2.1, 8.4], [.1, 0], [.09, 0], .4);
  for (let i = 0; i < 240; i++) { const x = lerp(-8.4, 8.4, rnd()), y = lerp(1.4, 9.8, rnd()), L = .4 + rnd() * 1.6, q = [x + (rnd() - .5) * L * 2, clamp(y + (rnd() - .5) * L, 1.35, 9.8)]; lane(route([x, y], q, rnd()), .02, .34); }
  t.t.needsUpdate = true; return t;
}

function cellFace(small, name, when, left) {
  const t = canvasTexture(small ? 420 : 840, small ? 582 : 1164, true), { c, el } = t; c.scale(el.width / 700, el.width / 700); c.fillStyle = '#fff'; c.fillRect(0, 0, 700, 970); const cloth = (a, b) => { c.fillStyle = b; c.fillRect(0, a, 700, 2); };
  cloth(150, '#c9b8dc'); if (name) { text(c, name, 60, 96, 62, { color: '#fff', weight: 600, track: -1.4 }); } t.words = { name, when, left }; return t;
}
/** The gauge is drawn as light, and its words sit on top of it. */
function cellWords(small, name, when, left) { const t = canvasTexture(small ? 420 : 840, small ? 582 : 1164, true), { c, el } = t; c.scale(el.width / 700, el.width / 700); if (name) { text(c, name, 62, 116, 74, { weight: 600, track: -2 }); text(c, when, 64, 190, 38, { alpha: .75 }); text(c, `${Math.round(left * 100)}%`, 56, 800, 168, { weight: 500, track: -7 }); text(c, 'left', 64, 900, 44, { alpha: .8 }); } else { c.globalAlpha = .3; for (let i = 0; i < 3; i++) box(c, 60, 90 + i * 34, [260, 190, 220][i], 10, 5, INK); } t.t.needsUpdate = true; return t; }

function dieFace(small) {
  const t = canvasTexture(small ? 640 : 1280, small ? 407 : 814, true), { c, el } = t, W = 1280, H = 814; c.scale(el.width / W, el.width / W); c.fillStyle = '#160526'; c.fillRect(0, 0, W, H); const cols = ['#c7adfa', '#c169ce', '#a950b7', '#ff8a80'];
  for (let b = 0; b < 8; b++) for (let r = 0; r < 2; r++) { const x = 34 + b * 153, y = 30 + r * 405, w = 138, h = 346; c.fillStyle = '#32124d'; c.fillRect(x, y, w, h); for (let i = 0; i < 17; i++) for (let j = 0; j < 42; j++) { c.globalAlpha = .22 + .6 * Math.abs(Math.sin(i * 7.3 + j * 3.1 + b * 5 + r)) ** 3; c.fillStyle = cols[(i * 3 + j + b) % 7 > 4 ? 3 : (i + j) % 3]; c.fillRect(x + 4 + i * 7.8, y + 4 + j * 8.1, 5.4, 5.2); } c.globalAlpha = 1; }
  c.fillStyle = '#f0bd78'; for (let i = 0; i < 46; i++) c.fillRect(40 + i * 26.3, 391, 15, 12); for (let i = 0; i < 17; i++) c.fillRect(6, 34 + i * 45, 14, 16); t.t.needsUpdate = true; return t;
}

/** Draws the pictures the parts need, a piece at a time, so the page keeps moving. */
export async function pictures(small) {
  const p = {}; for (const [k, f] of Object.entries({ traces: () => traces(small), die: () => dieFace(small), soc: socFace, ...Object.fromEntries([0, 1, 2, 3, 4, 5].map(i => [`cell${i}`, () => cellWords(small, ...(FACES[i] ?? []))])) })) { await breathe(); p[k] = f(); } await breathe(); return p;
}
/** The nine cables, bent one at a time for the same reason. */
export async function cables(sockets) {
  const out = []; for (const s of sockets) {
    const from = s.a ? s.y / 2.7 : s.x / 4.4, back = !s.a, pts = back ? [[0, 2.7, 0], [0, 5.5, 0], [from * -3, 10, -.5], [from * -9, 17, -.62], [from * -16, 34, -.62]] : [[0, 2.7, 0], [0, 5.2, 0], [from * -s.a / 90 * -1.5, 9, -.5], [from * -s.a / 90 * -4, 16, -.62], [from * -s.a / 90 * -10, 46, -.62]];
    await breathe(); out.push(new T.TubeGeometry(new T.CatmullRomCurve3(pts.map(q => new T.Vector3(...q))), 90, .19, 12));
  } return out;
}
const FACES = [['Codex', '5 hours', .62], ['Antigravity', 'this week', .81]];

function socFace() { const t = canvasTexture(512, 512, true), c = t.c; c.fillStyle = '#1a0730'; c.fillRect(0, 0, 512, 512); let r = 3; const q = () => (r = r * 16807 % 2147483647) / 2147483647, cut = (x, y, w, h, d) => { if (d && (w > 60 || h > 60)) { const s = .3 + q() * .4; return w > h ? (cut(x, y, w * s, h, d - 1), cut(x + w * s, y, w * (1 - s), h, d - 1)) : (cut(x, y, w, h * s, d - 1), cut(x, y + h * s, w, h * (1 - s), d - 1)); } c.fillStyle = ['#3a1560', '#4b1f78', '#5a2a86', '#2a0d48', '#7a3a90'][Math.floor(q() * 5)]; c.fillRect(x + 1.5, y + 1.5, w - 3, h - 3); c.globalAlpha = .25; c.fillStyle = '#c7adfa'; for (let i = 4; i < w - 4; i += 6) if (q() > .35) c.fillRect(x + i, y + 4, 2, h - 8); c.globalAlpha = 1; }; cut(16, 16, 480, 480, 6); c.save(); c.translate(256, 256); c.scale(1.25, 1.25); c.shadowColor = 'rgba(20,3,31,.9)'; c.shadowBlur = 24; for (const [d, col] of [[MARK[0], '#e2d0ff'], [MARK[1], '#ffb0a6']]) { c.fillStyle = col; c.fill(new Path2D(d)); } c.restore(); t.t.needsUpdate = true; return t; }

export class Inside {
  constructor(root, light, info, world, pics, tubes) {
    this.w = world; this.cables = tubes; this.info = info; const n = this.nodes = {}, { uni, small } = world; root.traverse(o => { n[o.name] = o; });
    const mt = (c, r, m = 0, o = {}) => new T.MeshStandardMaterial({ color: c, roughness: r, metalness: m, vertexColors: true, ...o }), lit = { vertexColors: false, map: light };
    this.traces = pics.traces; this.live = { value: 0 }; const board = mt('#4a1d72', .42, .25, lit); board.onBeforeCompile = s => { Object.assign(s.uniforms, { ...uni, uTraces: { value: this.traces.t }, uLive: this.live }); s.vertexShader = s.vertexShader.replace('#include <common>', '#include <common>\nvarying vec3 vW;').replace('#include <begin_vertex>', '#include <begin_vertex>\nvW=(modelMatrix*vec4(position,1.)).xyz;'); s.fragmentShader = s.fragmentShader.replace('#include <common>', `#include <common>\n${TRACES_HEAD}`).replace('#include <emissivemap_fragment>', TRACES); };
    const M = { Liner: mt('#6f6580', .38, 1, lit), Board: board, Port: mt('#130c1c', .5, .1, lit), Cell: mt('#2a2036', .5, .15), Can: mt('#a79cb8', .32, 1), Tin: mt('#d9d2e6', .22, 1), Steel: mt('#b9b0c8', .28, 1), Copper: mt('#f0946a', .27, 1), Chip: mt('#17111f', .42), Mold: mt('#1d1626', .5), Die: mt('#6b3a9a', .16, .9), Substrate: mt('#4b1f70', .4, .1), Plastic: mt('#eadcff', .38), Dome: mt('#e79bd8', .32, 0, { emissive: '#7a2f6a', emissiveIntensity: .35 }), Blade: mt('#1c1526', .38, .4), Flex: mt('#d9743c', .42, .25, { side: T.DoubleSide }), Gold: mt('#ffc98a', .24, 1), HubGlass: mt('#ffffff', .3), Alu: mt('#8c8299', .27, 1), Cap: mt('#1a1426', .5) }; this.M = M;
    root.traverse(o => { if (!o.isMesh) return; const m = M[o.material.name]; if (m) o.material = o.geometry.attributes.color || !m.vertexColors ? m : Object.assign(m.clone(), { vertexColors: false }); if (o.material.name === '' && o.geometry.attributes.color === undefined && o.name !== 'Inner') o.material.vertexColors = false; });
    // the battery is a gauge
    this.fill = [0, 1].map(() => ({ value: 0 })); this.full = FACES.map(f => f[2]);
    for (let i = 0; i < 6; i++) { const o = n[`Cell${i}`], big = i < 2, m = mt('#33273f', .5, .15), words = pics[`cell${i}`], fill = big ? this.fill[i] : { value: 0 }; m.onBeforeCompile = s => { Object.assign(s.uniforms, { ...uni, uFill: fill, uWords: { value: words.t } }); s.vertexShader = s.vertexShader.replace('#include <common>', '#include <common>\nvarying vec2 vC; varying float vUp;').replace('#include <begin_vertex>', '#include <begin_vertex>\nvC=uv; vUp=normal.y;'); s.fragmentShader = s.fragmentShader.replace('#include <common>', '#include <common>\nvarying vec2 vC; varying float vUp; uniform float uFill,uTime; uniform sampler2D uWords; uniform vec3 uHot,uCrest,uWarm; vec3 lin(vec3 c){ return pow(c,vec3(2.2)); }').replace('#include <emissivemap_fragment>', 'float h_=1.-vC.y, lv=uFill+.006*sin(vC.x*9.+uTime*1.6); float f_=smoothstep(lv+.004,lv-.004,h_)*step(.001,uFill); totalEmissiveRadiance+=lin(mix(uWarm,uHot,clamp(h_/max(uFill,.01),0.,1.)))*f_*.5+lin(uCrest)*exp(-(h_-lv)*(h_-lv)*4900.)*step(.001,uFill)*1.2; vec4 w_=texture2D(uWords,vC); totalEmissiveRadiance=mix(totalEmissiveRadiance,w_.rgb*.95,w_.a*smoothstep(.6,.95,vUp));'); }; m.customProgramCacheKey = () => 'cell'; o.material = m; }
    // memory
    const face = pics.die; this.dies = [0, 1, 2, 3].map(i => n[`Ram_Die${i}`]); this.dies.forEach((d, i) => { d.material = new T.MeshPhysicalMaterial({ color: '#8a5ac0', roughness: .2, metalness: .75, map: face.t, emissiveMap: face.t, emissive: '#ffffff', emissiveIntensity: .32, iridescence: 1, iridescenceIOR: 1.7, iridescenceThicknessRange: [180, 420 + i * 40] }); d.userData.y = d.position.y; }); n.Soc.material = new T.MeshPhysicalMaterial({ color: '#7a48b0', roughness: .18, metalness: .8, iridescence: 1, iridescenceIOR: 1.6, map: pics.soc.t, emissiveMap: pics.soc.t, emissive: '#ffffff', emissiveIntensity: .5 });
    for (const k of ['Ram_Mold', 'Ram_Base', 'Ram_Balls', 'Ram_Wires']) n[k].userData.y = n[k].position.y; n.Ram_Mold.userData.z = n.Ram_Mold.position.z; n.Ram.userData.at = n.Ram.position.clone();
    this.fans = [['FanL', -10.1], ['FanR', 10.1]].map(([k, x]) => pivot(n[k], x, 0, -5.2));
    this.machine = new T.Group(); for (const k of ['Inner', 'Parts', 'Soc', 'Ram', ...[0, 1, 2, 3, 4, 5].map(i => `Cell${i}`)]) this.machine.add(n[k]); this.machine.add(...this.fans); world.scene.add(this.machine); this.breeze = new Breeze(world, this.machine);
    // the switch under the key
    this.sw = n.Switch; const at = this.sw.position.clone(); world.nodes.Base.add(this.sw); this.outer = pivot(n.Sw_Outer, at.x, at.y, at.z); this.inner = pivot(n.Sw_Inner, at.x, at.y, at.z); this.swY = Object.fromEntries(['Sw_Plate', 'Sw_Film', 'Sw_Dome'].map(k => [k, n[k].position.y]));
    this.hub(n);
  }

  hub(n) {
    const { uni, small } = this.w; this.hubSet = new T.Group(); this.hubSet.add(n.Hub); this.w.scene.add(this.hubSet); n.Plug.removeFromParent(); this.face = canvasTexture(small ? 800 : 1320, small ? 492 : 812); n.Hub_Glass.material = new T.MeshPhysicalMaterial({ color: '#0c0416', roughness: .3, clearcoat: .5, emissiveMap: this.face.t, emissive: '#ffffff', emissiveIntensity: 1 });
    const order = [2, 1, 0, 3, 4, 5, 8, 7, 6]; this.plugs = this.info.sockets.map((s, i) => {
      const a = s.a * Math.PI / 180, out = new T.Vector3(-Math.sin(a), 0, -Math.cos(a)), side = new T.Vector3().crossVectors(out, new T.Vector3(0, 1, 0)).normalize(), g = new T.Group(), p = n.Plug.clone(); g.matrixAutoUpdate = true; g.quaternion.setFromRotationMatrix(new T.Matrix4().makeBasis(side, out, new T.Vector3(0, 1, 0))); g.add(p); p.position.set(0, 0, 0);
      const geo = this.cables[i];
      const lit = { value: 0 }, m = new T.MeshStandardMaterial({ color: '#2b1a3d', roughness: .5 }); m.defines = { USE_UV: '' }; const tint = { value: new T.Color(...(i % 3 === 1 ? [1, .54, .5] : i % 3 ? [.78, .68, .98] : [.76, .41, .81])) }; m.onBeforeCompile = q => { Object.assign(q.uniforms, { uTime: uni.uTime, uLit: lit, uSeed: { value: i * .37 }, uTint: tint }); q.fragmentShader = q.fragmentShader.replace('#include <common>', '#include <common>\nuniform float uTime,uLit,uSeed; uniform vec3 uTint;').replace('#include <emissivemap_fragment>', CABLE); }; m.customProgramCacheKey = () => 'cable'; g.add(new T.Mesh(geo, m));
      p.traverse(o => { if (o.isMesh && o.material.color && o.name.startsWith('Plug_Body')) o.material = o.material.clone(); }); this.hubSet.add(g); return { g, out, s, lit, tool: order.indexOf(i) < 0 ? i : i, at: new T.Vector3(s.x, .78, -s.y) };
    }); this.hubSet.visible = false; this.shown = -1;
  }
  drawFace(i, k) {
    const { c, el, t } = this.face, W = 660, H = 406, now = this.w.time; c.setTransform(el.width / W, 0, 0, el.width / W, 0, 0); let f = c.createLinearGradient(0, H, W, 0); f.addColorStop(0, '#26053a'); f.addColorStop(.5, '#4b0b6b'); f.addColorStop(1, '#7a2f93'); c.fillStyle = f; c.fillRect(0, 0, W, H); const s = this.plugs[i].s, px = clamp(s.x / 13.2 + .5) * W, py = clamp(.5 - s.y / 8.1) * H, L = c.createRadialGradient(px, py, 0, px, py, 420); L.addColorStop(0, `rgba(226,190,255,${.95 * k})`); L.addColorStop(.3, `rgba(193,105,206,${.5 * k})`); L.addColorStop(1, 'rgba(75,11,107,0)'); c.fillStyle = L; c.fillRect(0, 0, W, H);
    c.fillStyle = 'rgba(24,5,38,.3)'; c.fillRect(0, 0, W, H); c.globalAlpha = k; text(c, TOOLS[i][0], W / 2, H / 2 - 18, 58, { align: 'center', weight: 550, track: -1.6, max: W - 60 }); text(c, TOOLS[i][1], W / 2, H / 2 + 36, 24, { align: 'center', alpha: .85, max: W - 50 }); c.globalAlpha = 1; t.needsUpdate = true;
  }

  /** s holds how far along each part is, 0 to 1: lift, ram, cells, hub, key. */
  set(s, dt, press) {
    const n = this.nodes, w = this.w, t = w.time, on = s.lift > .001; this.machine.visible = on; this.live.value = s.live ?? 1;
    if (on) {
      if (!w.still) this.breeze.set(); this.breeze.mesh.visible = !w.still;
      this.fans.forEach((f, i) => { if (!w.still) f.rotation.y += dt * (i ? 9 : -9) * .5; }); this.fill.forEach((f, i) => { f.value = this.full[i] * ease(clamp(s.cells * 1.15 - i * .15)); });
      const r = s.ram, up = ease(seg(r, 0, .42)), open = ease(seg(r, .34, .86)), g = n.Ram, at = g.userData.at; g.position.set(at.x - up * 1.6, at.y + up * 6.2 + (w.still ? 0 : Math.sin(t * 1.1) * .06 * up), at.z + up * 1.6); g.rotation.set(up * .5, -up * .42 + (w.still ? 0 : Math.sin(t * .5) * .05 * up), 0); const sc = 1 + up * .55; g.scale.setScalar(sc);
      n.Ram_Mold.position.y = n.Ram_Mold.userData.y + open * 3.3; n.Ram_Mold.position.z = n.Ram_Mold.userData.z - open * 1.9; n.Ram_Mold.rotation.x = -open * .75; this.dies.forEach((d, i) => { d.position.y = d.userData.y + open * (.5 + i * .46); }); n.Ram_Balls.position.y = n.Ram_Balls.userData.y - open * .35; n.Ram_Wires.visible = open < .03;
    }
    const k = s.key, sw = this.sw; sw.visible = k > .004; if (sw.visible) { const q = k * (1 - .5 * press * k); n.Sw_Plate.position.y = this.swY.Sw_Plate; n.Sw_Film.position.y = this.swY.Sw_Film + q * .42; n.Sw_Dome.position.y = this.swY.Sw_Dome + q * 1.0; this.outer.position.y = this.inner.position.y = q * 1.72 + .08; this.outer.rotation.x = (.10 + q * .20); this.inner.rotation.x = -(.10 + q * .20); }
    this.hubSet.visible = s.hub > .001; if (this.hubSet.visible) {
      const beat = 2.2, m = t / beat, i = w.still ? 0 : Math.floor(m) % 9, f = m % 1; this.hubNow = i; this.plugs.forEach((p, j) => { const e = ease(clamp(s.hub * 2.1 - j * .13)), slack = 1 - e; p.g.position.copy(p.at).addScaledVector(p.out, .0 + slack * 26); p.g.position.y += slack * slack * 3; p.lit.value += ((e > .98 ? (j === i ? 1.5 : .35) : 0) - p.lit.value) * (1 - Math.exp(-dt * 5)); p.e = e; }); this.drawFace(i, s.hub < .9 ? s.hub : ease(clamp(Math.min(f * 6, (1 - f) * 6))));
    }
  }
}
