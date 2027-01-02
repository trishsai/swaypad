// Left alone, the page comes to rest: a showing finger stops after the move it is on, and the picture holds still until someone touches the page again.
export const QUIET = 6000;
let touched = performance.now();
const woke = new Set();
export const since = () => touched;
export const unattended = () => performance.now() - touched > QUIET;
/** `f(event, rested)` on anything the visitor does. `rested` says they had been away long enough for things to stop. */
export const onWake = f => woke.add(f);
for (const on of ['scroll', 'wheel', 'pointermove', 'pointerdown', 'pointerup', 'touchstart', 'touchmove', 'keydown', 'keyup', 'click', 'focusin', 'resize', 'layout', 'visibilitychange'])
  addEventListener(on, e => { const rested = unattended(); touched = performance.now(); for (const f of woke) f(e, rested); }, { passive: true, capture: true });
