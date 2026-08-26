// The first second of the opening: when the star flies, and from where. The night behind it is drawn twice, by a worker while the page loads and by the 3D world after that, and both read this.
export const STAR = [.28, .98];
const fly = s => Math.min(1, Math.max(0, (s - STAR[0]) / (STAR[1] - STAR[0]))) ** 1.12;
export const star = (t, tall) => ({ from: tall ? [.52, .92] : [1.12, .62], at: fly(t), tail: fly(t - .30), since: t - STAR[1] });
/** How far above the middle of the window the logo lands. */
export const RISE = tall => tall ? .03 : .075;
/** One square of the sky, in canvas pixels. */
export const cell = (small, dpr) => Math.max(2, Math.round((small ? 4 : 5.5) * dpr));
