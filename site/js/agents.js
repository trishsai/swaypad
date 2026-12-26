// Four moments of the coding agent layer, drawn with the same parts as the demo.
import { FieldView } from './field.js';
import { drawCard } from './card.js';
import { apps, sessions } from './apps.js';
const profile = apps.agents.profile, e = profile.edges;
const scenes = {
  glance: { card: { sessions, selected: 0, limit: { name: 'Codex, 5 hours', left: 62 } }, state: { phase: 'ready', area: '' }, lean: [0, 0] },
  send: { card: { sessions, selected: 1, prompt: { text: 'Run the tests and fix what fails. Start with the parser, and stop if you need to change the public API.', index: 2, count: 6 } }, state: { phase: 'stepped', area: 'left', control: e.left.plus, title: 'Run the tests', detail: 'Atlas' }, lean: [-.2, .5], touch: [.02, .4] },
  files: { card: { sessions, selected: 1, file: { name: 'TideTable.swift', folder: 'Sources/Atlas', added: 48, removed: 12, total: '+131 −40', index: 3, count: 7 } }, state: { phase: 'stepped', area: 'bottom', control: e.bottom.plus, title: 'TideTable.swift', detail: '+48 −12' }, lean: [.4, -.2], touch: [.62, .97] },
  refuse: { card: { sessions, selected: 0, prompt: { text: 'Keep going.', index: 1, count: 6, blocked: 'Lighthouse is waiting for an answer, and this could be taken as one.' } }, state: { phase: 'stepped', area: 'left', control: e.left.plus, title: 'Keep going', detail: 'Lighthouse' }, lean: [-.2, .3], touch: [.02, .6] },
};
document.querySelectorAll('[data-scene]').forEach(root => {
  const s = scenes[root.dataset.scene], card = document.createElement('div'), field = document.createElement('div');
  card.className = 'agentcard'; root.append(card, field);
  drawCard(card, s.card); const view = new FieldView(field); view.profile(profile); view.state(s.state); view.draw(...s.lean, s.touch);
});
