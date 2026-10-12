// The opening. A sky made of small squares; something bright falls out of it, turns out to be a MacBook, shows its logo, then turns round and opens into the first scene.
// Everything here is a function of one clock, so it can be paused, hurried or played again.
import { clamp, lerp, ease, seg } from './kit.js';
import { mixPose } from './world.js';

const FALL = [.35, 1.7], TURN = [2.85, 4.45];
/** Seconds until the first scene has fully taken over, and when its words may come in. */
export const LENGTH = 5, WORDS = 3.95;

const norm = v => { const l = Math.hypot(...v); return v.map(x => x / l); }, cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
/** Looking down at the closed lid. The laptop has its back to us, which is the way round the logo reads. */
const above = tall => { const d = tall ? 150 : 74, dir = norm([0, 48, 34]); return { pos: dir.map(v => v * d), look: [0, 0, 0], fov: 30, shift: [0, tall ? .03 : .075], sway: 1.2, scrim: [0, 0, 0, 0] }; };

/** The first scene, `t` seconds into the opening. */
export function opening(hero, t, tall) {
  const top = above(tall), out = norm(top.pos), right = norm(cross([0, 1, 0], out)), up = cross(out, right), f = seg(t, ...FALL), left = (1 - f) ** 1.25, hit = t - FALL[1], turn = ease(seg(t, ...TURN));
  // From far off, high on the right, straight at the middle of the picture.
  const from = right.map((r, i) => r * (tall ? 34 : 92) + up[i] * (tall ? 96 : 74) - out[i] * 225), wave = hit > 0 ? Math.exp(-hit * 3.4) * Math.sin(hit * 9.5) : 0, dip = -wave * 4.2 * (1 - turn);
  return { ...hero, lid: ease(seg(t, TURN[0] + .3, TURN[1] + .1)), pose: mixPose({ ...top, pos: top.pos.map(v => v * lerp(1, .80, ease(seg(hit, -.1, 1.25)))) }, hero.pose, turn), logo: 1.75,
    fall: { at: from.map((v, i) => v * left + (i === 1 ? dip : 0)), pitch: left * 2.2 + wave * .12, size: lerp(.10, 1, seg(f, 0, .8) ** 1.5), yaw: Math.PI * (1 - turn) - left * 3.4, roll: left * 1.1 - wave * .05 },
    lamp: lerp(.10, 1, ease(seg(hit, .02, .5))) + 1.9 * seg(hit, .05, .4) * (1 - seg(hit, .4, 1.3)),
    dots: { up: seg(t, 0, .8), sky: 1 - seg(t, TURN[0] + .25, LENGTH - .1), body: 1 - ease(seg(hit, -.08, .5)), coarse: hit < -.35 ? 3 : hit < 0 ? 2 : 1, scatter: .20 * seg(f, .15, .6) * (1 - f) ** 1.2 + .010 * (1 - f), tail: f > 0 && f < 1 ? .62 * seg(f, 0, .3) * (1 - f) ** .5 : 0, star: clamp(1 - f * 1.2) * seg(f, 0, .12), ring: Math.max(0, hit) * 1.05, hit: hit > 0 ? Math.exp(-hit * 1.9) : 0 } };
}
