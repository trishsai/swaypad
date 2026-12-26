// What fills the space between things: dust that streaks when the camera moves, sparks that carry a gesture to the screen, and the glow around anything bright.
import * as T from '../vendor/three.js';
import { clamp, lerp, ease } from './kit.js';
const LIGHT = T.AdditiveBlending;

/** A field of dust that repeats forever around the camera. Each speck is stretched from where it is to where it was. */
export class Dust {
  constructor(world) {
    const N = world.small ? 150 : 340, g = new T.BufferGeometry(), at = new Float32Array(N * 4 * 4), c = new Float32Array(N * 4 * 2), ix = []; let r = 11; const q = () => (r = r * 16807 % 2147483647) / 2147483647;
    for (let i = 0; i < N; i++) { const p = [q(), q(), q(), q()]; for (let k = 0; k < 4; k++) { at.set(p, (i * 4 + k) * 4); c.set([k >> 1, (k & 1) * 2 - 1], (i * 4 + k) * 2); } const o = i * 4; ix.push(o, o + 1, o + 2, o + 2, o + 1, o + 3); }
    g.setAttribute('position', new T.BufferAttribute(new Float32Array(N * 12), 3)); g.setAttribute('aAt', new T.BufferAttribute(at, 4)); g.setAttribute('aC', new T.BufferAttribute(c, 2)); g.setIndex(ix); this.vp = new T.Matrix4(); this.old = new T.Matrix4();
    this.u = { uTime: world.uni.uTime, uCrest: world.uni.uCrest, uWarm: world.uni.uWarm, uVP: { value: this.vp }, uOld: { value: this.old }, uCam: { value: new T.Vector3() }, uRes: { value: new T.Vector2(1, 1) }, uStretch: { value: 1 }, uSize: { value: 70 }, uLit: { value: 1 } };
    this.mesh = new T.Mesh(g, new T.ShaderMaterial({ transparent: true, depthWrite: false, blending: LIGHT, uniforms: this.u, vertexShader: /* glsl */`attribute vec4 aAt; attribute vec2 aC; uniform mat4 uVP,uOld; uniform vec3 uCam; uniform vec2 uRes; uniform float uTime,uStretch,uSize; varying vec2 vC; varying float vA,vL; varying float vS;
      void main(){ vec3 p=aAt.xyz*uSize+vec3(sin(uTime*.13+aAt.w*40.),uTime*(.25+aAt.w*.5),cos(uTime*.11+aAt.w*30.))*1.4; p=mod(p-uCam+uSize*.5,uSize)-uSize*.5; float D=length(p); p+=uCam; vec4 a=uVP*vec4(p,1.), b=uOld*vec4(p,1.); vA=0.; vC=aC; vL=0.; vS=aAt.w; gl_Position=vec4(2.,2.,2.,1.); if(a.w<1.5||b.w<1.5) return;
        vec2 A=a.xy/a.w*uRes*.5, B=b.xy/b.w*uRes*.5, d=(B-A)*uStretch; float L=length(d), w=clamp(uRes.y*(.05+.09*aAt.w*aAt.w)/a.w,.7,9.); if(L>uRes.y*.45){ d*=uRes.y*.45/L; L=uRes.y*.45; } vec2 n=L>.01?d/L:vec2(1.,0.), s=vec2(-n.y,n.x), P=A+mix(-n*w,d+n*w,aC.x)+s*aC.y*w; vL=(L+2.*w)/(2.*w); vA=smoothstep(uSize*.5,uSize*.3,D)*smoothstep(3.,11.,D)/(1.+L/(w*7.)); gl_Position=vec4(P/(uRes*.5)*a.w,a.z,a.w); }`,
      fragmentShader: `varying vec2 vC; varying float vA,vL,vS; uniform vec3 uCrest,uWarm; uniform float uTime,uLit; void main(){ float x=vC.x*vL, e=max(max(.5-x,x-(vL-.5)),0.)*2.; float d=length(vec2(e,vC.y)); float a=smoothstep(1.,.0,d); a*=a*vA*(.55+.45*sin(uTime*(.6+vS*1.7)+vS*60.))*uLit; gl_FragColor=vec4(pow(mix(uCrest,uWarm,step(.8,vS)),vec3(2.2))*1.5*a,a); }` })); this.mesh.frustumCulled = false; this.mesh.renderOrder = 15; world.scene.add(this.mesh); this.now = new T.Matrix4();
  }
  /** Called once the camera is set. `cut` means the camera jumped, so nothing should streak. */
  aim(cam, W, H, still, main, cut, lit) { this.now.multiplyMatrices(cam.projectionMatrix, cam.matrixWorldInverse); this.vp.copy(this.now); this.u.uCam.value.copy(cam.position); this.u.uRes.value.set(W, H); this.u.uLit.value = lit; if (main && !cut && this.has) this.old.copy(this.last ??= new T.Matrix4()); else this.old.copy(this.now); this.u.uStretch.value = still ? 0 : 1.6; if (main) { (this.last ??= new T.Matrix4()).copy(this.now); this.has = true; } }
}

/** When a gesture does something, its light leaves the finger and goes into the screen. */
export class Sparks {
  constructor(world) { this.w = world; const N = this.N = 260; this.mesh = new T.InstancedMesh(new T.SphereGeometry(1, 8, 6), new T.MeshBasicMaterial({ color: '#ffffff', transparent: true, blending: LIGHT, depthWrite: false }), N); this.mesh.frustumCulled = false; this.mesh.renderOrder = 14; for (let i = 0; i < N; i++) this.mesh.setColorAt(i, new T.Color('#fff')); world.scene.add(this.mesh); this.mesh.visible = false; this.live = []; this.o = new T.Object3D(); this.c = new T.Color(); }
  fire(x, y, warm, n = 26) { if (this.w.still) return; for (let i = 0; i < n; i++) this.live.push({ a: [(x - .5) * 13.2 + (Math.random() - .5) * 1.4, 1.2, 6.6 + (y - .5) * 8.1 + (Math.random() - .5) * 1.1], m: [(x - .5) * 16 + (Math.random() - .5) * 17, 9 + Math.random() * 9, 3 - Math.random() * 7], b: [(Math.random() - .5) * 15, 8 + Math.random() * 7, -12.6], t: -Math.random() * .22, d: .62 + Math.random() * .42, s: .07 + Math.random() * .1, col: warm ? (i % 3 ? '#ff7a6a' : '#ffb3a8') : ['#e7d6ff', '#c169ce', '#c7adfa'][i % 3] }); if (this.live.length > this.N / 5) this.live.splice(0, this.live.length - Math.floor(this.N / 5)); }
  set(dt, on) {
    this.mesh.visible = on && this.live.length > 0; let k = 0; const o = this.o; for (const p of this.live) { p.t += dt / p.d; for (let j = 0; j < 5; j++) { const t = clamp(p.t - j * .028), u = t * t * (3 - 2 * t), v = 1 - u, on = p.t > 0 && p.t - j * .028 < 1; o.position.set(...[0, 1, 2].map(i => v * v * p.a[i] + 2 * v * u * p.m[i] + u * u * p.b[i])); o.scale.setScalar(on ? p.s * (1 - j * .17) * Math.min(1, Math.min(t * 9, (1 - t) * 6 + .15)) : 0); o.updateMatrix(); if (k < this.N) { this.mesh.setMatrixAt(k, o.matrix); this.mesh.setColorAt(k, this.c.set(p.col).multiplyScalar(2.6 - j * .42)); k++; } } }
    this.live = this.live.filter(p => p.t < 1.15); o.scale.setScalar(0); o.updateMatrix(); for (let i = k; i < this.N; i++) this.mesh.setMatrixAt(i, o.matrix); this.mesh.instanceMatrix.needsUpdate = true; if (this.mesh.instanceColor) this.mesh.instanceColor.needsUpdate = true;
  }
}

/** Light spilling past the edges of bright things: three small copies of the picture, softened and added back. */
export class Bloom {
  constructor(renderer) {
    this.r = renderer; this.t = [0, 1, 2, 3].map(() => new T.WebGLRenderTarget(4, 4, { type: T.HalfFloatType, depthBuffer: false })); this.scene = new T.Scene(); this.cam = new T.OrthographicCamera(-1, 1, 1, -1, 0, 1); this.q = new T.Mesh(new T.PlaneGeometry(2, 2)); this.q.frustumCulled = false; this.scene.add(this.q); const v = 'varying vec2 v; void main(){ v=uv; gl_Position=vec4(position.xy,0.,1.); }', mk = (f, o) => new T.ShaderMaterial({ vertexShader: v, fragmentShader: `varying vec2 v; uniform sampler2D t; uniform vec2 p; uniform float k; ${f}`, uniforms: { t: { value: null }, p: { value: new T.Vector2() }, k: { value: 0 } }, depthTest: false, depthWrite: false, ...o });
    this.down = mk('void main(){ vec3 c=vec3(0.); for(int i=0;i<4;i++){ vec2 o=vec2(i<2?-1.:1.,(i==0||i==2)?-1.:1.); c+=min(texture2D(t,v+o*p).rgb,vec3(12.)); } c*=.25; float l=max(c.r,max(c.g,c.b)); gl_FragColor=vec4(c*mix(1.,smoothstep(.72,1.5,l),k),1.); }'); this.up = mk('void main(){ vec3 c=texture2D(t,v).rgb*4.; for(int i=0;i<4;i++){ float a=float(i)*1.5708; vec2 o=vec2(cos(a),sin(a)); c+=texture2D(t,v+o*p*1.4).rgb*2.+texture2D(t,v+vec2(o.x-o.y,o.x+o.y)*p).rgb; } gl_FragColor=vec4(c/16.,1.); }', { blending: T.AdditiveBlending, transparent: true });
  }
  size(w, h) { this.t.forEach((t, i) => t.setSize(Math.max(2, w >> (i + 1)), Math.max(2, h >> (i + 1)))); }
  pass(m, from, to, k = 0) { const u = m.uniforms; u.t.value = from.texture; u.p.value.set(1 / from.width, 1 / from.height); u.k.value = k; this.q.material = m; this.r.setRenderTarget(to); if (m === this.down) this.r.clear(); this.r.render(this.scene, this.cam); }
  run(src) { const t = this.t; this.pass(this.down, src, t[0], 1); for (let i = 1; i < 4; i++) this.pass(this.down, t[i - 1], t[i]); for (let i = 3; i > 0; i--) this.pass(this.up, t[i], t[i - 1]); return t[0].texture; }
}

/** Air drawn down through the fans and pushed out at the back. */
export class Breeze {
  constructor(world, parent) { this.w = world; const N = this.N = world.small ? 90 : 180; this.mesh = new T.InstancedMesh(new T.SphereGeometry(1, 6, 5), new T.MeshBasicMaterial({ transparent: true, blending: T.AdditiveBlending, depthWrite: false, color: '#ffffff' }), N); this.mesh.frustumCulled = false; this.mesh.renderOrder = 13; const c = new T.Color(); for (let i = 0; i < N; i++) this.mesh.setColorAt(i, c.set(i % 4 ? '#c7adfa' : '#ff9a90').multiplyScalar(1.5)); parent.add(this.mesh); this.o = new T.Object3D(); }
  set() { const t = this.w.time, o = this.o; for (let i = 0; i < this.N; i++) { const s = i % 2 ? 1 : -1, a = (i * .618034) % 1, f = (t * (.16 + a * .1) + a * 7.3) % 1, th = a * 40 + f * f * 13 * s, k = f < .62 ? f / .62 : 1, r = lerp(4.6, .9, ease(k)), out = clamp((f - .62) / .38); if (f < .62) o.position.set(s * 10.1 + Math.cos(th) * r, lerp(7.5, .75, Math.pow(k, .7)), -5.2 + Math.sin(th) * r); else o.position.set(s * (10.3 + (a - .5) * 3.4), .6 + out * (1.2 + a * 2), -8.6 - out * 9); o.scale.setScalar(.05 * (.6 + a) * Math.min(1, f * 7, (1 - f) * 5)); o.updateMatrix(); this.mesh.setMatrixAt(i, o.matrix); } this.mesh.instanceMatrix.needsUpdate = true; }
}
