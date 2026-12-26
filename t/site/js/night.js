// Draws the night sky with nothing but WebGL, using the same shader as the last pass of the 3D world, so one can take over from the other without a seam.
import { FINAL } from './shaders.js';
import { star, RISE, cell } from './star.js';

// What three.js puts around that shader: the same tone curve and the same colour space.
const HEAD = `#version 300 es
precision highp float; precision highp sampler2D;
#define varying in
#define texture2D texture
#define SIZE uSize
uniform vec2 uSize; out highp vec4 ink;
#define gl_FragColor ink
vec3 curve(vec3 c){ c*=1.05; float x=min(c.r,min(c.g,c.b)), o=x<.08?x-6.25*x*x:.04; c-=o; float p=max(c.r,max(c.g,c.b)); if(p<.76) return c; float d=.24, n=1.-d*d/(p+d-.76); c*=n/p; return mix(c,vec3(n),1.-1./(.15*(p-n)+1.)); }
vec3 screen(vec3 c){ return mix(pow(c,vec3(.41666))*1.055-.055,c*12.92,vec3(lessThanEqual(c,vec3(.0031308)))); }
`;
export function painter(canvas) {
  const gl = canvas.getContext('webgl2', { alpha: false, antialias: false, depth: false, stencil: false, powerPreference: 'high-performance' }); if (!gl) return null;
  const make = (type, src) => { const s = gl.createShader(type); gl.shaderSource(s, src); gl.compileShader(s); return s; }, p = gl.createProgram();
  gl.attachShader(p, make(gl.VERTEX_SHADER, '#version 300 es\nout vec2 v; void main(){ v=vec2(gl_VertexID==1?2.:0.,gl_VertexID==2?2.:0.); gl_Position=vec4(v*2.-1.,0.,1.); }'));
  gl.attachShader(p, make(gl.FRAGMENT_SHADER, HEAD + FINAL.fragmentShader.replace('#include <tonemapping_fragment>', 'gl_FragColor.rgb=curve(gl_FragColor.rgb);').replace('#include <colorspace_fragment>', 'gl_FragColor.rgb=screen(gl_FragColor.rgb);')));
  gl.linkProgram(p); if (!gl.getProgramParameter(p, gl.LINK_STATUS)) { console.warn('The sky did not compile', gl.getProgramInfoLog(p)); return null; } gl.useProgram(p);
  gl.bindTexture(gl.TEXTURE_2D, gl.createTexture()); gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, 1, 1, 0, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array(4)); for (const k of [gl.TEXTURE_MIN_FILTER, gl.TEXTURE_MAG_FILTER]) gl.texParameteri(gl.TEXTURE_2D, k, gl.NEAREST);
  const at = {}, set = (k, ...v) => gl[`uniform${v.length}f`](at[k] ??= gl.getUniformLocation(p, k), ...v);
  /** `s` is the window as the 3D world sees it. `time` moves the sky, `t` is the opening's clock, `up` how much of the sky has lit up. */
  return (s, time, t, up) => {
    const W = Math.round(s.w * s.dpr), H = Math.round(s.h * s.dpr); if (canvas.width !== W || canvas.height !== H) { canvas.width = W; canvas.height = H; } gl.viewport(0, 0, W, H);
    const A = s.w / s.h, y = 1 - (s.top + s.view * (.5 + RISE(s.tall))) / s.h, q = star(t, s.tall);
    set('uSize', W, H); set('uTime', time); set('uAspect', A); set('uFade', 1); set('uDots', cell(s.small, s.dpr), 1, 1, up); set('uBody', 1, .05, 1, 1); set('uHit', .5, y, 0, 0); set('uStar', .5 * A + q.from[0], y + q.from[1], q.at, q.tail); set('uWake', q.since, -1); gl.drawArrays(gl.TRIANGLES, 0, 3);
  };
}
