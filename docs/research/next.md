# What to build next: AI tools, feature gaps, memory

Checked: 2026-12-25. Companion to [agents.md](agents.md) and [competitors.md](competitors.md).

| Label | Meaning |
|---|---|
| **D** | Documented: the maker's docs, official repo or own site |
| **L** | Seen locally with `--help`, a list command or a shipped file |
| **N** | Not available, or none found |
| **?** | Not verified. Test before relying on it |

Installed here: Claude Code 2.1.358, codex-cli 0.179.0, T3 Code 0.1.16, cursor-agent 2026.05.16, Antigravity CLI (agy) 1.6.1, the Cursor 3.36.4 app. Other tools are from docs alone. No agent session was started, no setting changed, no hook run, no deep link opened, no rival app downloaded. `claude agents --json`, `t3 thread list --json` and `agy usage --json` were run with just field names and counts kept (`agy usage` reported 0 tokens).

## Five findings that change the plan

1. **Grok Build is what Cursor is now called** (30 November 2026). The Cursor editor is the Grok Build desktop app, and the `grok` TUI is its terminal companion, running Cursor's agent harness. T3 Code's label is right. The app is still `Cursor.app` and links still use `cursor://`; `grok://` opens nothing. D: [announcement](https://forum.cursor.com/t/cursor-is-now-grok-build/179623), [deeplinks](https://docs.grok.com/build/agents-window/reference/deeplinks).
2. **Other tools read Claude Code's hook file.** Both Grok Build surfaces load `~/.claude/settings.json` hooks by default, so Swaypad's installed hooks run inside them. Their field names differ, so today those events are probably dropped, or could be shown as Claude Code sessions (?). D: [TUI](https://docs.grok.com/build/features/hooks), [desktop](https://docs.grok.com/build/agents-window/reference/third-party-hooks).
3. **Two supported ways to send a follow-up now exist:** `codex queue` and `t3 thread send`. Claude Code can too, for background and ended sessions.
4. **BetterTouchTool already controls Codex:** start a task, send a message, stop, fork, open, approve and decline, from any trigger. D: [actions](https://folivora.ai/features/actions/). "Deeper AI integration" has to mean many agents on one guide, with what you are about to do shown first.
5. **Gemini CLI was replaced by Antigravity CLI** for unpaid and Google One users on 18 June 2026. D: [banner](https://geminicli.com/docs/hooks/).

---

# Part A. AI tools

## A1. Summary

| Tool | Events | List as JSON | Open exact session | Send to an existing session | Permission visible | Usage left | ACP |
|---|---|---|---|---|---|---|---|
| Claude Code | D | D L | D L (terminal) | D, background or ended | D | D (status line) | adapter |
| Codex | D | D (experimental) | D (CLI, link) | D L `codex queue` | D | D L (app-server) | adapter |
| T3 Code | D (MCP events) | L, per project | D (https) | L `t3 thread send` | flag, no detail | N | N |
| Grok Build TUI | D | N (text) | D | D headless; open elsewhere ? | ? | N (screen) | D |
| Grok Build desktop (Cursor) | D | N | N | N | N | N | D |
| cursor-agent (old CLI) | as desktop ? | N | L `--resume` | L, headless | N | N | D |
| Gemini CLI | D | N (text) | D | D `--resume` ? | ? | N | D |
| Antigravity (agy) | D | N (text) | L | L, headless | N (no hook) | **L JSON** | D L |
| OpenCode | D | D (HTTP) | D (HTTP), TUI ? | **D HTTP** | D | N | D |
| Copilot CLI | D | ? | D | D headless | D | N | D |
| Amp | D (plugins) | ? | D | D ? | N | N | N |
| Kiro CLI | D | ? | D | ? | D | N | D |
| Droid | D | ? | D | D `droid exec -s` | D | N | D |
| Pi | D (extensions) | N | ? | D RPC, own process | N | N | adapter |
| Muse Code | D | ? | D | ? | D | N | D |

## A2. Claude Code

1. **Hooks** (D). `~/.claude/settings.json`; shape and payloads in [agents.md](agents.md). Events now also include `PermissionDenied`, `PostToolBatch`, `TaskCreated`, `TaskCompleted`, `TeammateIdle`, `CwdChanged`, `Elicitation`, `PreModelSwitch`. https://code.claude.com/docs/en/hooks
2. **List** (D, L). `claude agents --json [--all] [--cwd <p>]`. Each row has `pid, cwd, kind, startedAt, sessionId, name, status`. https://code.claude.com/docs/en/agent-view
3. **Open** (D, L). `claude --resume <id>`; `claude attach <id|name>` (background); `claude --desktop --resume <id>`. `claude-cli://open?q=&cwd=&repo=` opens a **new** session with the prompt typed but unsent. No resume link. https://code.claude.com/docs/en/deep-links
4. **Start** (L): `claude [--bg] --model <alias|id> --effort low|medium|high|xhigh|max -n <name> "<prompt>"`.
   **Follow-up** (D, v2.1.285+): in a terminal, `claude --resume <id> "<prompt>"` sends the prompt to a running **background** session as its next turn, then attaches. It is not sent if it starts with `/` or `!`, or while the session waits on a question. No documented way to send into an **interactive** session open in another window (N); resuming it would run it twice. https://code.claude.com/docs/en/sessions
5. **Permissions** (D): `PermissionRequest` hook with the full `tool_input`; `waitingFor` in the list.
6. **Usage** (D): the status line script receives `rate_limits.five_hour.used_percentage`, `.resets_at`, `rate_limits.seven_day.*`, `context_window.used_percentage`, `effort.level`. https://code.claude.com/docs/en/statusline. `statusLine` is a single slot: if one exists, wrap it and pass its output through, never replace it.
7. ACP through the [claude-agent-acp adapter](https://github.com/zed-industries/claude-agent-acp) (D).

## A3. Codex

1. **Hooks** (D): `~/.codex/hooks.json`, trust with `/hooks`. See [agents.md](agents.md). https://learn.chatgpt.com/docs/hooks
2. **List** (D, L): app-server `thread/list`, `thread/loaded/list` (experimental). `codex agents` has no JSON. https://learn.chatgpt.com/docs/app-server
3. **Open** (D): `codex resume <id|name> ["<prompt>"]`; `codex://threads/<id>`; new with text prefilled: `codex://threads/new?prompt=&path=`. https://learn.chatgpt.com/docs/reference/commands
4. **Follow-up** (D, L):
   `codex queue --thread <uuid|exact name> --message "<text>" [--resume]`
   Text alone, uses the session's model. `--resume` needs a running local daemon. https://learn.chatgpt.com/docs/developer-commands?surface=cli
   Also app-server `turn/start` (takes `effort`, `model`) and `turn/steer`. Headless: `codex exec resume <id> "<prompt>" -m <model>`.
   **Start**: `codex -m <model> -C <dir> "<prompt>"`. Effort: `-c model_reasoning_effort=<level>` (help calls `-c` deprecated) or `-p <profile>`. Levels per model come from `model/list`.
   Delivery of a queued message to a TUI that is open now is expected through the shared background server, not with `--no-daemon` (?).
5. **Permissions** (D): `PermissionRequest` hook. The TUI now uses a shared background server, and `codex app-server proxy` (L) connects to it. That may give live status and approvals for open sessions. **Worth a spike** (?).
6. **Usage** (D, L schema): `account/rateLimits/read` returns `primary`/`secondary` `{usedPercent, windowDurationMins, resetsAt}`; `account/usage/read`.
7. [codex-acp adapter](https://github.com/agentclientprotocol/codex-acp) (D).

## A4. T3 Code

1. **Events** (D): MCP events on `/mcp` (`thread.needs_input`, `thread.run_settled`). No hooks. https://github.com/pingdotgg/t3code/tree/v0.1.16/docs/user
2. **List** (L): `t3 thread list --project <path> --json`. There is no all-projects list.
3. **Open** (D): the row's `https` link. `t3code://threads/<env>/<thread>` is in the app but not in the user docs. `t3 app <path>` opens a project.
4. **Send** (L help): `t3 thread send <threadId> "<msg>" [--wait] [--json]`. "A busy thread gets it as its next turn; nothing is interrupted." **A thread waiting on a question takes it as the answer**, so block sending when `waitingForInput` unless the guide says "answer".
   **Start** (L help): `t3 thread start <project> "<msg>" --provider <id> --model <slug> --option effort=high` (Claude) or `--option reasoningEffort=high` (Codex), `[--worktree <ref>]`. `t3 thread configure <id>` shows or changes model and options.
   The server owns threads, so this works while the thread is open in the app.
5. A waiting flag and an event kind; no command text.
6. N. 7. N.

T3 drives other agents, so their hooks may report the same work again. De-duplicate by folder and time, and test (?).

## A5. Grok Build (xAI), including Cursor

### Terminal UI (`grok`, not installed here)
1. **Hooks** (D): `~/.grok/hooks/*.json`, `<project>/.grok/hooks/*.json` (needs `/hooks-trust`), Claude's format. Events: `SessionStart`, `SessionEnd`, `UserPromptSubmit`, `PreToolUse`, `PostToolUse`, `PostToolUseFailure`, `PermissionDenied`, `Stop`, `StopFailure`, `Notification`, `SubagentStart`, `SubagentStop`, `PreCompact`, `PostCompact`. No `PermissionRequest`. stdin is camelCase (`hookEventName, sessionId, cwd, workspaceRoot, toolName, toolInput`); env has `GROK_HOOK_EVENT`, `GROK_SESSION_ID`, `GROK_WORKSPACE_ROOT`. Also reads `.claude/settings.json` and `.cursor/hooks.json` (off with `[compat.claude] hooks = false`). https://docs.grok.com/build/features/hooks
2. **List**: `grok sessions list` for the current folder; no JSON documented (N). `grok dashboard` shows Needs input, Working, Idle, Completed, Failed, on screen. https://docs.grok.com/build/features/sessions
3. **Open** (D): `grok --resume <id>`. No link found.
4. **Send** (D): `grok -p "<prompt>" -r <id> -m <model> --effort <level> --output-format json`; `-s <uuid>` names a new session. Start interactive: `grok --cwd <p> -m <m> --effort <e>`. The dashboard can reply to open sessions; no command for that found (N). https://docs.grok.com/build/cli/headless-scripting
5. A `Notification` event exists; whether it fires for permission prompts is ?.
6. `/usage` on screen; a weekly pool. No machine-readable surface (N). https://docs.grok.com/x-subscription/usage-limits
7. `grok agent stdio` (D).

### Desktop app (formerly Cursor)
1. **Hooks** (D): `~/.cursor/hooks.json` or `<project>/.cursor/hooks.json`:
   `{"version":1,"hooks":{"stop":[{"command":"<helper> grok-desktop","timeout":5}]}}`
   Events include `sessionStart`, `sessionEnd`, `beforeSubmitPrompt`, `preToolUse`, `postToolUseFailure`, `beforeShellExecution`, `stop` (`status`: completed, error, aborted), `subagentStop`. stdin: `conversation_id, hook_event_name, workspace_roots, cursor_version, user_email, transcript_path`. **Drop `user_email` and `transcript_path`.** https://docs.grok.com/build/agents-window/hooks
   **Never register on a permission hook** (`preToolUse`, `beforeShellExecution`, `beforeMCPExecution`, `beforeReadFile`): an invalid or empty reply blocks the action.
2. N. 3. N for an existing chat; `cursor://anysphere.cursor-deeplink/prompt?text=` prefills a new prompt and never runs it (D). 4. N (a `stop` hook can return `followup_message`, which changes the agent's behaviour; not recommended). 5. N. 6. N. 7. `agent acp` (D, [ACP list](https://agentclientprotocol.com/get-started/agents)).

The old `cursor-agent` (L) has `--resume [chatId]`, `--model`, `-p --output-format json`, `--workspace`, `create-chat`, no effort flag and no JSON session list. Do not build for it.

## A6. Antigravity (agy), and Gemini CLI

1. **Hooks** (D): `~/.gemini/config/hooks.json` or `.agents/hooks.json`:
   ```json
   {"swaypad":{"SessionStart":[{"type":"command","command":"<helper> agy"}],
               "Stop":[{"type":"command","command":"<helper> agy"}]}}
   ```
   Events: `SessionStart`, `PreInvocation`, `PostInvocation`, `PreToolUse`, `PostToolUse`, `Stop`. stdin: `conversationId, workspacePaths, cwd, hookEventName, transcriptPath, lastUserInput` (drop the last two). Do not register `PreToolUse`. What an empty reply does on each event is ?. https://antigravity.google/docs/hooks/
2. **List** (L): `agy conversations list` (text); `agy agentview --needs-you` (interactive).
3. **Open** (L): `agy --conversation <id>` (also `--resume`, `-r`). `antigravity://` is registered; no documented conversation link.
4. **Send / start** (L): `agy [--conversation <id>] -p "<prompt>" --model <slug> --effort none|low|medium|high|xhigh|max`; `-i "<prompt>"` stays interactive. `agy models` lists slugs. Sending into one that is open now is ?.
5. No permission-request hook (N).
6. **Usage** (L): `agy usage --json` → `command.data.groups[].buckets[]` with `id, window (weekly|5h), remaining_fraction, reset_time`. The cleanest limit surface found.
7. `agy acp` (L).

**Gemini CLI** (paid and enterprise users still have it): hooks in `~/.gemini/settings.json` including `SessionStart`, `BeforeTool`, `AfterAgent`, `Notification`; `--list-sessions`, `--resume <id>`, `--acp`. D: [hooks](https://geminicli.com/docs/hooks/), [sessions](https://geminicli.com/docs/cli/session-management/). Low priority.

## A7. OpenCode

1. **Plugins** (D): `~/.config/opencode/plugins/*.ts`. Events `permission.asked`, `permission.replied`, `session.status`, `session.execution.started|succeeded|failed|interrupted`. https://opencode.ai/docs/plugins/
2. **List** (D): `GET /api/session`, `GET /api/session/active`. One shared background service holds all local sessions. https://opencode.ai/docs/build/api
3. **Open**: by id over HTTP (D); TUI flag ?.
4. **Send** (D): `POST /api/session/{id}/prompt`; `POST /api/session/{id}/model`; `POST /api/session` creates. Works for sessions open in any client of the shared service. Effort flag ?.
5. (D) `GET /api/session/{id}/permission`.
6. Session statistics, not limits (N).
7. `opencode acp` (D).

The service needs authentication; see the API page before building (?).

## A8. GitHub Copilot CLI

1. **Hooks** (D): `~/.copilot/hooks/*.json`, `.github/hooks/*.json`; also reads a repository's `.claude/settings.json`.
   `{"version":1,"hooks":{"agentStop":[{"type":"command","bash":"<helper> copilot","timeoutSec":5}]}}`
   **PascalCase event names give a snake_case payload** (`hook_event_name`, `session_id`), close to what Swaypad parses. Use `notification` (types `permission_prompt`, `elicitation_dialog`, `agent_idle`) for "needs you": `permissionRequest` fires before the rules run, so it does not mean a prompt is on screen. https://docs.github.com/en/copilot/reference/hooks-reference
2. ?. 3. (D) `copilot --resume=<id>`, `--session-id <id>`.
4. (D) `copilot --session-id <id> -p "<prompt>" --model <m> --effort low|medium|high|xhigh|max`. Into one open now: N. https://docs.github.com/en/copilot/reference/copilot-cli-reference/cli-command-reference
5. Yes. 6. `/usage` covers the session (N for limits). 7. `copilot --acp --stdio` (D, public preview).

## A9. Amp, Kiro, Droid, Pi, Muse Code

**Amp** (D). Plugins in `.amp/plugins/` or `~/.config/amp/plugins/`: `session.start`, `agent.start`, `tool.call`, `tool.result`, `agent.end`; no session end. `amp threads list` (`--json` reported by third parties, ?), `amp threads continue T-…`, `-x "<prompt>"`. Threads live on Amp's servers. https://ampcode.com/docs/markdown/customize/plugins, https://ampcode.com/docs/markdown/threads

**Kiro CLI** (D). `~/.kiro/hooks/<id>.json` (V3): `{"version":"v1","hooks":[{"name":"Swaypad","trigger":"Stop","action":{"type":"command","command":"<helper> kiro"}}]}`. Triggers include `SessionStart`, `UserPromptSubmit`, `PreToolUse`, `PostToolUse`, `PermissionRequest` (CLI 3.4+), `Stop`, `SessionEnd`. Payload already uses `hook_event_name, cwd, session_id`. `kiro-cli chat --list-sessions`, `--resume-id <id>`, `--model`, `kiro-cli acp`. https://kiro.dev/docs/hooks, https://kiro.dev/docs/hooks/types, https://kiro.dev/docs/reference/cli-commands

**Droid / Factory** (D). `~/.factory/hooks.json`, Claude-shaped: `PreToolUse`, `PostToolUse`, `UserPromptSubmit`, `Notification` (`permission_prompt`, `idle_prompt`), `Stop`, `SessionStart`, `SessionEnd`. `PermissionRequest` is ignored. `droid --resume <id>`; `droid exec -s <id> -m <model> -r <effort> "<prompt>"` (note `-r` means effort in `exec`). https://docs.factory.com/harness/hooks, https://docs.factory.com/droid-cli/cli-reference

**Pi** (D). TypeScript extensions in `~/.pi/agent/extensions/` (`session_start`, `tool_call`, `session_shutdown`). `pi --mode rpc` drives a process you start: `{"type":"prompt","message":"…"}`. No built-in permission gate. https://docs.earendil.com/pi/latest/extensions, https://docs.earendil.com/pi/latest/rpc

**Muse Code** (Meta, D). `.muse/hooks.json` or the `hooks` block of `~/.config/muse/settings.json` (which must have `"schema_version": 1`). Claude-like events including `PermissionRequest`, `Notification`, `Stop`, `StopFailure`, `SessionEnd`. `/resume`, `muse resume <id>`, `muse exec`, `muse acp`. Payload fields ?. https://dev.meta.ai/docs/muse-code/extending

Others worth knowing: Qwen Code, Cline, Goose, JetBrains Junie and Augment all speak ACP.

## A10. Common standards

| Standard | Covers | Does not cover |
|---|---|---|
| **Claude-shaped command hooks** (JSON on stdin) | Claude, Codex, Grok Build, Copilot, Droid, Kiro, Muse; Gemini and Antigravity are close | Event and field names differ; a small normaliser is needed |
| **[ACP](https://agentclientprotocol.com/)** (JSON-RPC over stdio): `session/new`, `session/prompt`, optional `session/list` and `session/load`, config options | Grok, Cursor, Gemini, Antigravity, Copilot, Kiro, OpenCode, Droid natively; Claude, Codex, Pi by adapter | It drives a process **you** start. It does not watch the session the user has open in a terminal. Good for "start and send", not for "watch" |
| **[Agent Plugins 1.1.0](https://agent-plugins.org/)** portable `hooks.json` | `SessionStart`, `UserPromptSubmit`, `PreToolUse`, `PostToolUse`, `Stop` | No permission or session-end event |

**Recommendation:** one helper with a normaliser, not ACP, for status. Consider an ACP client later.

## A11. Ranked adapters

Size: S = config writer and field mapping; M = new protocol or plugin; L = a new client.

| # | Build | Size | Minimal exact implementation |
|---|---|---|---|
| 1 | **Normaliser and correct naming** | S | In `HookIntake`, accept `session_id` / `sessionId` / `conversation_id` / `conversationId`; `cwd` / `workspaceRoot` / `workspace_roots[0]` / `workspacePaths[0]`; `hook_event_name` / `hookEventName`, mapped to one spelling. Name the agent `grok` if `GROK_HOOK_EVENT` is set or `cursor_version` is present, whatever the argument says. Capture one live payload per tool (keys only) first |
| 2 | **Codex send and limits** | S | Send: `codex queue --thread <id> --message <text>` (pass as arguments, never through a shell string). Limits: `codex app-server` over stdio, `initialize`, `account/rateLimits/read`, exit |
| 3 | **T3 send and start** | S | `t3 thread send <id> -` with the prompt on stdin; `t3 thread start <path> - --provider … --model … --option …`. Refuse send while `waitingForInput` |
| 4 | **Antigravity** | S | The two hooks in A6; `agy usage --json`; open with `agy --conversation <id>` |
| 5 | **Grok Build** | S | TUI: `~/.grok/hooks/swaypad.json` with `SessionStart, UserPromptSubmit, PostToolUse, PostToolUseFailure, Notification, Stop, StopFailure, SessionEnd`. Desktop: `~/.cursor/hooks.json` with `sessionStart, beforeSubmitPrompt, stop, sessionEnd`. De-duplicate the copy that arrives through Claude's file |
| 6 | **Claude send and limits** | M | Ended or background session: Terminal running `claude --resume <id> "<text>"`. Interactive and running: show "switch to it" and copy the prompt. Limits: status line wrapper writing the `rate_limits` numbers to a private file |
| 7 | **Copilot, Droid, Kiro, Muse** | S each | A hooks file each (A8, A9); same helper |
| 8 | **OpenCode** | M | A plugin file that runs `swaypad-hook opencode` with `{session_id, cwd, hook_event_name}` on the events in A7. HTTP send later |
| 9 | Amp, Pi | M each | Same idea as 8, using their plugin or extension events |
| 10 | Generic ACP client | L | Defer |
| – | cursor-agent, Gemini CLI | – | Skip |

Safety rules for all of them: the helper prints nothing and exits 0; never register a hook that can gate a tool where an empty reply blocks; never approve from a gesture; back up and merge config files; keep no prompts, replies or transcripts.

---

# Part B. Feature gaps

## B1. Matrix

✓ stated on the official page; "–" not stated (it may still exist). Sources: **BTT** [features](https://folivora.ai/features/), [actions](https://folivora.ai/features/actions/) · **ZW** [ZincWolf](https://zincwolf.app/trackpad) · **T2** [Trackpad2](https://github.com/ankitsny/trackpad2) · **MP** [MacPad](https://github.com/samrat2825/macpad) · **TS** [TrackStudio](https://trackstudio.xyz/) · **SL** [Slidr](https://slidr.xyz/) (taken from [competitors.md](competitors.md); the site failed to load today with a TLS error) · **BR** [Brink](https://zerowing.in/brink/) · **PR** [Padrail](https://padrail.xyz/) · **SS** [SlideSense](https://github.com/shashvat1965/slidesense). **SW** = Swaypad today.

| Feature | BTT | ZW | T2 | MP | TS | SL | BR | PR | SS | SW |
|---|---|---|---|---|---|---|---|---|---|---|
| Held key turns the pad into controls | ✓ (modifier triggers) | ✓ | ✓ | ✓ | to draw areas | optional | optional | – | optional | ✓ |
| Edge sliders | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| Per-app layouts | ✓ | ✓ | ✓ | ✓ | ✓ | pause per app | – | edge adapts | – | ✓ |
| On-screen pad or guide | menus, HUD | ✓ | ✓ | ✓ | ✓ | native HUD | HUD | HUD | HUD | ✓, names each action |
| Haptics | ✓ | ✓ | ✓ | – | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| Buttons or corners to tap | ✓ | 1–8 | ✓ | up to 8 | corners | – | corners | – | corner mute | – |
| Draw shapes | ✓ | ✓ | – (not built) | ✓ | – | – | – | – | – | – |
| Browser tab carousel | – | switch tabs | ✓ | – | – | – | – | switch tabs | – | tab steps |
| Clipboard history | ✓ | separate app | – | snippets | – | – | – | ✓ on an edge | – | – |
| Window or app switcher | ✓ windows | switch apps | – | app buttons | app switcher | – | – | desktops | – | – |
| Microphone mute | ✓ | – | in Zoom, Teams | – | – | – | – | – | – | meeting apps |
| Undo/redo scrub | – | ✓ | – | buttons | custom area | – | – | ✓ | – | – |
| Run Shortcuts / scripts | ✓ / ✓ | ✓ / – | ✓ / AppleScript | – | – | – | – | – | – | ✓ / shell |
| Layout export/import | ✓ presets | ✓ | ✓ | – | – | – | – | – | – | ✓ |
| AI assistant that edits setup; MCP | ✓ | – | – | – | – | – | – | – | – | – |
| Coding-agent control | ✓ Codex | ready-made pad (Claude, ChatGPT, Codex, Grok Build) | – | – | – | – | – | – | – | Claude, Codex, T3 status |
| Price | $15 / $25 | $19.99 | free, MIT | free, MIT | $5 | $4.99 | free | free | free, MIT | free, MIT |

## B2. What each has that the others mostly lack

- **BTT:** 650+ actions, Magic Mouse, Stream Deck and macro pads, floating menus, window management, clipboard manager, window switcher, AI assistants with computer use, MCP server, `bttcli`, Codex Controller actions.
- **ZincWolf:** 42 ready-made pads, shapes you teach, keyboard-brightness and seek sliders, two custom slider actions.
- **Trackpad2:** Cover Flow of open tabs, now-playing scrub, external-monitor brightness.
- **MacPad:** lock the pad on, draw on screen, camera mirror, presenter notes, a game.
- **TrackStudio:** corners and hand-drawn areas. **Slidr:** simplest, up to 3 Macs.
- **Brink:** keyboard light, Magic Mouse, a choice of corner actions.
- **Padrail:** clipboard history on an edge (slide to pick, lift to paste), edges that adapt to the app, a Windows version.
- **SlideSense:** quarter steps, works without Accessibility.
- Also seen: [EdgeBar](https://edgebar.xyz/) ($9, keyboard backlight), [Haptiker](https://haptiker.app/) ($7.99, app switching on the bottom edge), [Multitouch](https://multitouch.app/) (includes Rectangle Pro).

Swaypad today: a guide that previews each action, a reason when one fails, live sessions from three agents, permission text in full, public APIs without the private multitouch framework.

## B3. Candidate features

Value and novelty: high, medium, low. "Novel" means not stated on the pages above.

| Feature | Value | Novel | Feasibility, public API and permission | Verdict |
|---|---|---|---|---|
| Prompt deck (slide, preview, click to send) | High | High across agents; BTT can send a fixed message to Codex | `codex queue`, `t3 thread send`, Claude as in A2. No permission for those. Click to confirm; show target session and full text | **Build** |
| Effort and model dial for a new session | High | High | Flags exist for Claude, Codex, T3, agy, Grok, Copilot. Read lists where offered (`model/list`, `agy models`). No permission | **Build** |
| Send selected text to an agent | High | Medium (BTT has selection to assistant) | `kAXSelectedTextAttribute` or a ⌘C: Accessibility. Then send as above | Build with the deck |
| Diff scrub | High | High | `git diff --numstat HEAD` plus untracked files; no permission. It is the folder's diff, not the agent's: say so | **Build** |
| Fleet glance (a light per session) | High | Medium (notch apps do it, without a trackpad) | Already have the data. No permission | **Build** |
| Next-needs-you jump | High | Already shipped | Improve with the exact-tab jump below | Improve |
| Undo/redo scrub | Medium | Low (ZincWolf, Padrail) | ⌘Z / ⇧⌘Z per step: Accessibility. Some apps group undo oddly | Cheap, add |
| Clipboard history scrub | Medium | Low (Padrail) | `NSPasteboard`; recent macOS asks before reading other apps' copies; must skip concealed types; Accessibility to paste. Holds private data | Skip for now |
| Window switcher scrub | Medium | Low (BTT) | Titles and raise through Accessibility; activation from a background app needs testing | Later |
| App volume | Medium | Medium | No simple per-app volume. Core Audio process taps (14.2+) need system audio recording permission; AppleScript covers Music and Spotify | Skip |
| Microphone mute | Medium | Low (BTT) | Core Audio input mute; no permission expected (?) | Add, show state |
| Timer dial | Low to medium | Medium | Trivial; no permission with our own HUD and sound | Later |
| Learn a shortcut by pressing it | High for setup | Low | Local key monitor in Swaypad's window; no permission | **Build** |
| Any menu command as an action, read live | High | High against edge apps; BTT can use menus | `kAXMenuBarAttribute` and `AXPress`: Accessibility. `MenuVerifier` already walks the menu. Store the menu path; titles are localised | **Build** |
| Agent writes a profile (`swaypad` CLI, MCP) | High | Medium (BTT assistants create triggers) | A JSON schema, `swaypad profile validate` and `propose`; the app shows a diff and every command, the user approves. No permission | **Build** |
| Per-website profiles | Medium | Medium | Safari/Chrome URL by Accessibility or Apple Events (Automation prompt). Match the host, store no URLs | Later |
| Import from BTT | Low | Medium | Preset JSON; BTT's finger gestures do not map to edges. Shortcuts could be imported | Skip |
| Shareable profile links | Medium | Medium | `swaypad://` scheme; size limit; same approval screen, shell commands shown | Later, with the CLI |

## B4. Further ideas

1. **Jump to the exact terminal tab.** Get the session's process tty, then select that tab: Terminal.app's scripting dictionary has `tty` per tab (L); iTerm2 sessions and tmux panes have one too (?). Needs the Automation prompt (tmux needs none). This removes "switch to it yourself".
2. **Limits gauge on the guide.** 5-hour and weekly left for Claude, Codex and agy, with reset time (A2.6, A3.6, A6.6).
3. **Stop the selected session,** with a click to confirm: Codex `turn/interrupt` (needs the shared server, ?), `claude stop <id>` for background sessions. Stopping is the safe direction; approving stays out.
4. **Second opinion.** Send the selected project's uncommitted changes to a different agent for review (`codex review`, or a fixed prompt elsewhere). It costs tokens, so confirm.
5. **Keep the Mac awake while a session is working,** with a light on the guide. Public power assertion, no permission.
6. **Project scrub.** Slide through folders with recent sessions, then open it in an editor, a terminal, or `t3 app <path>`.

---

# Part C. Memory

## C1. Published RAM figures

- **BetterTouchTool:** no specification. The developer wrote that "175MB is completely normal" unless you use very basic features ([forum, November 2025](https://community.folivora.ai/t/memory-consumption/45603)). Later [release notes](https://updates.folivora.ai/bettertouchtool_release_notes.html) say a recent version uses "considerably less memory" in the background, with no number. Do not quote 175 MB as the current figure.
- **ZincWolf, Trackpad2, MacPad, TrackStudio, Slidr, Brink, SlideSense, Padrail:** none found. SlideSense claims idle CPU of 0.0%; TrackStudio states a 6.6 MB download. Neither is memory.

## C2. What to measure

| App | Get it | Version | Without licence or permission | Terms that matter |
|---|---|---|---|---|
| BetterTouchTool | `brew install --cask bettertouchtool` (https://folivora.ai/releases/btt6.1253-2026122204.zip) | 6.1253 | 45-day trial, no account (D). Needs Accessibility to do its job; launch without it ? | [Terms](https://folivora.ai/buy#license-terms): no benchmarking clause seen |
| ZincWolf Trackpad | https://api.zincwolf.app/v1/trackpad/download | 2.0.3 (file name) | Asks for a licence key; no trial stated; what runs unactivated ?. Needs Accessibility | [Terms](https://zincwolf.app/terms): no copying, redistributing, taking apart or getting round the licence check |
| Trackpad2 | https://github.com/ankitsny/trackpad2/releases/download/v0.1.4/Trackpad2.dmg | 0.1.4 | No licence. Opens a Welcome window; pad needs Accessibility | MIT |
| MacPad | https://github.com/samrat2825/macpad/releases/download/v0.9.0/MacPad-0.9.0.dmg | 0.9.0 | No licence; not notarized; needs Accessibility to work | MIT |
| TrackStudio | https://trackstudio.xyz/downloads/TrackStudio-1.1.dmg | 1.1 | 3-day trial, no card; edges work without Accessibility (D) | [Terms](https://trackstudio.xyz/terms): do not redistribute or publish the app; no benchmarking clause seen |
| Slidr | https://slidr.xyz/Slidr.dmg (from a search listing; TLS failed here) | 1.3.2 ([Setapp](https://setapp.com/apps/slidr)) | 3-day trial; $4.99, up to 3 Macs | Terms not read (?) |
| Brink | https://github.com/MuhammadaliMS/brink-releases/releases/download/v1.0.12/Brink.dmg | 1.0.12 | Free; notarized; asks for Accessibility | No licence file or terms page found |
| SlideSense | https://github.com/shashvat1965/slidesense/releases/download/v0.1.3/SlideSense-0.1.3.zip | 0.1.3 | Free; ad-hoc signed; side edges work without permission | MIT |
| Padrail | https://github.com/iancona/padrail/releases/download/v1.3.3/Padrail.dmg | 1.3.3 | Free; notarized; opens settings; volume needs no permission | No licence file found |

Homebrew: BetterTouchTool has a cask; none was found for the other names.

**Method notes for the runner.** It has no trackpad, so this measures idle memory, not use. Apps built on the private multitouch framework may behave differently with no device. Record for each app what was on screen (permission prompt, licence window, or running). Use `footprint` (physical footprint), not RSS, after the same settle time, several launches. Do not upload rival binaries as workflow artifacts. Publish the method and versions beside any number.

---

# Top 8 for the next release

1. **Hook normaliser with Grok Build, Antigravity, Copilot, Droid and Kiro adapters.** Fixes possible mislabelled or lost events and is the cheapest route to "one for all".
2. **Fleet glance with exact-tab jump.** One hold shows who needs you, and one click lands on that tab.
3. **Prompt deck with selected text, sent to the chosen session.** Turns status into action through supported commands.
4. **Diff scrub.** See what an agent changed before you switch to it.
5. **Any menu command as an action, plus learn-by-pressing.** Makes Swaypad useful in every app, not the ones with a built-in profile.
6. **Limits gauge.** A two-second answer to "can I start another run?".
7. **Model and effort dial for a new session in this project.** Uses flags most agents already have.
8. **`swaypad` CLI so an agent can propose a validated profile.** Your agent writes the layout; you approve it.

Before shipping 1–3: capture one real payload per tool (keys only), and try `codex queue` and the Claude resume path against a throwaway session.
