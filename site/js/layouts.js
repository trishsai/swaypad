// Reads the layouts file the Mac app exports, so the page never shows a control the app doesn't have.
const icons = {
  'arrow.left.to.line': 'wordL', 'arrow.right.to.line': 'wordR', 'text.cursor': 'caret', 'selection.pin.in.out': 'select', calendar: 'calendar', safari: 'globe', folder: 'folder', note: 'pencil',
  'sidebar.left': 'sideL', 'sidebar.right': 'sideR', 'bubble.left.and.bubble.right': 'chats', 'arrow.up.left.and.arrow.down.right': 'grow', 'arrow.down.right.and.arrow.up.left': 'shrink', 'doc.text.magnifyingglass': 'findFile', checklist: 'list', 'clock.arrow.circlepath': 'clock', 'stop.circle': 'stop', 'square.and.pencil': 'pencil', 'square.stack': 'stack', 'rectangle.split.2x1.fill': 'window',
  'doc.text.fill': 'file', 'text.bubble.fill': 'msg', 'plus.rectangle.fill': 'plus', 'arrow.uturn.forward': 'redo', 'arrow.down.to.line': 'bottom', 'arrow.up.to.line': 'top', 'arrow.left': 'back', 'arrow.right': 'forward',
  'arrow.up.forward.app.fill': 'open', 'arrow.uturn.backward': 'undo', 'backward.fill': 'prev', 'forward.fill': 'next', 'backward.frame.fill': 'prev', 'forward.frame.fill': 'next', 'bell.badge.fill': 'bell', bookmark: 'mark', 'camera.viewfinder': 'camera',
  'checkmark.diamond': 'test', 'checkmark.diamond.fill': 'test', 'exclamationmark.triangle': 'warn', 'hand.raised.fill': 'hand', magnifyingglass: 'search', 'mic.fill': 'mic', 'minus.magnifyingglass': 'zoomOut', 'plus.magnifyingglass': 'zoomIn',
  'play.fill': 'plain', 'playpause.fill': 'play', 'plus.forwardslash.minus': 'diff', 'rectangle.fill': 'full', 'rectangle.lefthalf.filled': 'half', 'rectangle.righthalf.filled': 'halfR', 'rectangle.on.rectangle': 'share', 'rectangle.split.2x1': 'window',
  'rectangle.stack.fill': 'stack', 'square.on.square': 'tabs', 'stop.fill': 'stop', terminal: 'term', 'textformat.size.larger': 'bigger', 'textformat.size.smaller': 'smaller', 'video.fill': 'camera',
};
const live = { volume: { label: 'Volume', icon: 'volume', value: 'volume' }, brightness: { label: 'Brightness', icon: 'sun', value: 'brightness' } };
const control = c => c && { label: c.label, icon: icons[c.symbol] ?? 'key', when: c.commit, keys: c.action.keystroke?._0.display ?? '' };
/** "Previous tab" and "Next tab" share an edge, so the edge is called "Tab". Same rule as the app. */
export function shared(a, b) {
  if (!a || !b) return (a ?? b).label;
  const last = a.label.split(' ').pop(), word = last === b.label.split(' ').pop() ? last : a.label.split(' ')[0] === b.label.split(' ')[0] ? a.label.split(' ')[0] : b.label;
  return word[0].toUpperCase() + word.slice(1);
}
const edge = e => {
  if (!e) return null; if (e.continuous) return { ...live[e.continuous._0] };
  const minus = control(e.pair.negative), plus = control(e.pair.positive); return { label: shared(e.pair.negative, e.pair.positive), icon: (plus ?? minus).icon, minus, plus };
};
export function layout(p) {
  const pair = a => a?.pair ?? {}, e = p.edges, m = p.centre;
  return {
    id: p.id, name: p.name, mode: p.mode, edges: Object.fromEntries(['left', 'right', 'top', 'bottom'].map(k => [k, edge(e[k])]).filter(x => x[1])),
    centre: { up: control(pair(m.vertical).positive), down: control(pair(m.vertical).negative), left: control(pair(m.horizontal).negative), right: control(pair(m.horizontal).positive) }, click: control(p.click), free: !!m.free,
  };
}
let once; export const loadLayouts = (base = '') => once ??= read(base);
const read = async base => { const r = await fetch(`${base}data/profiles.json`); if (!r.ok) throw new Error(`profiles.json: ${r.status}`); return (await r.json()).profiles.map(layout); };
