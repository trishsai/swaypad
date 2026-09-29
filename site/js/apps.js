import { drawCard } from './card.js';
// Four small working apps. The names, sessions and pages are made up for this demo.
const $ = (s, r = document) => r.querySelector(s), $$ = (s, r = document) => [...r.querySelectorAll(s)];
const clamp = (v, a, b) => Math.min(b, Math.max(a, v));

// ---- Music: the volume is the page's actual volume once sound is on ----
let audio, gain;
const loud = v => v * v * 0.5;
function startAudio() {
  audio = new AudioContext(); gain = audio.createGain(); gain.gain.value = loud(apps.music.value);
  const low = audio.createBiquadFilter(); low.type = 'lowpass'; low.frequency.value = 1400; low.connect(gain).connect(audio.destination);
  const chords = [[196, 246.9, 293.7, 440], [174.6, 220, 261.6, 392], [146.8, 220, 277.2, 370], [164.8, 246.9, 293.7, 392]];
  let bar = 0, next = audio.currentTime + 0.05;
  const plan = () => {
    while (next < audio.currentTime + 1.5) {
      chords[bar % 4].forEach((f, i) => [0, 1.2].forEach(o => {
        const t = next + i * 0.3 + o, osc = audio.createOscillator(), env = audio.createGain();
        osc.type = 'triangle'; osc.frequency.value = f; env.gain.setValueAtTime(0, t); env.gain.linearRampToValueAtTime(0.22, t + 0.03); env.gain.exponentialRampToValueAtTime(0.001, t + 1.9);
        osc.connect(env).connect(low); osc.start(t); osc.stop(t + 2);
      }));
      next += 2.4; bar++;
    }
  };
  plan(); setInterval(plan, 500);
}
$('#sound').addEventListener('click', e => {
  const on = e.currentTarget.getAttribute('aria-pressed') !== 'true';
  e.currentTarget.setAttribute('aria-pressed', on); e.currentTarget.querySelector('span').textContent = on ? 'Sound on' : 'Turn on sound';
  if (on && !audio) startAudio(); else audio?.[on ? 'resume' : 'suspend']();
});
const tracks = ['Low Tide', 'Harbour Light', 'Slow Ferry'];
let track = 0;

// ---- Browser ----
let tab = 0, zoom = 1;
const showTab = n => { const all = $$('#s-browser .tab'); tab = (n + all.length) % all.length; all.forEach((t, i) => t.classList.toggle('on', i === tab)); $$('#s-browser .page').forEach((p, i) => p.classList.toggle('on', i === tab)); $('#url').textContent = ['tides.example', 'kiln.example/notes', 'bread.example/rye'][tab]; };
const showZoom = z => { zoom = clamp(z, 0.75, 2); $('#s-browser .pages').style.setProperty('--z', zoom); };

// ---- Editor ----
let file = 0, size = 0;
const showFile = n => { const all = $$('#s-editor .file'); file = (n + all.length) % all.length; all.forEach((t, i) => t.classList.toggle('on', i === file)); $$('#s-editor pre').forEach((p, i) => p.classList.toggle('on', i === file)); };
const showSize = n => { size = clamp(n, -2, 6); $('#s-editor .code').style.setProperty('--z', 1 + size * 0.13); };

let problem = 0;
const showProblem = n => { const all = $$('#s-editor [data-problem]'); problem = (n + all.length) % all.length; all.forEach((p, i) => p.classList.toggle('on', i === problem)); showFile($$('#s-editor pre').indexOf(all[problem].closest('pre'))); $('#p-count').textContent = `Problem ${problem + 1} of ${all.length}: ${all[problem].dataset.problem}`; };

// ---- Agents ----
export const sessions = [
  { name: 'Lighthouse', state: 'need', status: 'Needs permission', tool: 'Claude Code', ago: '40 sec. ago' },
  { name: 'Atlas', state: 'done', status: 'Finished', tool: 'Codex', ago: '2 min. ago' },
  { name: 'Orchard', state: 'busy', status: 'Working', tool: 'Grok Build', ago: 'now' },
];
const prompts = [['Keep going', 'Keep going.'], ['Run the tests', 'Run the tests and fix what fails.'], ['Explain the changes', 'Explain what you changed and why.'], ['Review for bugs', 'Review this diff for bugs.']];
const files = [['TideTable.swift', 'Sources/Atlas', 48, 12], ['Harbour.swift', 'Sources/Atlas', 61, 20], ['TideTests.swift', 'Tests', 22, 8]];
let session = 0, prompt = -1, changed = -1;
const rows = $$('#s-agents li');
const waiting = () => sessions[session].state === 'need';
function showCard() {
  const s = { sessions, selected: session };
  if (prompt >= 0) s.prompt = { text: prompts[prompt][1], index: prompt + 1, count: prompts.length, blocked: waiting() ? `${sessions[session].name} is waiting for an answer, and this could be taken as one.` : null };
  if (changed >= 0) { const [name, folder, added, removed] = files[changed]; s.file = { name, folder, added, removed, total: '+131 −40', index: changed + 1, count: files.length }; }
  drawCard($('#hud .agentcard'), s);
}
const showSession = n => { session = (n + rows.length) % rows.length; rows.forEach((r, i) => r.classList.toggle('on', i === session)); $('#s-agents .detail').dataset.view = 'status'; const r = rows[session]; $('#a-title').textContent = r.dataset.project; $('#a-status').textContent = r.dataset.status; $('#a-text').textContent = r.dataset.text; showCard(); };
const report = (i, state, status, text) => { Object.assign(sessions[i], { state, status, ago: 'now' }); Object.assign(rows[i].dataset, { status, text }); rows[i].querySelector('span').textContent = status; };

const run = (label, icon) => ({ label, icon });
const fader = (label, icon, minus, plus) => ({ label, icon, minus: { label: minus, icon }, plus: { label: plus, icon } });
const volume = { label: 'Volume', icon: 'up', kind: 'value' };

// Labels and areas match the profiles that ship in the app.
export const apps = {
  music: {
    name: 'music', front: 'Music', value: 0.42, loop: true,
    profile: { edges: { left: { label: 'Brightness', icon: 'sun', minus: { label: 'Dimmer', icon: 'sun' }, plus: { label: 'Brighter', icon: 'sun' } }, right: volume, top: { ...fader('Track', 'next', 'Previous track', 'Next track'), once: true } }, centre: { up: run('Fill screen', 'full'), down: run('Screenshot', 'camera'), left: run('Left half', 'window'), right: run('Right half', 'window') }, click: { label: 'Play or pause', icon: 'play' } },
    set(v) { this.value = v; $('#s-music').style.setProperty('--v', v); $$('.vol').forEach(e => (e.textContent = `${Math.round(v * 100)}%`)); if (gain) gain.gain.setTargetAtTime(loud(v), audio.currentTime, 0.02); },
    dim: 1,
    step(area, n) { if (area === 'top') { track = (track + n + 3) % 3; $('#track').textContent = tracks[track]; $('#s-music .art').dataset.track = track; } else { this.dim = clamp(this.dim + n * 0.08, 0.5, 1); $('#display').style.setProperty('--dim', this.dim); } },
    run(d) { const p = $('#s-music .player'); if (d === 'down') { p.classList.remove('shot'); void p.offsetWidth; p.classList.add('shot'); } else p.dataset.place = p.dataset.place === d ? '' : d; },
    async demo({ at, glide, wait, release }) {
      at(0.93, 0.72); await wait(1000); await glide(0, -0.24, 1100); await wait(500); await glide(0, 0.09, 700); await wait(700); release();
      await wait(1000); at(0.36, 0.07); await wait(500); await glide(0.2, 0, 700); await wait(900); release(); await wait(900);
    },
  },
  browser: {
    name: 'browser', front: 'Safari', profile: { edges: { left: fader('Zoom', 'zoomIn', 'Zoom out', 'Zoom in'), right: volume, top: fader('Tab', 'tabs', 'Previous tab', 'Next tab') }, centre: { up: run('Reopen tab', 'undo'), left: run('Back', 'back'), right: run('Forward', 'forward') } },
    step(area, n) { area === 'top' ? showTab(tab + n) : showZoom(zoom + n * 0.125); }, run(d) { if (d !== 'up') showTab(tab + (d === 'right' ? 1 : -1)); },
    async demo({ at, glide, wait, release }) { at(0.3, 0.07); await wait(1000); await glide(0.26, 0, 1000); await wait(700); release(); await wait(900); at(0.07, 0.8); await wait(400); await glide(0, -0.55, 1200); await wait(700); release(); },
  },
  editor: {
    name: 'editor', front: 'VS Code', profile: { edges: { left: fader('Zoom', 'zoomIn', 'Zoom out', 'Zoom in'), right: volume, top: fader('Tab', 'tabs', 'Previous tab', 'Next tab'), bottom: fader('Problem', 'warn', 'Previous problem', 'Next problem') }, centre: { up: run('Reopen editor', 'undo'), down: run('Terminal', 'term') } },
    step(area, n) { area === 'top' ? showFile(file + n) : area === 'left' ? showSize(size + n) : showProblem(problem + n); }, run(d) { if (d === 'down') $('#s-editor .term').classList.toggle('on'); },
    async demo({ at, glide, wait, release }) { at(0.3, 0.94); await wait(900); await glide(0.26, 0, 1100); await wait(900); release(); await wait(800); at(0.5, 0.4); await wait(300); await glide(0, 0.3, 600); await wait(900); release(); },
  },
  agents: {
    name: 'agents', front: 'T3 Code', profile: { edges: { left: fader('Prompt', 'msg', 'Previous prompt', 'Next prompt'), right: volume, top: fader('Session', 'stack', 'Previous session', 'Next session'), bottom: fader('File', 'file', 'Previous file', 'Next file') }, centre: { up: run('Read request', 'hand'), down: { ...run('New session', 'plus'), confirm: true }, left: run('Open changes', 'diff'), right: run('Open session', 'open') }, click: { label: 'Next needing you', icon: 'bell' } },
    begin() { prompt = changed = -1; showCard(); },
    title(area) { return { top: sessions[session].name, left: prompts[prompt]?.[0], bottom: files[changed]?.[0] }[area] ?? ''; },
    detail(area) { return { top: sessions[session].status, left: sessions[session].name, bottom: changed < 0 ? '' : `+${files[changed][2]} −${files[changed][3]}` }[area] ?? ''; },
    step(area, n) {
      if (area === 'top') return showSession(session + n);
      // A first slide shows the first one, so nothing is skipped.
      if (area === 'left') prompt = prompt < 0 ? 0 : (prompt + n + prompts.length) % prompts.length; else changed = changed < 0 ? 0 : (changed + n + files.length) % files.length;
      showCard();
    },
    // The one deliberate step: a click sends the prompt or opens the file that is on screen.
    click() {
      if (prompt >= 0 && !waiting()) { report(session, 'busy', 'Working', `You sent: ${prompts[prompt][1]}`); prompt = -1; showSession(session); return 'Sent'; }
      if (changed >= 0) { $('#s-agents .detail').dataset.view = 'diff'; return 'Opened'; }
    },
    run(d) { if (d === 'down') $('#a-text').textContent = 'A new session would open in Terminal.'; $('#s-agents .detail').dataset.view = { left: 'diff', right: 'session', up: 'request', down: 'status' }[d]; },
    async demo({ at, glide, wait, release, click }) {
      report(1, 'done', 'Finished', 'Finished its turn. Seven files changed.'); showSession(0);
      const pad = $('#pad'); // one step is 30 pixels, whatever size the pad is
      at(0.3, 0.07); await wait(1000); await glide(40 / pad.clientWidth, 0, 700); await wait(900); release(); await wait(500);
      at(0.07, 0.78); await wait(400); await glide(0, -70 / pad.clientHeight, 1000); await wait(1600); click(); await wait(1100); release();
    },
  },
};
apps.music.set(0.42); showTab(0); showFile(0); showProblem(0); showSession(0);
