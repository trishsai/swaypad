// One small stroke set at one weight, used on the pad, the guide and the page.
const paths = {
  calendar: 'M5 6h14v13H5zM5 10h14M9 4v4M15 4v4', globe: 'M12 4a8 8 0 1 0 0 16 8 8 0 0 0 0-16zM4 12h16M12 4c3.400 3 3.400 13 0 16M12 4c-3.400 3-3.400 13 0 16', folder: 'M4 7h6l2 2h8v9H4z', shot: 'M4 8V5h3M17 5h3v3M20 16v3h-3M7 19H4v-3M12 9.5a2.500 2.500 0 1 0 0 5 2.500 2.500 0 0 0 0-5z', caret: 'M12 5v14M9 5h6M9 19h6', wordL: 'M10 7l-5 5 5 5M5 12h9M18 6v12', wordR: 'M14 7l5 5-5 5M19 12h-9M6 6v12', select: 'M5 7h14v10H5zM9 7v10M15 7v10',
  pause: 'M8 5v14M16 5v14', sideL: 'M4 6h16v12H4zM9.5 6v12', sideR: 'M4 6h16v12H4zM14.5 6v12', chats: 'M4 5h11v8H8l-4 3zM18 9h2v11l-4-3h-5', list: 'M4 7l1.5 1.5L8 6M4 13l1.5 1.5L8 12M11 7.5h9M11 13.5h9M11 19h6', clock: 'M12 4a8 8 0 1 0 0 16 8 8 0 0 0 0-16zM12 8v4.5l3 2', shrink: 'M20 4l-6 6M14 5v5h5M4 20l6-6M10 19v-5H5', grow: 'M14 4h6v6M20 4l-7 7M10 20H4v-6M4 20l7-7', findFile: 'M6 4h8l4 4v4M6 4v16h5M15.5 13.5a3 3 0 1 0 0 6 3 3 0 0 0 0-6zM17.7 18.7 20 21', pencil: 'M5 5h8M5 5v14h14v-8M11 13l8-8',
  volume: 'M4 9v6h4l5 4V5L8 9zM17 8.5a5 5 0 0 1 0 7M19.8 5.5a9 9 0 0 1 0 13',
  prev: 'M19 6v12l-8-6zM11 6v12l-8-6z', next: 'M5 6v12l8-6zM13 6v12l8-6z', play: 'M4 6v12l8-6zM16 6v12M20 6v12',
  left: 'M15 5l-7 7 7 7', right: 'M9 5l7 7-7 7', chevUp: 'M5 15l7-7 7 7', chevDown: 'M5 9l7 7 7-7',
  zoomIn: 'M10.5 4a6.5 6.5 0 1 0 0 13 6.5 6.5 0 0 0 0-13zM15.5 15.5 20 20M10.5 8v5M8 10.5h5',
  zoomOut: 'M10.5 4a6.5 6.5 0 1 0 0 13 6.5 6.5 0 0 0 0-13zM15.5 15.5 20 20M8 10.5h5',
  back: 'M20 12H5M11 6l-6 6 6 6', forward: 'M4 12h15M13 6l6 6-6 6', undo: 'M9 14 4 9l5-5M4 9h10a6 6 0 0 1 0 12h-3',
  bigger: 'M4 18 9 6l5 12M5.7 14h6.600M18 7v6M15 10h6', smaller: 'M4 18 9 6l5 12M5.7 14h6.600M15 10h6',
  open: 'M7 17 17 7M9 7h8v8', diff: 'M12 4v9M7.5 8.5h9M7.5 18h9', bell: 'M6 16V11a6 6 0 0 1 12 0v5l2 2H4zM10 21h4',
  test: 'M5 12.5 10 17 19 7', key: 'M5 8h14v9H5zM8 11h.01M12 11h.01M16 11h.01M9 14h6', window: 'M4 6h16v12H4zM12 6v12', half: 'M4 6h16v12H4zM12 6v12M7 9v6M9.5 9v6', halfR: 'M4 6h16v12H4zM12 6v12M14.5 9v6M17 9v6', redo: 'M15 14l5-5-5-5M20 9H10a6 6 0 0 0 0 12h3', full: 'M4 6h16v12H4zM8 10h8v4H8z', stop: 'M7 7h10v10H7z', top: 'M5 5h14M12 20V9M7 14l5-5 5 5', bottom: 'M5 19h14M12 4v11M7 10l5 5 5-5', mark: 'M7 4h10v16l-5-4-5 4z', term: 'M4 6h16v12H4zM7.5 10l2.5 2-2.5 2M12.5 14h4', plain: 'M7 5v14l11-7z', search: 'M10.5 4a6.5 6.5 0 1 0 0 13 6.5 6.5 0 0 0 0-13zM15.5 15.5 20 20',
  dots: 'M12 4.5v.1M17.300 6.7v.1M19.5 12v.1M17.300 17.300v.1M12 19.5v.1M6.7 17.300v.1M4.5 12v.1M6.7 6.7v.1', file: 'M7 4h7l4 4v12H7zM10 12h5M10 16h5', msg: 'M4 5h16v11h-8l-4 4v-4H4zM8 9h8M8 12h5', plus: 'M4 6h16v12H4zM12 9v6M9 12h6', alert: 'M12 4a8 8 0 1 0 0 16 8 8 0 0 0 0-16zM12 8v5M12 16v.1',
  mic: 'M12 4a3 3 0 0 1 3 3v4a3 3 0 0 1-6 0V7a3 3 0 0 1 3-3zM6 11a6 6 0 0 0 12 0M12 17v3', camera: 'M4 7h11v10H4zM15 11l5-3v8l-5-3z',
  share: 'M4 6h16v11H4zM12 14V9M9.5 11 12 8.5l2.5 2.5', sun: 'M12 8a4 4 0 1 0 0 8 4 4 0 0 0 0-8zM12 3v1.5M12 19.5V21M3 12h1.5M19.5 12H21M5.600 5.600l1 1M17.400 17.400l1 1M18.400 5.600l-1 1M6.600 17.400l-1 1',
  hand: 'M7 12V7a1.5 1.5 0 0 1 3 0V5a1.5 1.5 0 0 1 3 0v1a1.5 1.5 0 0 1 3 0v8c0 4-2 6-5 6s-4-1-6-5l-1-2c0-1.5 2-1.5 3 0z', tabs: 'M8 8h12v12H8zM4 16V4h12', stack: 'M4 10h16v9H4zM6 7h12M8 4h8', brush: 'M20 4 10 14M10 14c-3-1-5 1-5 5 4 0 6-2 5-5z', frame: 'M4 6h16v12H4zM9 6v12M15 6v12', warn: 'M12 4 21 19H3zM12 10v4M12 16.5v.1',
};
const cache = new Map();
export const iconPath = name => { const d = paths[name] ?? paths.key; let p = cache.get(d); if (!p) cache.set(d, p = new Path2D(d)); return p; };
export const icon = (name, size = 16) => `<svg width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="${paths[name] ?? paths.key}"/></svg>`;
