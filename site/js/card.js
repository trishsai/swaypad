// The card that sits above the guide in the coding agent layer. Same content rules as the Mac app's AgentCard.
import { icon } from './field.js';
const mark = { need: 'hand', done: 'test', busy: 'dots' };
const el = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text != null) e.textContent = text; return e; };

/** s: { sessions: [{name, state, status, tool, ago}], selected, prompt?: {text, blocked?, index, count}, file?: {name, folder, added, removed, total, index, count}, limit?: {name, left} } */
export function drawCard(root, s) {
  const now = s.sessions[s.selected], lights = el('div', 'lights');
  s.sessions.forEach((x, i) => { const l = el('span', `light ${x.state}${i === s.selected ? ' on' : ''}`); l.innerHTML = icon(mark[x.state], 13); if (i === s.selected) l.append(el('b', '', x.name)); lights.append(l); });
  const body = [], pair = (cls, a, b) => { const r = el('div', cls); r.append(a, b); return r; };
  const foot = (verb, rest, n) => { const r = el('div', 'foot'); r.append(el('em', '', verb), el('span', '', rest), el('small', '', n)); return r; };
  if (s.prompt) {
    body.push(el('p', 'message', s.prompt.text), el('hr'));
    if (s.prompt.blocked) { const r = el('div', 'no'); r.innerHTML = icon('alert', 15); r.append(el('span', '', s.prompt.blocked)); body.push(r); }
    else body.push(foot('Click to send', `to ${now.name}, ${now.tool}`, `${s.prompt.index} of ${s.prompt.count}`));
  } else if (s.file) {
    const f = s.file;
    body.push(pair('line', el('strong', '', f.name), el('span', '', `+${f.added} −${f.removed}`)), el('small', '', f.folder), el('hr'), foot('Click to open', `all files: ${f.total}`, `${f.index} of ${f.count}`));
  } else {
    body.push(pair('line', el('strong', '', now.status), el('small', '', `${now.tool}, ${now.ago}`)));
    if (s.limit) { const r = el('div', 'limit'), bar = el('i'); bar.style.setProperty('--left', s.limit.left / 100); r.append(el('small', '', s.limit.name), bar, el('small', '', `${s.limit.left}% left`)); body.push(r); }
  }
  root.replaceChildren(lights, ...body);
}
