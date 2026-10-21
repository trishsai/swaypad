// How sharp the picture is. Starts in the middle, gets sharper while the device keeps up, and softer only if that really makes it smoother.
const SHARP = [.67, .83, 1, 1.17, 1.34], WINDOW = 45;

export class Pace {
  constructor(set, most) { this.set = set; this.at = 2; this.top = most; this.gaps = []; this.trial = null; this.bottom = 0; }
  move(by) { this.at += by; this.set(SHARP[this.at]); this.gaps = []; this.skip = 6; }
  /** One frame took `gap` milliseconds. `idle` means nobody is scrolling, which is when a change of size goes unseen. */
  frame(gap, idle) {
    if (gap > 120 || gap < 4) return; if (this.skip) return void this.skip--; if (this.gaps.push(gap) < WINDOW) return;
    const m = this.gaps.sort((a, b) => a - b)[WINDOW >> 1], t = this.trial; this.gaps = [];
    if (t?.by < 0 && m > t.was * .88) { this.bottom = this.at + 1; this.trial = null; return this.move(1); }   // softer didn't help: the device is holding the rate itself, as phones do to save power
    if (t?.by > 0 && m > 20) { this.top = this.at - 1; this.trial = null; return this.move(-1); }
    this.trial = null; const by = m > 22 && this.at > this.bottom ? -1 : m < 18 && idle && this.at < this.top ? 1 : 0; if (by) { this.trial = { by, was: m }; this.move(by); }
  }
}
