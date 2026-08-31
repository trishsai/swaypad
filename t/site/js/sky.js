// The first thing to run. It puts the night sky up while everything else is still on its way, and sends the star off once it has arrived.
import worker from 'worker:./sky-worker.js';
import { painter } from './night.js';
import { clock, run, now } from './sky-clock.js';

const root = document.documentElement, canvas = document.querySelector('#sky'), stage = canvas.parentElement, still = matchMedia('(prefers-reduced-motion: reduce)').matches;
const flat = why => { root.classList.remove('live'); root.classList.add('flat'); canvas.remove(); console.info('Showing the still version:', why); };
if (new URLSearchParams(location.search).has('flat')) flat('asked for'); else {
  root.classList.add('live'); const a = canvas.getBoundingClientRect(), b = stage.getBoundingClientRect(), coarse = matchMedia('(pointer: coarse)').matches, small = innerWidth < 820 || coarse && innerWidth < 1000, t0 = now();
  const size = { w: a.width, h: a.height, top: b.top - a.top, view: b.height, small, tall: b.width / b.height < .95, dpr: Math.min(devicePixelRatio || 1, small ? 1.5 : 1.75) }; let go = 0, end = () => {};
  const here = () => { const draw = painter(canvas); if (draw) { const s = run(draw, { size, t0, still }); end = s.stop; send = d => d.go && s.go(d.go); } }; let send = () => {};
  try { const w = new Worker(URL.createObjectURL(new Blob([worker], { type: 'text/javascript' }))), off = canvas.transferControlToOffscreen(); w.postMessage({ canvas: off, size, t0, still }, [off]); send = d => w.postMessage(d); end = () => w.postMessage({ stop: 1 }); } catch { here(); }
  window.sky = {
    flat, clock: () => clock(t0, go), go: () => { go = now(); send({ go }); clearTimeout(late); late = setTimeout(words, 5000); },
    /** Takes the sky down. With `ms` it fades, for the times the opening isn't played. */
    end: (ms = 0) => { clearTimeout(late); if (ms) canvas.animate({ opacity: [1, 0] }, { duration: ms, fill: 'forwards' }); setTimeout(() => { end(); canvas.remove(); }, ms); },
  };
  // On a slow connection nobody should have to wait for the show to read what this is.
  const words = () => { root.dataset.slow = ''; }; let late = setTimeout(words, 3200); document.querySelector('#app').addEventListener('error', () => flat('the scene did not load'));
}
