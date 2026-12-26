// iPhone Safari cuts everything that is pinned to the window off at its bars, and only lets what scrolls with the page show behind them.
// So two strips scroll with the page. They repeat the top and bottom of the picture and reach out from under it. The picture itself stays pinned and steady.
const UNDER = 240, SPARE = 320;   // how far they reach under the picture, and past the bars for a fast flick

// The colour along the top edge through the opening, and the one most scenes have at the edges. Measured from the picture: reading it back live makes Safari stop for a tenth of a second.
const TOP = [[0, 68, 24, 183], [.98, 79, 29, 196], [1.35, 131, 96, 234], [3.9, 134, 100, 239], [4.2, 128, 96, 236], [4.5, 127, 95, 196], [4.8, 78, 32, 155], [5.1, 67, 14, 144], [5.87, 69, 17, 146]], END = 'rgb(74, 24, 152)';
const tint = t => { const i = TOP.findIndex(k => k[0] > t); if (i < 0) return `rgb(${TOP.at(-1).slice(1).join(', ')})`; const a = TOP[i - 1], b = TOP[i], f = (t - a[0]) / (b[0] - a[0]); return `rgb(${[1, 2, 3].map(n => Math.round(a[n] + (b[n] - a[n]) * f)).join(', ')})`; };

export class Skirt {
  constructor(el, picture) { this.el = el; this.from = picture; [this.top, this.bottom] = [...el.children].map(c => c.getContext('2d', { alpha: false })); this.n = 0; }
  /** Safari 26.4 and later move them with the scrolling itself (`ride` in site.css). Elsewhere it is done here, a frame behind. */
  get rides() { return this.rides_ ??= CSS.supports('animation-timeline: scroll()') && getComputedStyle(this.el).animationName === 'ride'; }
  size({ w, h, top, view }) {
    Object.assign(this, { w, h, above: top, view, below: h - top - view }); const put = (c, y, tall) => { Object.assign(c.canvas.style, { top: `${y}px`, height: `${tall}px` }); c.canvas.width = Math.round(w); c.canvas.height = Math.round(tall); };
    this.n = 0; put(this.top, -top - SPARE, SPARE + top + UNDER); put(this.bottom, view - UNDER, UNDER + this.below + SPARE);
  }
  /** Right after the picture is drawn. `y` is how far into the film the page is scrolled. `intro` is the opening's clock while it plays. */
  draw(y, intro) {
    if (!this.rides) this.el.style.transform = `translateY(${y}px)`; if (this.n++ % 2) return; const { from, w, h, above, view, below, top, bottom } = this, k = from.width / w, a = above + UNDER, b = UNDER + below, last = from.height;
    top.drawImage(from, 0, 0, from.width, 2, 0, 0, w, SPARE + 1); top.drawImage(from, 0, 0, from.width, a * k, 0, SPARE, w, a);
    bottom.drawImage(from, 0, last - 2, from.width, 2, 0, b - 1, w, SPARE + 1); bottom.drawImage(from, 0, (h - b) * k, from.width, b * k, 0, 0, w, b);
    // Past either end of the page there is only the page's own colour, so that follows the edge it meets.
    const says = y < above ? tint(intro ?? 9) : END; if (says !== this.said) document.documentElement.style.backgroundColor = this.said = says;
  }
}
