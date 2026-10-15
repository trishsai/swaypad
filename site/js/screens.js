// What the laptop shows. Six small apps drawn for this page, each answering to the shortcuts in its layout.
// Names, sessions, files and numbers in them are made up. The layouts are real.
import { text, glyph, box, drawPad, INK, LILAC, CORAL, FONT, MONO } from './pad.js';
export const SW = 1600, SH = 1000;
const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v)), mod = (n, m) => (n % m + m) % m;
const DIM = '#a793c4', LINE = 'rgba(214,190,255,.12)', MINT = '#9fe3c8', PINK = '#e79bd8';

/** Values that glide to where they were told to go. */
class Glide {
  constructor(v) { this.at = { ...v }; this.to = { ...v }; }
  tick(dt, k = 13) { let moving = false; for (const n in this.to) { const d = this.to[n] - this.at[n]; if (Math.abs(d) > .0008) { this.at[n] += d * (1 - Math.exp(-dt * k)); moving = true; } else this.at[n] = this.to[n]; } return moving; }
  snap() { Object.assign(this.at, this.to); }
}
const shared = { volume: .42, brightness: .8 };

class App {
  constructor(id, name, start = {}) { this.id = id; this.name = name; this.g = new Glide(start); this.profile = null; this.flash = null; this.tone = ['#4b0b6b', '#c169ce']; }
  value(k) { return shared[k]; } set(k, v) { shared[k] = v; }
  /** Runs a control by the name the layout gives it. */
  run(c) { if (!c) return; this.last = c; this.act(c.label); }
  act() {} back() {}
  tick(dt) { return this.g.tick(dt); }
}

// ---------------------------------------------------------------- pieces
function wallpaper(c) {
  c.raw = true; const g = c.createLinearGradient(0, 0, SW, SH); g.addColorStop(0, '#d9ccfb'); g.addColorStop(.5, '#f3eaf8'); g.addColorStop(1, '#ffd9cd'); c.fillStyle = g; c.fillRect(0, 0, SW, SH); c.save(); c.translate(SW / 2, SH / 2); c.rotate(-.24); for (const [y, h, col, al] of [[-470, 300, '#a98af2', .75], [-120, 250, '#fff', .9], [80, 330, '#e6a6d6', .55], [330, 300, '#ff9c8c', .6]]) { const q = c.createLinearGradient(0, y, 0, y + h); q.addColorStop(0, 'rgba(255,255,255,0)'); q.addColorStop(.78, col); q.addColorStop(.88, '#fff'); q.addColorStop(1, 'rgba(255,255,255,0)'); c.globalAlpha = al; c.fillStyle = q; c.fillRect(-SW, y, SW * 2, h); } c.restore(); c.globalAlpha = 1; c.raw = false;
}
function menubar(c, app, menus = ['File', 'Edit', 'View', 'Window']) {
  c.fillStyle = 'rgba(255,255,255,.7)'; c.fillRect(0, 0, SW, 44); box(c, 26, 14, 16, 16, 5, INK); let x = 62 + text(c, app, 62, 23, 21, { weight: 650 }) + 26;
  for (const m of menus) x += text(c, m, x, 23, 21, { alpha: .8 }) + 24;
  text(c, '9:41', SW - 28, 23, 21, { align: 'right' }); glyph(c, 'volume', SW - 168, 22, 24); text(c, `${Math.round(shared.volume * 100)}%`, SW - 148, 23, 21, { alpha: .85 });
}
function frame(c, x, y, w, h, fill = '#170826') { c.save(); c.shadowColor = 'rgba(5,0,12,.6)'; c.shadowBlur = 60; c.shadowOffsetY = 26; box(c, x, y, w, h, 20, fill); c.restore(); c.strokeStyle = 'rgba(220,196,255,.16)'; c.lineWidth = 1.5; c.beginPath(); c.roundRect(x, y, w, h, 20); c.stroke(); for (let i = 0; i < 3; i++) { c.fillStyle = 'rgba(214,190,255,.28)'; c.beginPath(); c.arc(x + 28 + i * 24, y + 28, 7, 0, 7); c.fill(); } }
const clip = (c, x, y, w, h, r, f) => { c.save(); c.beginPath(); c.roundRect(x, y, w, h, r); c.clip(); f(); c.restore(); };
function tabsRow(c, names, at, x, y, w, h = 46) { const tw = w / names.length; box(c, x + at * tw + 3, y + 3, tw - 6, h - 6, 11, 'rgba(214,190,255,.17)'); names.forEach((n, i) => text(c, n, x + (i + .5) * tw, y + h / 2 + 1, 19, { align: 'center', alpha: .55 + .45 * (1 - clamp(Math.abs(i - at))), max: tw - 30 })); }

// ---------------------------------------------------------------- the desktop, for the layout that works everywhere
class Desk extends App {
  constructor() { super('system', 'Music', { x: .23, y: .16, w: .54, h: .6, track: 0, dim: 0 }); this.track = 0; this.playing = true; this.tone = ['#4b0b6b', '#c169ce']; this.songs = [['Low Tide', 'The Orchard Tapes'], ['Harbour Light', 'The Orchard Tapes'], ['Slow Ferry', 'The Orchard Tapes']]; }
  act(l) { const t = this.g.to; if (l === 'Next track') this.track = mod(this.track + 1, 3); if (l === 'Previous track') this.track = mod(this.track - 1, 3); if (l === 'Play or pause') this.playing = !this.playing; if (l === 'Left half') Object.assign(t, { x: .01, y: .06, w: .485, h: .92 }); if (l === 'Right half') Object.assign(t, { x: .505, y: .06, w: .485, h: .92 }); if (l === 'Fill screen') Object.assign(t, { x: .01, y: .06, w: .98, h: .92 }); t.track = this.track; }
  back() { Object.assign(this.g.to, { x: .23, y: .16, w: .54, h: .6 }); }
  draw(c, now) {
    wallpaper(c); menubar(c, 'Music', ['File', 'Edit', 'Song', 'View']); const { x, y, w, h, track } = this.g.at, X = x * SW, Y = y * SH, W = w * SW, H = h * SH; this.song(c, X, Y, W, H, track, now);
  }
  /** The music window, wherever it is. */
  song(c, X, Y, W, H, track, now, fill = 'rgba(24,8,40,.94)') {
    frame(c, X, Y, W, H, fill);
    clip(c, X, Y, W, H, 20, () => {
      const s = Math.min(H * .52, W * .36), ax = X + 56, ay = Y + H * .46 - s / 2;
      clip(c, ax, ay, s, s, 22, () => { const g = c.createLinearGradient(ax, ay, ax + s, ay + s); g.addColorStop(0, '#ff8a80'); g.addColorStop(.5, '#c169ce'); g.addColorStop(1, '#2b0f6b'); c.fillStyle = g; c.fillRect(ax, ay, s, s); for (let i = 0; i < 9; i++) { c.strokeStyle = `rgba(255,240,255,${.5 - i * .045})`; c.lineWidth = 3; c.beginPath(); for (let k = 0; k <= 40; k++) { const px = ax + s * k / 40, py = ay + s * (.32 + i * .075) + Math.sin(k * .19 + i * .6 + (this.playing ? now * .0009 : 0)) * s * .045; k ? c.lineTo(px, py) : c.moveTo(px, py); } c.stroke(); } });
      const tx = ax + s + 48, i = Math.round(track), [n, by] = this.songs[mod(i, 3)]; text(c, n, tx, ay + 40, 44, { weight: 600, max: W - s - 150, track: -1 }); text(c, by, tx, ay + 86, 23, { color: DIM, max: W - s - 150 });
      const bw = X + W - 56 - tx, by2 = ay + s - 66, p = .28 + (this.playing ? (now * .00001) % .4 : .1); box(c, tx, by2, bw, 6, 3, 'rgba(214,190,255,.2)'); box(c, tx, by2, bw * p, 6, 3, INK);
      glyph(c, 'prev', tx + 16, by2 + 44, 30); glyph(c, this.playing ? 'pause' : 'plain', tx + 76, by2 + 44, 34); glyph(c, 'next', tx + 136, by2 + 44, 30);
    });
  }
}

/** The same desktop with its windows taken off it, so they can stand in front of the glass. */
class Room extends Desk {
  constructor() {
    super(); this.id = 'room'; this.ownGuide = true; this.windows = [
      { id: 'notes', x: .055, y: .10, w: 620, h: 560, z: 1.0, draw: (c, W, H) => { frame(c, 0, 0, W, H, '#28103f'); text(c, 'Boat list', 48, 104, 40, { weight: 600, track: -1 }); ['New rope for the tender', 'Two tins of antifoul', 'Ask about the mooring', 'Fix the bilge switch', 'Charge the handheld'].forEach((l, i) => { box(c, 48, 152 + i * 70, 30, 30, 9, i < 2 ? LILAC : 'rgba(214,190,255,.16)'); if (i < 2) { c.strokeStyle = '#260435'; c.lineWidth = 3.6; c.lineCap = c.lineJoin = 'round'; c.beginPath(); c.moveTo(56, 168 + i * 70); c.lineTo(61, 173 + i * 70); c.lineTo(70, 161 + i * 70); c.stroke(); } text(c, l, 98, 168 + i * 70, 25, { alpha: i < 2 ? .55 : 1 }); }); } },
      { id: 'page', x: .47, y: .28, w: 800, h: 610, z: 2.6, draw: (c, W, H) => { frame(c, 0, 0, W, H, '#190a2a'); box(c, W / 2 - 170, 12, 340, 34, 11, 'rgba(214,190,255,.1)'); text(c, 'tides.example', W / 2, 30, 17, { align: 'center', alpha: .8 }); clip(c, 1, 58, W - 2, H - 59, [0, 0, 20, 20], () => { c.fillStyle = '#f3eafc'; c.fillRect(0, 58, W, H); const g = c.createLinearGradient(0, 0, W, 260); g.addColorStop(0, '#7f6bff'); g.addColorStop(1, '#f6d3e6'); c.fillStyle = g; c.fillRect(0, 58, W, 190); c.strokeStyle = 'rgba(255,255,255,.7)'; c.lineWidth = 3; for (let k = 0; k < 4; k++) { c.beginPath(); for (let n = 0; n <= 50; n++) { const px = W * n / 50, py = 118 + k * 30 + Math.sin(n * .3 + k) * 13; n ? c.lineTo(px, py) : c.moveTo(px, py); } c.stroke(); } text(c, 'Tide tables', 54, 318, 48, { color: '#260435', weight: 600, track: -1.2 }); text(c, 'High water at the harbour is 06:12 and 18:40.', 54, 380, 22, { color: '#260435' }); for (let k = 0; k < 4; k++) box(c, 54, 430 + k * 34, [600, 560, 620, 330][k], 12, 6, 'rgba(75,11,107,.13)'); }); } },
      { id: 'music', w: 864, h: 600, draw: (c, W, H, now) => this.song(c, 0, 0, W, H, this.g.at.track, now, '#33124f') }];
  }
  draw(c) { wallpaper(c); menubar(c, 'Music', ['File', 'Edit', 'Song', 'View']); }
}

// ---------------------------------------------------------------- a browser
class Browser extends App {
  constructor() { super('safari', 'Safari', { tab: 0, zoom: 1, dir: 0 }); this.tab = 0; this.tone = ['#2a1a7a', '#c7adfa']; this.pages = [['Tide tables', 'High water at the harbour is 06:12 and 18:40.', 'Low water is 12:26. Springs on Thursday, so expect the slipway to be covered for two hours either side.', '#7f6bff'], ['Kiln notes', 'Bisque to 1000 degrees, slowly.', 'The blue glaze ran again above 1240. Next time a thinner coat, and the lower shelf.', '#ff8a80'], ['Rye bread', '500 g rye, 400 g water, 100 g starter, 10 g salt.', 'Rest it overnight. Bake hot for fifteen minutes, then turn it down.', '#e79bd8']]; }
  act(l) { if (l === 'Next tab') this.tab = Math.min(2, this.tab + 1); if (l === 'Previous tab') this.tab = Math.max(0, this.tab - 1); if (l === 'Zoom in') this.g.to.zoom = clamp(this.g.to.zoom + .12, .7, 2); if (l === 'Zoom out') this.g.to.zoom = clamp(this.g.to.zoom - .12, .7, 2); this.g.to.tab = this.tab; }
  back() { this.tab = 0; Object.assign(this.g.to, { tab: 0, zoom: 1 }); }
  draw(c) {
    wallpaper(c); menubar(c, 'Safari', ['File', 'Edit', 'View', 'History']); const X = 120, Y = 88, W = SW - 240, H = 830, { tab, zoom } = this.g.at; frame(c, X, Y, W, H, '#190a2a');
    box(c, X + W / 2 - 260, Y + 12, 520, 36, 12, 'rgba(214,190,255,.1)'); text(c, ['tides.example', 'kiln.example/notes', 'bread.example/rye'][Math.round(tab)], X + W / 2, Y + 31, 18, { align: 'center', alpha: .8 }); tabsRow(c, this.pages.map(p => p[0]), tab, X + 14, Y + 60, W - 28);
    clip(c, X + 1, Y + 118, W - 2, H - 119, [0, 0, 20, 20], () => this.pages.forEach(([t, a, b, col], i) => {
      const o = (i - tab) * W; if (Math.abs(o) >= W) return; c.save(); c.translate(X + o, Y + 118); c.fillStyle = '#f3eafc'; c.fillRect(0, 0, W, H); c.scale(zoom, zoom);
      const g = c.createLinearGradient(0, 0, W / zoom, 300); g.addColorStop(0, col); g.addColorStop(1, '#f6d3e6'); c.fillStyle = g; c.fillRect(0, 0, W / zoom, 240);
      c.strokeStyle = 'rgba(255,255,255,.7)'; c.lineWidth = 4; for (let k = 0; k < 4; k++) { c.beginPath(); for (let n = 0; n <= 60; n++) { const px = W * n / 60, py = 90 + k * 40 + Math.sin(n * .3 + k + i * 2) * 18; n ? c.lineTo(px, py) : c.moveTo(px, py); } c.stroke(); }
      text(c, t, 90, 320, 62, { color: '#260435', weight: 600, track: -1.5 }); text(c, a, 90, 402, 28, { color: '#260435' }); wrap(c, b, 90, 452, 26, 820, '#5c3a75'); for (let k = 0; k < 4; k++) box(c, 90, 590 + k * 40, [760, 700, 780, 420][k], 14, 7, 'rgba(75,11,107,.13)'); c.restore();
    }));
  }
}
export function wrap(c, s, x, y, size, max, color, o = {}) { c.save(); c.font = `${o.weight ?? 450} ${size}px ${o.mono ? MONO : FONT}`; const lines = []; let l = ''; for (const w of s.split(' ')) { if (c.measureText(l + w).width > max && l) { lines.push(l.trim()); l = ''; } l += w + ' '; } lines.push(l.trim()); c.restore(); lines.forEach((t, i) => text(c, t, x, y + i * size * 1.42, size, { color, weight: 450, ...o })); return lines.length * size * 1.42; }

// ---------------------------------------------------------------- T3 Code
class T3 extends App {
  constructor() {
    super('t3code', 'T3 Code', { thread: 0, side: 1, right: 0, term: 0, wide: 0, zoom: 1, find: 0 }); this.i = 0; this.tone = ['#6b1a7a', '#e0729a'];
    this.threads = [['Tide chart scale', 'Working', 'The chart clips above 5 m. Can you make the scale follow the data?', 'The scale was fixed at 100. I tied it to the highest reading and kept a little headroom, so spring tides stay inside the frame.', 'scale.ts', 18, 6], ['Add offline mode', 'Finished', 'Keep the last week of readings on the device.', 'Readings are cached for seven days and shown with their age. The app opens without a connection now.', 'cache.ts', 84, 12], ['Fix the flaky test', 'Finished', 'harbour.test.ts fails about one run in ten.', 'It read the clock twice around midnight. The test now takes one time and passes it through.', 'harbour.test.ts', 9, 14], ['Rename the package', 'Finished', 'Call it tidewater everywhere.', 'Renamed in 14 files, and the old name still resolves until the next major version.', 'package.json', 31, 31]];
  }
  act(l) { const t = this.g.to; if (l === 'Next thread') this.i = Math.min(3, this.i + 1); if (l === 'Previous thread') this.i = Math.max(0, this.i - 1); if (l === 'Terminal') t.term = 1 - t.term; if (l === 'Sidebar') t.side = 1 - t.side; if (l === 'Right panel') t.right = 1 - t.right; if (l === 'Expand right panel') { t.wide = 1 - t.wide; t.right = 1; } if (l === 'Zoom in') t.zoom = clamp(t.zoom + .08, .8, 1.6); if (l === 'Zoom out') t.zoom = clamp(t.zoom - .08, .8, 1.6); if (l === 'Go to file') t.find = 1 - t.find; t.thread = this.i; }
  back() { this.i = 0; Object.assign(this.g.to, { thread: 0, side: 1, right: 0, term: 0, wide: 0, zoom: 1, find: 0 }); }
  draw(c, now) {
    wallpaper(c); menubar(c, 'T3 Code', ['File', 'Edit', 'View', 'Window']); const X = 60, Y = 78, W = SW - 120, H = 880, a = this.g.at, sw = 300 * a.side, rw = (W - sw) * (.42 + .3 * a.wide) * a.right, mw = W - sw - rw, th = 250 * a.term; frame(c, X, Y, W, H, '#150622');
    clip(c, X, Y, W, H, 20, () => {
      // threads
      c.save(); c.translate(X - 300 * (1 - a.side), Y); c.fillStyle = 'rgba(214,190,255,.05)'; c.fillRect(0, 0, 300, H); text(c, 'tidewater', 26, 86, 20, { weight: 650 }); box(c, 14, 118 + a.thread * 74, 272, 66, 13, 'rgba(214,190,255,.14)');
      this.threads.forEach(([n, s], i) => { text(c, n, 32, 141 + i * 74, 20, { max: 220, alpha: .6 + .4 * (1 - clamp(Math.abs(i - a.thread))) }); const busy = s === 'Working'; c.fillStyle = busy ? LILAC : MINT; c.globalAlpha = busy ? .55 + .45 * Math.sin(now * .005) : 1; c.beginPath(); c.arc(38, 167 + i * 74, 4.5, 0, 7); c.fill(); c.globalAlpha = 1; text(c, s, 52, 167 + i * 74, 16, { color: DIM }); }); c.restore();
      // the conversation, one column per thread
      clip(c, X + sw, Y, mw, H - th, 0, () => this.threads.forEach(([n, , q, r, f, add, del], i) => {
        const o = (i - a.thread) * (H - th); if (Math.abs(o) >= H) return; const cw = Math.min(760, mw - 100), x = X + sw + (mw - cw) / 2, y = Y + o, z = a.zoom; text(c, n, x, y + 40, 21, { weight: 650 });
        const qh = 60 * z + 26; box(c, x + cw * .16, y + 104, cw * .84, qh, 20, 'rgba(193,105,206,.24)'); wrap(c, q, x + cw * .16 + 26, y + 104 + 34, 21 * z, cw * .84 - 52, INK);
        const h2 = wrap(c, r, x, y + 104 + qh + 56, 21 * z, cw, '#e9dcfb'); const fy = y + 104 + qh + 56 + h2 + 14; box(c, x, fy, cw, 66, 14, 'rgba(214,190,255,.08)'); glyph(c, 'file', x + 34, fy + 33, 26); text(c, f, x + 62, fy + 34, 20, { mono: true }); text(c, `+${add}`, x + cw - 100, fy + 34, 19, { color: MINT, align: 'right' }); text(c, `−${del}`, x + cw - 28, fy + 34, 19, { color: CORAL, align: 'right' });
        for (let k = 0; k < 3; k++) box(c, x, fy + 102 + k * 34, cw * [.94, .86, .5][k], 12, 6, 'rgba(214,190,255,.09)');
        const by = Y + H - th - 112; if (!i || o === 0) { box(c, x, by, cw, 84, 20, '#251036'); c.strokeStyle = LINE; c.stroke(); text(c, 'Ask for a change', x + 28, by + 42, 21, { color: DIM }); box(c, x + cw - 64, by + 20, 44, 44, 14, LILAC); glyph(c, 'top', x + cw - 42, by + 42, 24, { color: '#260435' }); }
      }));
      // changed files
      if (a.right > .01) { const x = X + W - rw; clip(c, x, Y, rw, H, 0, () => { c.fillStyle = '#1b0a2b'; c.fillRect(x, Y, rw, H); c.fillStyle = LINE; c.fillRect(x, Y, 2, H); const [, , , , f, add, del] = this.threads[Math.round(a.thread)]; text(c, 'Changes', x + 30, Y + 40, 21, { weight: 650 }); text(c, `+${add} −${del}`, x + 142, Y + 41, 18, { color: DIM }); text(c, f, x + 30, Y + 92, 19, { mono: true }); const L = ['  const top = max(readings)', '- const scale = 100', '+ const scale = top * 1.08', '  return (h) =>', '-   h / maxHeight * scale', '+   (h / scale) * frame.height', '  }', '', '+ export const headroom = .08']; L.forEach((l, i) => { const y = Y + 146 + i * 42, k = l[0]; if (k === '+' || k === '-') { c.fillStyle = k === '+' ? 'rgba(159,227,200,.13)' : 'rgba(255,138,128,.14)'; c.fillRect(x + 2, y - 21, rw, 42); } text(c, l, x + 30, y, 19, { mono: true, color: k === '+' ? MINT : k === '-' ? CORAL : '#d8c6ee' }); }); }); }
      // terminal drawer
      if (th > 1) { const y = Y + H - th; c.fillStyle = '#0e0318'; c.fillRect(X + sw, y, mw, th); c.fillStyle = LINE; c.fillRect(X + sw, y, mw, 2); ['$ npm test', '  tides.test.ts    12 passed', '  scale.test.ts     6 passed', '$ '].forEach((l, i) => text(c, l, X + sw + 40, y + 42 + i * 38, 20, { mono: true, color: i === 1 || i === 2 ? MINT : INK })); if (now % 1000 < 500) box(c, X + sw + 66, y + 145, 11, 24, 2, LILAC); }
      if (a.find > .01) { c.globalAlpha = a.find; const x = X + W / 2 - 340, y = Y + 130 - 14 * (1 - a.find); c.save(); c.shadowColor = 'rgba(5,0,12,.7)'; c.shadowBlur = 50; box(c, x, y, 680, 290, 22, '#2a1240'); c.restore(); glyph(c, 'search', x + 42, y + 42, 26); text(c, 'scale', x + 74, y + 43, 24); ['scale.ts', 'scale.test.ts', 'chart/scaleBar.tsx'].forEach((f, i) => { if (!i) box(c, x + 14, y + 84, 652, 58, 13, 'rgba(214,190,255,.14)'); text(c, f, x + 42, y + 114 + i * 60, 21, { mono: true }); }); c.globalAlpha = 1; }
    });
  }
}

// ---------------------------------------------------------------- terminals
class Term extends App {
  constructor(id, name, tabs) { super(id, name, { tab: 0, size: 1, scroll: 0, split: 0, mark: 0 }); this.names = tabs; this.tab = 0; }
  common(l) { const t = this.g.to; if (l === 'Next tab') this.tab = Math.min(this.names.length - 1, this.tab + 1); if (l === 'Previous tab') this.tab = Math.max(0, this.tab - 1); if (l === 'Bigger text') t.size = clamp(t.size + .09, .75, 1.7); if (l === 'Smaller text') t.size = clamp(t.size - .09, .75, 1.7); t.tab = this.tab; }
  shell(c, title) { menubar(c, 'Terminal', ['Shell', 'Edit', 'View', 'Window']); const X = 90, Y = 84, W = SW - 180, H = 860; frame(c, X, Y, W, H, '#10031c'); text(c, title, X + W / 2, Y + 29, 18, { align: 'center', alpha: .6 }); tabsRow(c, this.names, this.g.at.tab, X + 14, Y + 54, W - 28, 44); return { X, Y: Y + 110, W, H: H - 110 }; }
}
class Shell extends Term {
  constructor() {
    super('terminal', 'Terminal', ['tidewater', 'server', 'logs']); this.tone = ['#260435', '#a950b7']; this.mark = 5;
    this.lines = ['$ git pull', 'Already up to date.', '$ npm test', 'tides.test.ts     12 passed', 'scale.test.ts      6 passed', 'harbour.test.ts    9 passed', '$ npm run build', 'compiling 41 files', 'chart.js     38 kB', 'tides.js     22 kB', 'done in 1.4 s', '$ git diff --stat', 'src/scale.ts      | 24 +++---', 'src/chart.tsx     |  9 ++-', 'tests/scale.ts    | 31 ++++++', '$ npm run tide -- --port harbour', 'high  06:12   4.2 m', 'low   12:26   0.8 m', 'high  18:40   4.4 m', '$ '];
    this.marks = this.lines.map((l, i) => l.startsWith('$') ? i : -1).filter(i => i >= 0); this.g.to.mark = this.g.at.mark = 5;
  }
  act(l) { this.common(l); const t = this.g.to; if (l === 'Page up') t.scroll = clamp(t.scroll + 7, 0, 12); if (l === 'Page down') t.scroll = clamp(t.scroll - 7, 0, 12); if (l === 'Previous mark') t.mark = Math.max(0, t.mark - 1); if (l === 'Next mark') t.mark = Math.min(5, t.mark + 1); if (/mark/.test(l)) t.scroll = clamp(this.lines.length - this.marks[t.mark] - 9, 0, 12); if (l === 'Split pane') t.split = 1 - t.split; }
  back() { this.tab = 0; Object.assign(this.g.to, { tab: 0, size: 1, scroll: 0, split: 0, mark: 5 }); }
  draw(c, now) {
    wallpaper(c); const { X, Y, W, H } = this.shell(c, 'tidewater, zsh'), a = this.g.at, fs = 23 * a.size, lh = fs * 1.55, w1 = W * (1 - .5 * a.split);
    const pane = (x, w, lines, live) => clip(c, x, Y, w, H, 0, () => { const base = Y + H - 40 + a.scroll * lh * live; lines.forEach((l, i) => { const y = base - (lines.length - 1 - i) * lh; if (y < Y - lh || y > Y + H + lh) return; if (live && i === this.marks[Math.round(a.mark)] && a.mark < 4.95) { box(c, x + 14, y - lh / 2, w - 28, lh, 9, 'rgba(199,173,250,.18)'); } text(c, l, x + 40, y, fs, { mono: true, color: l[0] === '$' ? INK : /passed|done/.test(l) ? MINT : /\+/.test(l) ? PINK : '#c9b6e2' }); if (i === lines.length - 1 && now % 1000 < 500) box(c, x + 40 + fs * 1.25, y - fs * .55, fs * .55, fs * 1.1, 2, LILAC); }); });
    this.names.forEach((_, i) => { const o = (i - a.tab) * W; if (Math.abs(o) >= W) return; clip(c, X, Y, W, H, [0, 0, 20, 20], () => pane(X + o, w1, i === 0 ? this.lines : i === 1 ? ['$ npm run dev', 'starting the tide server', 'reading 41 files', 'watching src for changes', 'listening on 5173', 'GET /         200  12 ms', 'GET /tides    200   4 ms', 'GET /chart    200   9 ms', 'GET /harbour  200   6 ms', 'src/scale.ts changed, reloading', 'GET /chart    200   7 ms', 'GET /tides    200   3 ms', '$ '] : ['$ tail -f harbour.log', '00:02 low water, 0.7 m', '00:05 reading saved', '03:10 rising, 2.1 m', '03:11 reading saved', '06:12 high water, 4.2 m', '06:14 reading saved', '12:26 low water, 0.8 m', '12:27 reading saved', '$ '], i ? 0 : 1)); });
    if (a.split > .01) { c.fillStyle = LINE; c.fillRect(X + w1, Y, 2, H); pane(X + w1, W - w1, ['$ '], 0); }
  }
}
class Claude extends Term {
  constructor() { super('claude-code-terminal', 'Claude Code', ['tidewater', 'kiln', 'zsh']); Object.assign(this.g.to, { tasks: 0, full: 0, hist: 0, bg: 0 }); this.g.snap(); this.tone = ['#7a1f55', '#ff8a80']; this.stopped = false; }
  act(l) { this.common(l); const t = this.g.to; if (l === 'Scroll up') t.scroll = clamp(t.scroll + 3, 0, 9); if (l === 'Scroll down') t.scroll = clamp(t.scroll - 3, 0, 9); if (l === 'Task list') t.tasks = 1 - t.tasks; if (l === 'Transcript') t.full = 1 - t.full; if (l === 'Search history') t.hist = 1 - t.hist; if (l === 'Run in background') t.bg = 1 - t.bg; if (l === 'Interrupt Claude') this.stopped = true; }
  back() { this.tab = 0; this.stopped = false; Object.assign(this.g.to, { tab: 0, size: 1, scroll: 0, tasks: 0, full: 0, hist: 0, bg: 0 }); }
  draw(c, now) {
    wallpaper(c); const { X, Y, W, H } = this.shell(c, 'Claude Code in tidewater'), a = this.g.at, fs = 23 * a.size, lh = fs * 1.6;
    clip(c, X, Y, W, H, [0, 0, 20, 20], () => {
      const o = -a.tab * W, x = X + 44 + o, foot = 150 + 176 * a.tasks, base = Y + H - foot; const L = [['q', 'Make the tide chart follow the data'], ['t', 'I’ll check how the scale is set, then change it and run the tests.'], ['r', 'Read', 'src/scale.ts'], ['f', '41 lines'], ['r', 'Update', 'src/scale.ts'], ['f', '18 added, 6 removed'], ['r', 'Bash', 'npm test'], ['f', '27 passed'], ['t', 'The scale now follows the highest reading, with 8% headroom.']];
      if (a.full > .02) L.splice(4, 0, ['d', 'export const scale = 100'], ['d', 'const h = maxHeight']);
      clip(c, X, Y, W, H - foot, 0, () => L.forEach((l, i) => { const y = base - (L.length - i) * lh * 1.12 + a.scroll * lh; const [k, s, arg] = l; if (k === 'q') { box(c, x - 12, y - lh * .5, W - 64, lh, 10, 'rgba(255,138,128,.14)'); text(c, `> ${s}`, x + 6, y, fs, { mono: true }); } if (k === 't') text(c, s, x, y, fs, { mono: true, color: '#efe3fb' }); if (k === 'r') { c.fillStyle = i === 6 && !this.stopped ? MINT : LILAC; c.beginPath(); c.arc(x + 7, y, 5.5, 0, 7); c.fill(); const w = text(c, s, x + 26, y, fs, { mono: true, weight: 700 }); text(c, `(${arg})`, x + 26 + w, y, fs, { mono: true, color: '#cdb9e6' }); } if (k === 'f') text(c, `└ ${s}`, x + 26, y, fs, { mono: true, color: DIM }); if (k === 'd') text(c, `    ${s}`, x + 26, y, fs * .94, { mono: true, color: PINK, alpha: a.full }); }));
      // the working line, the box you type in, and what the shortcuts bring up
      const sy = base + 18, tick = Math.floor(now / 160) % 6; if (this.stopped) text(c, '└ Interrupted. What should Claude do instead?', x, sy, fs, { mono: true, color: CORAL }); else if (a.bg > .5) text(c, '1 task running in the background', x, sy, fs, { mono: true, color: DIM }); else { text(c, ['·', '✢', '✳', '✶', '✻', '✽'][tick], x, sy, fs * 1.15, { mono: true, color: CORAL }); text(c, `Checking the harbour page… ${12 + Math.floor(now / 1000) % 40}s`, x + 34, sy, fs, { mono: true, color: CORAL }); }
      if (a.tasks > .02) { c.globalAlpha = a.tasks; [['Follow the data', 1], ['Run the tests', 1], ['Check the harbour page', 0], ['Update the notes', 0]].forEach(([s, d], i) => { const y = sy + 46 + i * 38; c.strokeStyle = d ? MINT : LILAC; c.lineWidth = 2.5; c.beginPath(); c.roundRect(x + 2, y - 11, 22, 22, 6); c.stroke(); if (d) glyph(c, 'test', x + 13, y, 18, { color: MINT, stroke: 3 }); text(c, s, x + 40, y, 21, { mono: true, alpha: d ? .55 : 1 }); }); c.globalAlpha = 1; }
      const by = Y + H - 92; c.strokeStyle = 'rgba(214,190,255,.3)'; c.lineWidth = 2; c.beginPath(); c.roundRect(X + 30 + o, by, W - 60, 60, 14); c.stroke(); text(c, a.hist > .5 ? 'search history: scale' : '>', x, by + 31, 22, { mono: true, color: a.hist > .5 ? LILAC : INK }); if (now % 1000 < 500) box(c, x + (a.hist > .5 ? 296 : 26), by + 18, 11, 25, 2, LILAC);
      [1, 2].forEach(i => { const x2 = X + 44 + (i - a.tab) * W; if (Math.abs(i - a.tab) >= 1) return; (i === 1 ? ['> Which glaze ran above 1240?', '', 'The blue one, on the top shelf, in two firings.'] : ['$ git status', 'On branch main', 'nothing to commit', '$ ']).forEach((l, k) => text(c, l, x2, Y + 60 + k * lh, fs, { mono: true, color: k ? '#cdb9e6' : INK })); });
    });
  }
}

// ---------------------------------------------------------------- coding agents, from any app
export const SESSIONS = [
  { name: 'Lighthouse', tool: 'Claude Code', state: 'need', status: 'Needs your answer', ago: '40 sec. ago', body: 'Wants to run', code: 'npm run migrate -- --env staging', foot: 'Answer it in the session' },
  { name: 'Atlas', tool: 'Codex', state: 'done', status: 'Finished', ago: '2 min. ago', body: '3 files changed', code: '+131  −40', foot: 'Slide the bottom edge to see them' },
  { name: 'Tidewater', tool: 'T3 Code', state: 'busy', status: 'Working', ago: 'now', body: 'Tide chart scale', code: 'scale.ts', foot: 'Middle right opens this thread' },
  { name: 'Orchard', tool: 'Grok Build', state: 'busy', status: 'Working', ago: 'now', body: 'Add offline mode', code: 'cache.ts', foot: 'Middle right opens it' },
  { name: 'Kiln', tool: 'OpenCode', state: 'done', status: 'Finished', ago: '6 min. ago', body: 'Glaze notes, tidied', code: 'notes.md', foot: 'Middle right opens it' },
];
export const PROMPTS = ['Keep going.', 'Run the tests and fix what fails.', 'Explain what you changed and why.', 'Review this diff for bugs.'];
export const FILES = [['TideTable.swift', 'Sources/Atlas', 48, 12], ['Harbour.swift', 'Sources/Atlas', 61, 20], ['TideTests.swift', 'Tests', 22, 8]];
class Agents extends App {
  constructor() { super('agents', 'Coding agents', { at: 0, dim: 0 }); this.i = 0; this.prompt = -1; this.file = -1; this.sent = null; this.tone = ['#5b0f3f', '#ff8a80']; this.version = 0; }
  act(l) {
    this.sent = null; const n = SESSIONS.length; if (l === 'Next session') this.i = Math.min(n - 1, this.i + 1); if (l === 'Previous session') this.i = Math.max(0, this.i - 1); if (/session/.test(l)) this.prompt = this.file = -1;
    if (l === 'Next prompt') { this.prompt = Math.min(3, this.prompt + 1); this.file = -1; } if (l === 'Previous prompt') { this.prompt = Math.max(0, this.prompt - 1); this.file = -1; } if (l === 'Next file') { this.file = Math.min(2, this.file + 1); this.prompt = -1; } if (l === 'Previous file') { this.file = Math.max(0, this.file - 1); this.prompt = -1; }
    if (l === 'Next needing you') { this.i = SESSIONS.findIndex(s => s.state === 'need'); this.prompt = this.file = -1; } this.g.to.at = this.i; this.version++;
  }
  click() { const s = SESSIONS[this.i]; if (this.prompt >= 0) { this.version++; if (s.state === 'need') { this.sent = 'blocked'; return 'Not sent'; } this.sent = 'sent'; return 'Sent'; } if (this.file >= 0) { this.version++; this.sent = 'opened'; return 'Opened'; } return null; }
  back() { this.i = 0; this.prompt = this.file = -1; this.sent = null; this.g.to.at = 0; this.version++; }
  draw(c, now) { this.under?.draw(c, now); c.fillStyle = 'rgba(14,2,24,.66)'; c.fillRect(0, 44, SW, SH); }
}

// ---------------------------------------------------------------- eight things the visitor chose, the same in every app
export const EIGHT = [['Screenshot', 'shot'], ['Mute microphone', 'mic'], ['Play or pause', 'play'], ['Calendar', 'calendar'], ['Terminal', 'term'], ['Notes', 'pencil'], ['Safari', 'globe'], ['Finder', 'folder']].map(([label, icon]) => ({ label, icon, keys: '', when: 'release' }));
class Eights extends Desk {
  constructor() { super(); this.id = 'eight'; this.ownGuide = true; this.wheel = EIGHT; this.profile = { id: 'eight', name: 'The Ring', edges: {}, centre: { up: null, down: null, left: null, right: null }, click: null }; Object.assign(this.g.to, { open: 0, flash: 0 }); this.g.snap(); this.what = EIGHT[3]; this.muted = false; }
  act(l) { if (l === 'Play or pause') return void (this.playing = !this.playing); if (l === 'Mute microphone') return void (this.muted = !this.muted); if (l === 'Screenshot') { this.g.at.flash = 1; this.g.to.flash = 0; return; } this.what = EIGHT.find(e => e.label === l); this.g.at.open = 0; this.g.to.open = 1; }
  back() { super.back(); this.muted = false; this.g.to.open = 0; }
  draw(c, now) {
    super.draw(c, now); const { open, flash } = this.g.at, w = this.what; if (this.muted) { box(c, 1080, 6, 130, 32, 16, CORAL); glyph(c, 'mic', 1102, 22, 22, { color: '#260435' }); text(c, 'Muted', 1120, 23, 19, { color: '#260435', weight: 600 }); }
    if (open > .01) { const s = .86 + .14 * open, W = 980, H = 640; c.save(); c.globalAlpha = Math.min(1, open * 1.6); c.translate(SW / 2, 480); c.scale(s, s); c.translate(-W / 2, -H / 2); frame(c, 0, 0, W, H, '#251036'); text(c, w.label, W / 2, 30, 20, { align: 'center', weight: 600 });
      if (w.label === 'Calendar') { text(c, 'Thursday', 60, 112, 46, { weight: 600, track: -1 }); [['06:12', 'High water', LILAC], ['09:30', 'Slipway, with Ines', CORAL], ['12:26', 'Low water', LILAC], ['15:00', 'Kiln opens', MINT]].forEach(([t, l, k], i) => { const y = 180 + i * 106; text(c, t, 60, y + 40, 24, { color: DIM }); box(c, 170, y, 750, 84, 16, 'rgba(214,190,255,.10)'); box(c, 170, y, 8, 84, 4, k); text(c, l, 206, y + 43, 26); }); }
      else if (w.label === 'Terminal') ['$ npm test', 'tides.test.ts     12 passed', 'scale.test.ts      6 passed', '$ '].forEach((l, i) => text(c, l, 54, 104 + i * 48, 27, { mono: true, color: /passed/.test(l) ? MINT : INK }));
      else if (w.label === 'Notes') { text(c, 'Boat list', 60, 118, 48, { weight: 600, track: -1 }); ['New rope for the tender', 'Two tins of antifoul', 'Ask about the mooring', 'Fix the bilge switch'].forEach((l, i) => { box(c, 60, 184 + i * 78, 34, 34, 10, i < 2 ? LILAC : 'rgba(214,190,255,.18)'); text(c, l, 118, 202 + i * 78, 28); }); }
      else if (w.label === 'Safari') { box(c, W / 2 - 200, 14, 400, 36, 12, '#3a1b56'); text(c, 'tides.example', W / 2, 33, 19, { align: 'center' }); clip(c, 1, 62, W - 2, H - 63, [0, 0, 20, 20], () => { c.fillStyle = '#f3eafc'; c.fillRect(0, 62, W, H); const g = c.createLinearGradient(0, 0, W, 240); g.addColorStop(0, '#7f6bff'); g.addColorStop(1, '#f6d3e6'); c.fillStyle = g; c.fillRect(0, 62, W, 220); text(c, 'Tide tables', 70, 370, 56, { color: '#260435', weight: 600, track: -1.4 }); text(c, 'High water at the harbour is 06:12 and 18:40.', 70, 440, 26, { color: '#260435' }); }); }
      else ['Harbour', 'Kiln', 'Letters', 'Recipes', 'Tidewater', 'Photos'].forEach((l, i) => { const x = 130 + (i % 3) * 300, y = 150 + Math.floor(i / 3) * 230; box(c, x, y, 120, 88, 14, LILAC); box(c, x, y - 14, 54, 30, 10, LILAC); text(c, l, x + 60, y + 128, 23, { align: 'center' }); });
      c.restore(); }
    if (this.shade > .01) { c.raw = true; c.fillStyle = `rgba(246,240,252,${this.shade * .78})`; c.raw = false; c.fillRect(0, 44, SW, SH); }
    if (flash > .01) { c.fillStyle = `rgba(250,240,255,${flash * .85})`; c.fillRect(0, 0, SW, SH); }
  }
}

// ---------------------------------------------------------------- a page of writing, with a cursor the trackpad moves
const LINES = ['The tide turned at six, and the ferry was late.', 'We moved the crates up the slip before the', 'water reached them, then sat on the wall and', 'waited for the wind to drop.', '', 'Ines says the new timetable starts on Monday.', 'I will believe it when I see the boat.'], LX = 300, LY = 300, LH = 74, LS = 40;
class Writer extends App {
  constructor() { super('writing', 'Notes', { x: 0, y: 0, a: 0, gone: 0 }); this.tone = ['#2a1a7a', '#e79bd8']; this.line = 0; this.col = 9; this.from = null; this.place(); this.g.snap(); }
  width(l, n) { const k = `${l}.${n}`, m = this.m ??= {}; if (m[k] == null || !this.sure) { const c = this.c ??= document.createElement('canvas').getContext('2d'); c.font = `450 ${LS}px ${FONT}`; m[k] = c.measureText(LINES[l].slice(0, n)).width; } return m[k]; }
  place() { this.g.to.x = LX + this.width(this.line, this.col); this.g.to.y = LY + this.line * LH; }
  spot() { return { x: this.g.at.x, y: this.g.at.y }; }
  act(l) {
    const n = l.toLowerCase(), back = /left|previous|back/.test(n), word = /word/.test(n), sel = /select/.test(n); if (/undo/.test(n)) return void (this.g.to.gone = 1); if (/redo/.test(n)) return void (this.g.to.gone = 0); if (sel) this.from ??= [this.line, this.col]; else this.from = null;
    if (/up/.test(n) || /down/.test(n)) { this.line = clamp(this.line + (/up/.test(n) ? -1 : 1), 0, LINES.length - 1); this.col = Math.min(this.col, LINES[this.line].length); }
    else for (let i = 0; i < 40; i++) { const L = LINES[this.line]; if (back) { if (!this.col) { if (!this.line) break; this.line--; this.col = LINES[this.line].length; } else this.col--; } else if (this.col >= L.length) { if (this.line === LINES.length - 1) break; this.line++; this.col = 0; } else this.col++; if (!word) break; const M = LINES[this.line], a = M[this.col - 1] ?? ' ', b = M[this.col] ?? ' '; if (back ? a === ' ' && b !== ' ' : a !== ' ' && b === ' ') break; }
    this.place();
  }
  back() { this.line = 0; this.col = 9; this.from = null; this.g.to.gone = 0; this.place(); }
  /** The words themselves, drawn once for the screen and again, larger, for the lens. */
  page(c, lens) {
    if (this.from) { let a = this.from, b = [this.line, this.col]; if (a[0] > b[0] || a[0] === b[0] && a[1] > b[1]) [a, b] = [b, a]; for (let l = a[0]; l <= b[0]; l++) { const x0 = l === a[0] ? this.width(l, a[1]) : 0, x1 = l === b[0] ? this.width(l, b[1]) : this.width(l, LINES[l].length) + 14; box(c, LX + x0, LY + l * LH - 31, Math.max(2, x1 - x0), 62, 8, lens ? 'rgba(255,138,128,.6)' : 'rgba(193,105,206,.5)'); } }
    LINES.forEach((l, i) => text(c, l, LX, LY + i * LH, LS, { color: INK, weight: 450, alpha: i > 4 ? 1 - this.g.at.gone : 1 })); const { x, y } = this.g.at; box(c, x - 2.5, y - 30, 5, 60, 2.5, lens ? '#ffd9d3' : LILAC);
  }
  draw(c, now) { this.sure ||= document.fonts.check(`450 ${LS}px ${FONT.split(',')[0]}`); wallpaper(c); menubar(c, 'Notes', ['File', 'Edit', 'Format', 'View']); frame(c, 150, 84, SW - 300, 850, '#210c35'); text(c, 'Harbour notes', LX, 206, 58, { weight: 620, track: -1.6 }); this.page(c); }
}

// ---------------------------------------------------------------- a layout someone's agent wrote. An example: Logic Pro isn't one of the layouts that come with the app.
const does = (label, icon, keys, when = 'release') => ({ label, icon, keys, when });
export const LOGIC = { id: 'ask', name: 'Logic Pro', mode: 'example', edges: { right: { label: 'Volume', icon: 'volume', value: 'volume' }, left: { label: 'Brightness', icon: 'sun', value: 'brightness' }, top: { label: 'Playhead', icon: 'next', minus: does('Rewind', 'prev', ',', 'step'), plus: does('Forward', 'next', '.', 'step') } }, centre: { up: does('Record', 'mic', 'R'), down: does('Metronome', 'clock', 'K'), left: null, right: null }, click: does('Play or stop', 'play', 'Space') };
class Ask extends App {
  constructor() { super('ask', 'Swaypad', { ok: 0 }); this.tone = ['#4b0b6b', '#c169ce']; this.profile = LOGIC; }
  back() { this.g.to.ok = 0; }
  draw(c, now) {
    wallpaper(c); menubar(c, 'Terminal', ['Shell', 'Edit', 'View', 'Window']); frame(c, 60, 92, 720, 820, '#10031c'); text(c, 'Your coding agent', 420, 122, 18, { align: 'center', alpha: .6 });
    box(c, 92, 168, 656, 58, 14, 'rgba(255,138,128,.16)'); text(c, '> Make me a layout for Logic Pro', 116, 198, 25, { mono: true }); let y = 280; for (const [k, l] of [['t', 'I’ll read which shortcuts Logic Pro'], ['t', 'uses, then propose a layout.'], ['r', 'swaypad propose logic-pro.json'], ['f', 'Waiting for you in Swaypad'], ['t', 'It’s ready. You can see every'], ['t', 'shortcut before you accept it.']]) { if (k === 'r') { c.fillStyle = MINT; c.beginPath(); c.arc(100, y, 6, 0, 7); c.fill(); } text(c, k === 'f' ? `└ ${l}` : l, k === 't' ? 92 : 122, y, 24, { mono: true, color: k === 'f' ? DIM : k === 'r' ? INK : '#d8c6ee' }); y += k === 't' ? 40 : 46; }
    if (now % 1000 < 500) box(c, 92, 856, 12, 28, 2, LILAC); frame(c, 830, 92, 710, 820, '#1d0b2e'); text(c, 'Logic Pro', 872, 176, 40, { weight: 600 }); text(c, 'Your agent proposes this layout', 872, 222, 22, { color: DIM });
    clip(c, 872, 258, 626, 385, 34, () => { c.translate(872, 258); const g = c.createLinearGradient(0, 385, 626, 0); g.addColorStop(0, '#26053a'); g.addColorStop(.5, '#4b0b6b'); g.addColorStop(1, '#8f3f86'); c.fillStyle = g; c.fillRect(0, 0, 626, 385); drawPad(c, 626, LOGIC, null); });
    [['Top edge', 'Rewind or forward', ',  .'], ['Middle, up', 'Record', 'R'], ['Middle, down', 'Metronome', 'K'], ['Click', 'Play or stop', 'Space']].forEach(([a, b, k], i) => { const y = 680 + i * 38; text(c, a, 872, y, 20, { color: DIM }); text(c, b, 1050, y, 20); text(c, k, 1498, y, 20, { align: 'right', color: LILAC }); }); box(c, 1170, 836, 150, 54, 15, '#3a1b56'); text(c, 'Decline', 1245, 864, 21, { align: 'center', weight: 600 }); box(c, 1336, 836, 162, 54, 15, LILAC); text(c, 'Accept', 1417, 864, 21, { align: 'center', weight: 600, color: '#260435' });
  }
}
/** Safari with a menu open, and the command from it on the top edge. */
class Menu extends Browser {
  constructor() { super(); this.id = 'menu'; Object.assign(this.g.to, { read: 0, open: 1 }); this.g.snap(); }
  act(l) { if (/Reader/.test(l)) { this.g.to.read = 1 - this.g.to.read; } else super.act(l); } back() { super.back(); this.g.to.read = 0; }
  draw(c) {
    super.draw(c); const { read, open } = this.g.at; if (read > .01) { c.save(); c.globalAlpha = read; box(c, 121, 206, SW - 242, 711, [0, 0, 20, 20], '#fbf4ff'); text(c, 'Tide tables', 430, 330, 66, { color: '#260435', weight: 600, track: -1.6 }); wrap(c, 'High water at the harbour is 06:12 and 18:40. Low water is 12:26.', 430, 420, 32, 740, '#3b1a52'); wrap(c, 'Springs on Thursday, so expect the slipway to be covered for two hours either side.', 430, 560, 32, 740, '#3b1a52'); c.restore(); }
    if (open > .01) { c.save(); c.globalAlpha = open; const x = 262, y = 48, L = ['Always Show Tab Bar', 'Show Sidebar', 'Show Reader', 'Actual Size', 'Zoom In', 'Zoom Out']; box(c, 250, 4, 74, 36, 9, 'rgba(199,173,250,.4)'); c.shadowColor = 'rgba(5,0,12,.6)'; c.shadowBlur = 50; box(c, x, y, 400, L.length * 48 + 20, 18, 'rgba(38,12,58,.97)'); c.shadowColor = 'transparent'; L.forEach((l, i) => { if (i === 2) box(c, x + 10, y + 10 + i * 48, 380, 48, 11, LILAC); text(c, l, x + 30, y + 35 + i * 48, 22, { color: i === 2 ? '#260435' : INK, weight: i === 2 ? 600 : 480 }); }); c.restore(); }
  }
}

export const makeApps = layouts => {
  const by = Object.fromEntries(layouts.map(l => [l.id, l])), list = [new Desk(), new Browser(), new T3(), new Claude(), new Shell(), new Agents(), new Ask(), new Menu(), new Room(), new Eights(), new Writer()]; by.room = by.system;
  by.menu = { ...by.safari, edges: { ...by.safari.edges, top: { label: 'Show Reader', icon: 'file', minus: does('Show Reader', 'file', ''), plus: does('Show Reader', 'file', '') } } };
  for (const a of list) { a.profile ??= by[a.id]; if (!a.profile) throw new Error(`No layout called ${a.id}`); }
  const apps = Object.fromEntries(list.map(a => [a.id, a])); apps.agents.under = apps.t3code; return apps;
};

/** The guide: the same pad drawing, on frosted plum, where the Mac app shows it. */
export function drawGuide(c, app, g, show) {
  if (show < .01) return; const w = 620, h = w * .615, x = (SW - w) / 2, y = SH - h - 44 + 40 * (1 - show), s = .94 + .06 * show;
  c.save(); c.raw = true; c.globalAlpha = show; c.translate(x + w / 2, y + h / 2); c.scale(s, s); c.translate(-w / 2, -h / 2); c.shadowColor = 'rgba(8,0,18,.7)'; c.shadowBlur = 70; c.shadowOffsetY = 24; c.shadowColor = 'rgba(40,10,80,.55)'; const f = c.createLinearGradient(0, 0, 0, h); f.addColorStop(0, '#4a2a78'); f.addColorStop(.5, '#2f1752'); f.addColorStop(1, '#241040'); box(c, 0, 0, w, h, 52, f); c.shadowColor = 'transparent';
  clip(c, 0, 0, w, h, 52, () => { const fx = g.touching ? g.x * w : w / 2, fy = g.touching ? g.y * h : h * 1.1, l = c.createRadialGradient(fx, fy, 0, fx, fy, w * .62); c.raw = true; l.addColorStop(0, 'rgba(199,173,250,.5)'); l.addColorStop(.4, 'rgba(193,105,206,.26)'); l.addColorStop(1, 'rgba(75,11,107,0)'); c.fillStyle = l; c.fillRect(0, 0, w, h); c.raw = true; });
  c.strokeStyle = 'rgba(240,225,255,.32)'; c.lineWidth = 2; c.beginPath(); c.roundRect(1, 1, w - 2, h - 2, 51); c.stroke(); const e = c.createLinearGradient(0, 0, 0, 90); e.addColorStop(0, 'rgba(255,255,255,.62)'); e.addColorStop(1, 'rgba(255,255,255,0)'); c.strokeStyle = e; c.lineWidth = 3; c.beginPath(); c.roundRect(2, 2, w - 4, h - 4, 50); c.stroke(); drawPad(c, w, app.profile, g); c.raw = false; c.restore();
}
