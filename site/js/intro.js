// The opening. A star crosses an evening sky, bursts, and leaves the logo behind. The logo lies down, its tile spreads into the lid of a MacBook, and the MacBook turns round and opens into the first scene.
// Everything here is a function of one clock, so it can be paused, hurried or played again.
import { lerp, ease, seg } from './kit.js';
import { mixPose } from './world.js';

const STAR = [.28, .98], FORM = [.96, 1.62], LAND = [1.98, 2.78], TURN = [3.72, 5.32];
/** Seconds until the first scene has fully taken over, when its words may come in, and when the name is on screen. */
export const LENGTH = 5.87, WORDS = 4.82, NAME = [2.62, 3.42, 3.82, 4.27];

const norm = v => { const l = Math.hypot(...v); return v.map(x => x / l); }, cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
/** Looking down at the closed lid. The laptop has its back to us, which is the way round the logo reads. */
const above = tall => { const d = tall ? 176 : 74, dir = norm([0, 48, 34]); return { pos: dir.map(v => v * d), look: [0, 0, 0], fov: 30, shift: [0, tall ? .03 : .075], sway: 1.2, scrim: [0, 0, 0, 0] }; };

/** The first scene, `t` seconds into the opening. */
export function opening(hero, t, tall) {
  const top = above(tall), out = norm(top.pos), right = norm(cross([0, 1, 0], out)), up = cross(out, right), burst = t - STAR[1], hit = t - LAND[1] + .06, turn = ease(seg(t, ...TURN));
  const form = seg(t, ...FORM), l = seg(t, ...LAND), land = ease(l), wave = hit > 0 ? Math.exp(-hit * 3.4) * Math.sin(hit * 9.5) : 0, dip = -wave * 3.4 * (1 - turn), fly = s => seg(s, ...STAR) ** 1.12;
  const small = 1.75, big = tall ? 3.1 : 2.75, pop = 1 + .16 * Math.exp(-Math.max(0, burst) * 4.2) * Math.sin(Math.max(0, burst) * 11);
  return { ...hero, pal: ['sky', hero.pal[0], ease(seg(t, TURN[0] + .35, LENGTH - .45))], lid: ease(seg(t, TURN[0] + .3, TURN[1] + .1)), pose: mixPose({ ...top, pos: top.pos.map(v => v * lerp(1, .80, ease(seg(hit, -.1, 1.25)))) }, hero.pose, turn), logo: small,
    fall: { at: [0, dip, 0], pitch: wave * .10, yaw: Math.PI * (1 - turn), roll: -wave * .04 },
    logoIn: l < 1 ? { form, land, spread: ease(seg(l, .04, .62)), axes: [right, up, out], size: Math.exp(lerp(Math.log(big), Math.log(small), ease(seg(l, 0, .82)))) * pop, lift: Math.sin(Math.PI * land) * 5, spin: (1 - ease(seg(form, 0, 1))) * -2.5 + .10 * Math.sin(Math.max(0, burst) * 1.9) * (1 - land) } : null,
    lamp: 1 + 1.9 * seg(hit, .05, .4) * (1 - seg(hit, .4, 1.3)),
    dots: { up: seg(t, 0, .7), sky: 1 - seg(t, TURN[0] + .25, LENGTH - .1), logo: 1 - ease(seg(form, .30, .95)), coarse: form > 0 && form < .42 ? 2 : 1, scatter: .05 * (1 - seg(form, 0, .6)),
      body: l < 1 ? (form < 1 ? 1 - ease(seg(form, .34, 1)) : ease(seg(l, .06, .46))) : 1 - ease(seg(hit, .04, .62)), dusk: burst < 0 ? 1 : 1 - seg(burst, .15, .95), far: burst > 0 ? burst * 1.7 : -1,
      star: { from: tall ? [.52, .92] : [1.12, .62], at: fly(t), tail: fly(t - .30), since: t - STAR[1] }, ring: Math.max(0, hit > 0 ? hit * 1.05 : burst * 1.3), hit: hit > 0 ? .7 * Math.exp(-hit * 2.1) : burst > 0 ? .9 * Math.exp(-burst * 2.6) : 0 } };
}
