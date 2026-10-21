// Runs the night sky away from the page's own thread, so it keeps moving while the page is busy.
import { painter } from './night.js';
import { run } from './sky-clock.js';
let sky; onmessage = ({ data: d }) => { if (d.canvas) { const draw = painter(d.canvas); if (!draw) return postMessage('none'); sky = run(draw, d); } if (d.go) sky?.go(d.go); if (d.stop) { sky?.stop(); close(); } };
