// Small tools the scenes share.
import * as T from '../vendor/three.js';
import { dress } from './look.js';
export const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v)), lerp = (a, b, t) => a + (b - a) * t, ease = t => t * t * t * (t * (t * 6 - 15) + 10), seg = (t, a, b) => clamp((t - a) / (b - a));
export const srgb = h => new T.Color(h), raw = h => { const c = new T.Color(); c.setHex(parseInt(h.slice(1), 16), T.LinearSRGBColorSpace); return c; };   // raw: sRGB numbers, for shaders that convert themselves
/** A canvas to draw a surface on. App windows take the light colours; `plain` ones, such as circuit boards, keep the colours they are given. */
export const made = new Set();
/** Lets a frame through before the next piece of work. */
export const breathe = () => new Promise(r => requestAnimationFrame(() => setTimeout(r)));
/** A picture decoded away from the page's own thread. Phones get it at half the size. */
export async function picture(url, half) {
  const blob = await fetch(url).then(r => r.blob()), o = { colorSpaceConversion: 'none', premultiplyAlpha: 'none' }; let img = await createImageBitmap(blob, o); if (half) { const w = img.width >> 1, h = img.height >> 1, big = img; img = await createImageBitmap(big, { ...o, resizeWidth: w, resizeHeight: h, resizeQuality: 'high' }).catch(() => big); }
  const t = new T.CanvasTexture(img); t.flipY = false; t.colorSpace = T.NoColorSpace; t.anisotropy = 8; return t;
}
/** `solid` ones have nothing see-through, and saying so spares Safari a sum for every pixel each time they change. */
export const canvasTexture = (w, h, plain, solid) => { const el = document.createElement('canvas'); el.width = w; el.height = h; const t = new T.CanvasTexture(el); t.colorSpace = T.SRGBColorSpace; t.flipY = false; t.anisotropy = 8; t.premultiplyAlpha = !!solid; made.add(t); const c = el.getContext('2d', { alpha: !solid }); return { el, c: plain ? c : dress(c), t }; };
/** Puts a mesh inside a group that turns around a point given in the mesh's own scene. */
export function pivot(mesh, x, y, z) { const g = new T.Group(), p = mesh.parent; mesh.updateWorldMatrix(true, false); g.position.set(x, y, z); if (p) { p.updateWorldMatrix(true, false); p.worldToLocal(g.position); p.add(g); } g.updateWorldMatrix(true, false); g.attach(mesh); return g; }
/** A plain float copy of a compressed mesh, at its real size. */
export function unpack(mesh) {
  const g = new T.BufferGeometry(), src = mesh.geometry, v = new T.Vector3(); for (const name of ['position', 'normal']) { const a = src.attributes[name], out = new Float32Array(a.count * 3); for (let i = 0; i < a.count; i++) { v.fromBufferAttribute(a, i); if (name === 'position') v.multiply(mesh.scale); v.toArray(out, i * 3); } g.setAttribute(name, new T.BufferAttribute(out, 3)); }
  g.setIndex(src.index.clone()); return g;
}
/** An outline written as SVG path data, as a shape that can be made solid. Handles M, L, H, V, C, Z and quarter-circle A. */
export function shape(d) {
  const s = new T.Shape(); let x = 0, y = 0; for (const [, op, rest] of d.matchAll(/([MLHVCAZ])([^MLHVCAZ]*)/g)) {
    const n = (rest.match(/-?[\d.]+/g) ?? []).map(Number); if (op === 'M') s.moveTo(x = n[0], y = -n[1]); if (op === 'L') s.lineTo(x = n[0], y = -n[1]); if (op === 'H') s.lineTo(x = n[0], y); if (op === 'V') s.lineTo(x, y = -n[0]); if (op === 'C') for (let i = 0; i < n.length; i += 6) s.bezierCurveTo(n[i], -n[i + 1], n[i + 2], -n[i + 3], x = n[i + 4], y = -n[i + 5]);
    if (op === 'A') { const X = n[5], Y = -n[6], cx = Math.abs(X) > Math.abs(x) ? X : x, cy = Math.abs(Y) > Math.abs(y) ? Y : y, k = .5523; s.bezierCurveTo(lerp(x, cx, k), lerp(y, cy, k), lerp(X, cx, k), lerp(Y, cy, k), X, Y); x = X; y = Y; }
  } return s;
}
/** The mark: a trackpad, and the S a finger draws across it. Made by /model/mark.py. */
export const MARK = ['M-45 -52H7.9C1.7 -48.5 -2.9 -44.7 -6.3 -40.5C-9.7 -36.2 -11.6 -31.5 -12.3 -26.9C-13.0 -22.2 -12.6 -17.7 -11.6 -13.5C-10.6 -9.3 -9.1 -5.2 -7.6 -1.4C-6.0 2.5 -4.4 6.2 -3.2 9.7C-1.9 13.2 -0.9 16.5 -0.5 19.4C-0.2 22.4 -0.3 24.9 -1.1 27.3C-1.9 29.8 -3.4 32.3 -6.3 35.0C-9.2 37.7 -13.6 40.6 -19.9 43.5C-26.2 46.4 -34.3 49.3 -44.7 52.0H-45A31 31 0 0 1 -76 21V-21A31 31 0 0 1 -45 -52Z',
  'M44.7 -52H45A31 31 0 0 1 76 -21V21A31 31 0 0 1 45 52H-7.9C-1.7 48.5 2.9 44.7 6.3 40.5C9.7 36.2 11.6 31.5 12.3 26.9C13.0 22.2 12.6 17.7 11.6 13.5C10.6 9.3 9.1 5.2 7.6 1.4C6.0 -2.5 4.4 -6.2 3.2 -9.7C1.9 -13.2 0.9 -16.5 0.5 -19.4C0.2 -22.4 0.3 -24.9 1.1 -27.3C1.9 -29.8 3.4 -32.3 6.3 -35.0C9.2 -37.7 13.6 -40.6 19.9 -43.5C26.2 -46.4 34.3 -49.3 44.7 -52.0Z'];
