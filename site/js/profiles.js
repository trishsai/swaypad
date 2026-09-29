// Draws the profiles straight from the file the Mac app exports.
import { FieldView } from './field.js';
const names = {
  'doc.text.fill': 'file', 'text.bubble.fill': 'msg', 'plus.rectangle.fill': 'plus', 'arrow.uturn.forward': 'forward',
  'arrow.down.to.line': 'bottom', 'arrow.up.to.line': 'top', 'arrow.left': 'back', 'arrow.right': 'forward', 'arrow.up.forward.app.fill': 'open', 'arrow.uturn.backward': 'undo',
  'backward.fill': 'prev', 'forward.fill': 'next', 'backward.frame.fill': 'prev', 'forward.frame.fill': 'next', 'bell.badge.fill': 'bell', bookmark: 'mark', 'camera.viewfinder': 'camera',
  'checkmark.diamond': 'test', 'checkmark.diamond.fill': 'test', 'exclamationmark.triangle': 'warn', 'hand.raised.fill': 'hand', magnifyingglass: 'search', 'mic.fill': 'mic', 'minus.magnifyingglass': 'zoomOut', 'plus.magnifyingglass': 'zoomIn',
  'play.fill': 'plain', 'playpause.fill': 'play', 'plus.forwardslash.minus': 'diff', 'rectangle.fill': 'full', 'rectangle.lefthalf.filled': 'window', 'rectangle.righthalf.filled': 'window', 'rectangle.on.rectangle': 'share',
  'rectangle.split.2x1': 'window', 'rectangle.stack.fill': 'stack', 'square.on.square': 'tabs', 'stop.fill': 'stop', terminal: 'term', 'textformat.size.larger': 'bigger', 'textformat.size.smaller': 'smaller', 'video.fill': 'camera',
};
const $ = s => document.querySelector(s);
const ctl = c => c && { label: c.label, icon: names[c.symbol] ?? 'key' };
const live = { volume: { label: 'Volume', icon: 'up' }, brightness: { label: 'Brightness', icon: 'sun' } };
// "Previous tab" and "Next tab" share an edge, so the edge is called "Tab". Same rule as the app.
const shared = (a, b) => {
  const last = a.label.split(' ').pop(), same = last === b.label.split(' ').pop();
  const word = same ? last : a.label.split(' ')[0] === b.label.split(' ')[0] ? a.label.split(' ')[0] : b.label;
  return word[0].toUpperCase() + word.slice(1);
};
const edge = e => !e ? undefined : e.continuous ? live[e.continuous._0] : { label: shared(e.pair.negative, e.pair.positive), icon: names[e.pair.positive.symbol] };
const how = { step: 'As you slide', release: 'When you let go', confirm: 'After a click' };
const keys = c => c.action.keystroke?._0.display ?? '';

const { profiles } = await (await fetch('data/profiles.json')).json();
const view = new FieldView($('#layout')), picker = $('#picker'), body = $('#controls');
view.root.dataset.phase = 'ready';

function row(area, name, c, note) {
  const tr = document.createElement('tr');
  for (const [i, text] of [area, name, c, note].entries()) {
    const cell = document.createElement(i ? 'td' : 'th'); if (!i) cell.scope = 'row';
    if (i === 2 && text) { const k = document.createElement('kbd'); k.textContent = text; cell.append(k); } else cell.textContent = text;
    tr.append(cell);
  }
  body.append(tr);
}
function show(p) {
  const { edges: e, centre: m } = p, pair = a => a?.pair ?? {};
  const centre = { up: pair(m.vertical).positive, down: pair(m.vertical).negative, left: pair(m.horizontal).negative, right: pair(m.horizontal).positive };
  view.profile({ edges: Object.fromEntries(['left', 'right', 'top', 'bottom'].map(k => [k, edge(e[k])])), centre: Object.fromEntries(Object.entries(centre).map(([k, c]) => [k, ctl(c)])), click: ctl(p.click) });
  body.replaceChildren();
  for (const [k, label] of [['right', 'Right edge'], ['left', 'Left edge'], ['top', 'Top edge'], ['bottom', 'Bottom edge']]) {
    const x = e[k]; if (!x) continue;
    if (x.continuous) row(label, live[x.continuous._0].label, '', 'As you slide');
    else for (const c of [x.pair.negative, x.pair.positive]) row(label, c.label, keys(c), how[c.commit]);
  }
  for (const [k, c] of Object.entries(centre)) if (c) row(`Middle, ${k}`, c.label, keys(c), how[c.commit]);
  if (p.click) row('Click', p.click.label, keys(p.click), 'Right away');
  $('#profiles table').classList.toggle('nokeys', !body.querySelector('kbd'));
  $('#layout-name').textContent = p.name;
}
profiles.forEach((p, i) => {
  const l = document.createElement('label'), r = document.createElement('input'), t = document.createElement('span');
  Object.assign(r, { type: 'radio', name: 'profile', value: p.id, checked: !i }); t.textContent = p.name;
  r.addEventListener('change', () => show(p)); l.append(r, t); picker.append(l);
});
show(profiles[0]);
