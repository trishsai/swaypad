// iPhone Safari cuts everything that is pinned to the window off at its bars, and only lets what scrolls with the page show behind them.
// So two strips scroll with the page. They repeat the top and bottom of the picture and reach out from under it. The picture itself stays pinned and steady.
const UNDER = 160, SPARE = 200;   // how far they reach under the picture, and past the bars for a fast flick

export class Skirt {
  constructor(el, picture) { this.el = el; this.from = picture; [this.top, this.bottom] = [...el.children].map(c => c.getContext('2d', { alpha: false })); this.one = document.createElement('canvas').getContext('2d', { willReadFrequently: true }); this.one.canvas.width = this.one.canvas.height = 1; this.n = 0; }
  size({ w, h, top, view }) {
    Object.assign(this, { w, h, above: top, view, below: h - top - view }); const put = (c, y, tall) => { Object.assign(c.canvas.style, { top: `${y}px`, height: `${tall}px` }); c.canvas.width = Math.round(w); c.canvas.height = Math.round(tall); };
    put(this.top, -top - SPARE, SPARE + top + UNDER); put(this.bottom, view - UNDER, UNDER + this.below + SPARE);
  }
  /** Right after the picture is drawn. `y` is how far into the film the page is scrolled, `most` how far it goes. `busy` while the opening plays. */
  draw(y, most, busy) {
    this.el.style.transform = `translateY(${y}px)`; if (this.n++ % 2) return; const { from, w, h, above, view, below, top, bottom } = this, k = from.width / w, a = above + UNDER, b = UNDER + below, last = from.height;
    top.drawImage(from, 0, 0, from.width, 2, 0, 0, w, SPARE + 1); top.drawImage(from, 0, 0, from.width, a * k, 0, SPARE, w, a);
    bottom.drawImage(from, 0, last - 2, from.width, 2, 0, b - 1, w, SPARE + 1); bottom.drawImage(from, 0, (h - b) * k, from.width, b * k, 0, 0, w, b);
    // Past either end of the page there is only the page's own colour, so that follows the edge it meets.
    const end = y < above ? 0 : y > most - below - SPARE ? last - k * below : -1; if (end < 0 || this.n % (busy ? 8 : 48) !== 1) return;
    this.one.drawImage(from, 0, end ? end - 8 * k : above * k, from.width, 8 * k, 0, 0, 1, 1); const c = [...this.one.getImageData(0, 0, 1, 1).data].slice(0, 3); if (c.some((v, i) => Math.abs(v - (this.said?.[i] ?? 999)) > 2)) { this.said = c; document.documentElement.style.backgroundColor = `rgb(${c})`; }
  }
}
