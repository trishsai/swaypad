import { STAR } from './star.js';
/** Milliseconds that mean the same on the page and in a worker. */
export const now = () => performance.timeOrigin + performance.now();
/** Before the star is sent off the clock waits, and once it has arrived it waits again for the 3D world. */
export const clock = (t0, go, at = now()) => ({ time: (at - t0) / 1000, t: go ? STAR[0] + Math.max(0, at - go) / 1000 : .2 });
export function run(draw, { size, t0, still }) {
  let go = 0, on = true; const step = () => { if (!on) return; const c = clock(t0, go); draw(size, still ? 0 : c.time, Math.min(c.t, STAR[1] - .015), still ? 1 : Math.min(1, c.time / .7)); if (!still) requestAnimationFrame(step); };
  step(); return { go: at => { go = at; }, stop: () => { on = false; } };
}
