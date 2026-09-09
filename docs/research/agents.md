# Coding agent integration surfaces

Checked: 2026-12-25 on macOS 15.6.1. Versions here: Claude Code 2.1.346, codex-cli 0.179.0, T3 Code 0.1.16. No hooks were installed, no settings changed, no agent session started, no deep link opened.

Three kinds of evidence, kept apart:

| Label | Meaning |
|---|---|
| **Documented** | In the maker's docs or official repo. |
| **Local** | Seen by running a read-only command or reading a shipped file on this Mac. |
| **Observed, undocumented** | In app code, but not in user docs. It can change without notice. |

Claude Code and Codex docs describe the newest release, which may be newer than the versions here. Hook payloads were taken from docs. **No hook was run, so no payload was captured from a live session.** Test each one before relying on it.

---

## 1. Claude Code

### 1.1 Hooks (Documented: https://code.claude.com/docs/en/hooks)

**Where.** `~/.claude/settings.json` (all projects), `.claude/settings.json`, `.claude/settings.local.json`. The file may not exist yet, in which case installing creates it.

**Shape.**
```json
{"hooks":{"<Event>":[{"matcher":"...","hooks":[{"type":"command","command":"...","args":[],"async":true,"timeout":5}]}]}}
```
With `args` set, the command runs directly with no shell. Without it, it runs through `sh -c`.

**Rules that matter.**
- `"async": true` (command hooks only) runs in the background and cannot block or decide anything.
- An async hook that prints JSON with `additionalContext` or `systemMessage` gets it passed to Claude on the next turn. For `SessionStart` and `UserPromptSubmit`, plain stdout is added to Claude's context. **So Swaypad's hook must print nothing and exit 0.** Exit 2 blocks; other codes show a non-blocking error.
- Async hooks can be killed at teardown in `-p` (non-interactive) mode.
- Default timeout 600 s; `UserPromptSubmit` 30 s; `SessionEnd` shares a 1.5 s budget that a per-hook timeout can raise.
- Interactive sessions need workspace trust before any settings hook runs. `disableAllHooks` and managed-only policies can switch hooks off. Swaypad should detect silence and say "not receiving events", not "idle".
- Edits to hook settings are picked up without restart. Hooks have no controlling terminal.

**Matchers.** `PermissionRequest` and `PostToolUseFailure` match the tool name. `SessionStart`: startup, resume, clear, compact, fork. `SessionEnd`: clear, resume, logout, prompt_input_exit, other. `Notification`: permission_prompt, idle_prompt, auth_success, auth_storage_failure, elicitation_dialog, elicitation_url_dialog, elicitation_complete, elicitation_response, agent_needs_input, agent_completed, quota_auto_resume_*, plugin_notification. `StopFailure`: rate_limit, authentication_failed, oauth_org_not_allowed, account_on_hold, billing_error, invalid_request, model_not_found, server_error, max_output_tokens, cloud_credential_error, unknown. `Stop` and `UserPromptSubmit` have none. A `|` separates several exact values.

**Fields common to events:** `session_id`, `prompt_id`, `transcript_path`, `cwd`, `scratchpad_dir`, `permission_mode` (default, plan, acceptEdits, auto, dontAsk, bypassPermissions), `effort`, `model`, `context_window`, `hook_event_name`, and `agent_id` / `agent_type` inside subagents. Not every event carries every field.

**stdin examples from the docs** (values are the docs' placeholders; paths shortened):

```json
// SessionStart. source: startup|resume|clear|compact|fork
{"session_id":"abc123","transcript_path":"…","cwd":"/Users/...","hook_event_name":"SessionStart",
 "source":"resume","model":"claude-opus-5","seconds_since_last_response":5400,"context_tokens":182340,
 "prompt_cache_likely_expired":true,"estimated_cache_write_usd":1.1396}

// UserPromptSubmit
{"session_id":"abc123","transcript_path":"…","cwd":"/Users/...","permission_mode":"default",
 "hook_event_name":"UserPromptSubmit","prompt":"Write a function to calculate the factorial of a number"}

// PermissionRequest (there is no tool_use_id)
{"session_id":"abc123","transcript_path":"…","cwd":"/Users/...","permission_mode":"default",
 "hook_event_name":"PermissionRequest","tool_name":"Bash",
 "tool_input":{"command":"rm -rf node_modules","description":"Remove node_modules directory"},
 "permission_suggestions":[{"type":"addRules","rules":[{"toolName":"Bash","ruleContent":"rm -rf node_modules"}],
   "behavior":"allow","destination":"localSettings"}]}

// Notification
{"session_id":"abc123","transcript_path":"…","cwd":"/Users/...","hook_event_name":"Notification",
 "message":"Claude needs your permission","notification_type":"permission_prompt"}

// Stop
{"session_id":"abc123","transcript_path":"…","cwd":"/Users/...","permission_mode":"default",
 "hook_event_name":"Stop","stop_hook_active":true,
 "last_assistant_message":"I've completed the refactoring. Here's a summary...",
 "background_tasks":[{"id":"task-001","type":"shell","status":"running","description":"tail logs",
   "command":"tail -f /var/log/syslog"}],
 "session_crons":[{"id":"cron-001","schedule":"0 9 * * 1-5","recurring":true,"prompt":"check the build"}]}

// StopFailure (it exists: an API error ended the turn; output is ignored)
{"session_id":"abc123","transcript_path":"…","cwd":"/Users/...","hook_event_name":"StopFailure",
 "error":"rate_limit","error_details":"429 Too Many Requests",
 "last_assistant_message":"API Error: Rate limit reached"}

// PostToolUseFailure
{"session_id":"abc123","transcript_path":"…","cwd":"/Users/...","permission_mode":"default",
 "hook_event_name":"PostToolUseFailure","tool_name":"Bash",
 "tool_input":{"command":"npm test","description":"Run test suite"},"tool_use_id":"toolu_01ABC123...",
 "error":"Exit code 1\nError: Cannot find module 'express'","is_interrupt":false,"duration_ms":4187}

// SessionEnd
{"session_id":"abc123","transcript_path":"…","cwd":"/Users/...","hook_event_name":"SessionEnd","reason":"other"}
```

**Behaviour notes.**
- `Stop` does not run when the user interrupts. There is a separate `Interrupt` event (docs: v2.1.335+).
- The `permission_prompt` notification waits about 6 seconds; `idle_prompt` about 60 seconds. `PermissionRequest` fires at once and is the faster signal.
- `agent_needs_input` and `agent_completed` fire only while agent view is open.
- `PermissionRequest` does not fire for sandbox network requests; the notification covers those.
- `PostToolUseFailure` does not fire for calls you reject.
- A `PermissionRequest` hook can return allow or deny. **Swaypad should not.** An async hook cannot.

Local: the 2.1.346 binary contains the strings `PermissionRequest`, `StopFailure`, `PostToolUseFailure`, `SessionStart`, `SessionEnd`, `UserPromptSubmit`, `Notification` and `Interrupt`. That supports, but does not prove, that they work in this version.

### 1.2 `claude agents --json`

Documented (https://code.claude.com/docs/en/agent-view) as the supported way to read session state from outside; the docs say not to read `~/.claude/jobs/`. It works without a terminal. `--all` adds finished background sessions; `--cwd` filters.

| Field | Documented meaning |
|---|---|
| `cwd`, `kind` (`interactive` or `background`), `startedAt` | Always present |
| `sessionId`, `name` | When set |
| `pid`, `status` (`busy`, `waiting`, `idle`) | While the process is alive |
| `waitingFor` | When `status` is `waiting`: "permission prompt", "input needed", "sandbox request", "worker request", "dialog open" |
| `id`, `state` (`working`, `blocked`, `done`, `failed`, `stopped`) | Background sessions |

Local run of `claude agents --json` (values removed): 9 entries, all `interactive`, each with only these keys:
```json
[{"pid":0,"cwd":"<path>","kind":"interactive","startedAt":0,"sessionId":"<uuid>","name":"<text>","status":"busy"}]
```
8 were `busy`, 1 `idle`. No `waiting` session existed at that moment, so `waitingFor` was not seen. `--all` returned the same set.

### 1.3 Open or resume an exact session

| Way | Status |
|---|---|
| `claude --resume <session-id>` in a terminal | Documented (https://code.claude.com/docs/en/sessions). It looks in the current project, then others. |
| `claude attach <id or name>` for background sessions | Documented (same page) |
| `claude --desktop --resume <session-id>` | Documented (https://code.claude.com/docs/en/desktop). Needs a subscription. Does not move a session that is open in a terminal or running in the background. |
| `claude-cli://open?q=&cwd=&repo=` | Documented (https://code.claude.com/docs/en/deep-links). Opens a **new** session with a prefilled prompt. **No resume parameter.** |
| `claude://resume?session=<uuid>` | **Observed, undocumented** in the Claude desktop app's code (20.3155.1). Do not rely on it. |
| Bring an already open terminal window or tab forward | **No documented way** |

### 1.4 Permission detail
`PermissionRequest.tool_input` holds the full input of the tool (the whole Bash command; for Write and Edit, file contents). `claude agents --json` gives only the short `waitingFor` label.

### 1.5 Capabilities

| Capability | Support | Evidence |
|---|---|---|
| List sessions | **Yes** | `claude agents --json` (Documented, Local) |
| Needs-attention state | **Yes** | `status: waiting` + `waitingFor`; `PermissionRequest` and `Notification` hooks (Documented) |
| Last status | **Yes** | `status` / `state`; `Stop`, `StopFailure` hooks |
| Project path | **Yes** | `cwd` in both |
| Open exact session | **Partial** | Resume by id in a new terminal. Cannot focus the existing window. |
| Open diff | **No** | No documented surface found |
| Latest failure | **Yes**, with hooks | `StopFailure` (API errors), `PostToolUseFailure` (tool errors). Only from the time hooks are installed. |
| Full permission detail | **Yes**, with hooks | `tool_input` in `PermissionRequest`. Not for sandbox network requests. |

### 1.6 Privacy: drop these
`prompt`, `last_assistant_message`, `transcript_path` (the whole conversation), `session_title`, `name` (can be taken from the prompt), `background_tasks[].command` and `.description`, `session_crons[].prompt`, `error` and `error_details` (command output), and `tool_input` contents. Keep a permission command in memory only while it is shown, and never write it to disk or logs.

---

## 2. Codex

Documented pages: https://learn.chatgpt.com/docs/hooks, https://learn.chatgpt.com/docs/config-file/config-advanced, https://learn.chatgpt.com/docs/app-server, https://learn.chatgpt.com/docs/reference/commands, https://learn.chatgpt.com/docs/developer-commands?surface=cli

### 2.1 `notify`
`notify = ["program", ...]` in `config.toml`. Only event: `agent-turn-complete`. One JSON argument with `type`, `thread-id`, `last-assistant-message`, `input-messages`.

**`notify` in `~/.codex/config.toml` is a single slot and another program may already use it. Swaypad must not overwrite it.** Use hooks.

### 2.2 Hooks
**Where:** `~/.codex/hooks.json` or `[hooks]` in `config.toml`; trusted projects' `.codex/hooks.json`; `/etc/codex/hooks.json`; plugins. Matching hooks from all files run. Local: `~/.codex/hooks.json` does not exist.

**Trust:** non-managed hooks do not run until the user reviews and trusts them with `/hooks` in the CLI. Trust is tied to the hook's hash, so any change to the hook definition needs trust again. `[features] hooks = false` turns them off. Never use `--dangerously-bypass-hook-trust`.

**Events** (docs, and the local 0.179.0 schema from `codex app-server generate-json-schema` lists the same): SessionStart (startup, resume, clear, compact, fork), SessionEnd (reason "other"), SubagentStart, SubagentStop, PreToolUse, PermissionRequest, PostToolUse, PreModelRequest, PostModelRequest, PreCompact, PostCompact, UserPromptSubmit, Stop, Interrupt.

**There is no Notification, StopFailure or PostToolUseFailure event.**

**Payload (stdin JSON).** Common: `session_id` (subagents use the parent's), `transcript_path` (may be null; format not stable), `cwd`, `hook_event_name`, `model`; `turn_id` on turn events; `permission_mode` (default, acceptEdits, plan, dontAsk, bypassPermissions) on many. `PermissionRequest` adds `tool_name` (`Bash`, `apply_patch`, `mcp__server__tool`) and `tool_input` (`command` for Bash and apply_patch, all arguments for MCP, optional `description`). `UserPromptSubmit` adds `prompt`. `Stop` adds `stop_hook_active`, `last_assistant_message`.

Illustrative shape, built from the documented fields, **not a captured payload**:
```json
{"session_id":"…","turn_id":"…","transcript_path":null,"cwd":"…","model":"…","permission_mode":"default",
 "hook_event_name":"PermissionRequest","tool_name":"Bash","tool_input":{"command":"…","description":null}}
```

**Behaviour:** `"async": true` is supported (no control, up to 8 at once, cancelled when the session ends). `SessionEnd` always runs synchronously. `SessionEnd` can also come 30 minutes after a thread is idle and unsubscribed, so it does not mean "the user quit". `Interrupt` times out after 1 s by default (3 s max). Exit 0 with no output is success. A `Stop` hook that prints plain text is invalid. `PermissionRequest` can return allow or deny; Swaypad should print nothing.

`PostToolUse` also runs when a Bash command fails, with a `tool_response`; its failure shape is tool specific. `PostModelRequest` has `status` (completed, failed, cancelled) and `error`.

### 2.3 `codex agents`
A terminal screen over a shared server. No `--json` (Local: `--help` shows none). Not an integration surface.

### 2.4 App-server
`codex app-server` is marked experimental. JSON-RPC over stdio (default) or a Unix socket; WebSocket is experimental.
- `thread/list` (filter by `cwd`; `useStateDbOnly` avoids its repair writes), `thread/read`, `thread/loaded/list`.
- Thread fields include `id`, `sessionId`, `cwd`, `name`, `preview`, `path`, `status`, `updatedAt`, `gitInfo`, `source`.
- Status: `notLoaded`, `idle`, `systemError`, `active` with flags `waitingOnApproval` or `waitingOnUserInput`.
- Approvals arrive as server requests to subscribed clients: `item/commandExecution/requestApproval` (`command`, `cwd`, `reason`, …), `item/fileChange/requestApproval`, `item/permissions/requestApproval`. `turn/diff/updated` carries a diff.

**Catch:** live status and approvals cover threads loaded in *that* server. A server that Swaypad starts itself sees other processes' threads as `notLoaded`. Local: no shared daemon was running (no socket at `~/.codex/app-server-control/app-server-control.sock`). A probe against an empty throwaway `CODEX_HOME` confirmed the method names; it was **not** run on real data.

### 2.5 Open or resume
- `codex resume <session-id or name>` (Documented). May ask which directory to use if the current one differs.
- `codex://threads/<thread-id>` opens a local chat in the ChatGPT desktop app (Documented, reference/commands). Local: ChatGPT.app 26.1218.51550 registers the `codex` scheme. Not opened. Also `codex://threads/new`, `codex://new?…`, settings, skills, automations, plugins. **No diff link.**
- Whether the desktop app runs user hooks was **not verified**.

### 2.6 Capabilities

| Capability | Support | Evidence |
|---|---|---|
| List sessions | **Partial** | Hooks only see sessions after install and trust; `thread/list` (experimental, not tested on real data) |
| Needs-attention state | **Partial** | `PermissionRequest` hook. No hook for "waiting for your answer". App-server flags only for its loaded threads. |
| Last status | **Partial** | `Stop`, `Interrupt`, `UserPromptSubmit` hooks |
| Project path | **Yes** | `cwd` |
| Open exact session | **Partial** | `codex resume <id>`, or `codex://threads/<id>` in the desktop app. No focusing a terminal window. |
| Open diff | **No** | No documented link or command for a given session |
| Latest failure | **Partial** | No failure hook. `PostModelRequest.error` for model errors. |
| Full permission detail | **Yes**, with trusted hooks | `tool_input` |

### 2.7 Privacy: drop these
`prompt`, `last_assistant_message`, `input-messages`, `transcript_path`, `preview`, `name`, rollout `path`, `tool_response`, `tool_input` beyond the command being shown, model request bodies.

---

## 3. T3 Code

Repo: https://github.com/pingdotgg/t3code (MIT). Site: https://t3.codes. Release v0.1.16, 2026-12-12: https://github.com/pingdotgg/t3code/releases/tag/v0.1.16. User docs at that tag: https://github.com/pingdotgg/t3code/tree/v0.1.16/docs/user

### 3.1 CLI (Local: `t3 --help` and subcommand help; docs/user/cli.md)

| Command | Notes |
|---|---|
| `t3 project add/remove/rename` | **No `project list`** |
| `t3 thread list --project <path> [--json]` | Needs a project. No all-projects option. From a folder that is not a project it fails with exit 1. |
| `t3 thread show <threadId> [--messages N] [--json]` | |
| `t3 thread start <project> <message>`, `t3 thread send <thread> <message>` | Start or change work. Swaypad should not call them. `--wait` exits 1 on failure, 2 when waiting for an answer. |
| `t3 app [path]` | Opens a **project** in the desktop app, not a thread |

`list --json` returns an array with: `threadId`, `projectId`, `title`, `status`, `waitingForInput`, `updatedAt`, `createdAt`, `link`, `parentThreadId`, `pendingBackgroundTasks`, `blockedOnThreadWait`, `latestRunId`, `providerInstanceId`, `model`, `runtimeMode`, `interactionMode`, `settled`, `snoozed`, `pinned`, pull request fields and a few more.

`show --json` returns `{thread:{…, activeRunId, pendingRequestCount, branch, worktreePath, …}, messages:[{role,runId,text}], error}`.

Statuses: idle, preparing, queued, starting, running, waiting, completed, interrupted, failed, cancelled, rolled_back.

### 3.2 Official API: MCP server with events (Documented: docs/user/outside-agents.md)
- MCP endpoint `https://<environment-address>/mcp` (localhost allowed), with OAuth approval and access levels including **Read only**. Sign-ins last 30 days.
- MCP Events (`io.modelcontextprotocol/events`): poll, stream or HTTPS webhook. Webhook leases up to 1 hour; the latest 1,000 milestones are kept in memory. Testing a localhost webhook needs `T3CODE_MCP_WEBHOOK_ALLOWED_HOSTS`.
- Event names (from `apps/server/src/milestones/MilestoneEvents.ts` and `packages/contracts/src/milestones.ts`, also present in the installed app): `thread.run_settled` (`outcome`: completed, failed, interrupted, cancelled), `thread.needs_input` (`kind`: user_input or approval), `thread.input_resolved`, guest request events, `pr.watch_wake`, `workflow.*`.
- The thread events carry ids, not prompts or command text. That is good for privacy and means **no permission detail**.

This is the supported route. It was not connected or tested.

### 3.3 Links
- Documented: `https://app.t3.codes/threads/<environmentId>/<threadId>` ("Copy thread") and `https://app.t3.codes/new?prompt=…`.
- `t3code://` is **not in the user docs**. It is described in merged pull request https://github.com/pingdotgg/t3code/pull/18454 (merged 2026-10-12: `t3code://new?…`, `t3code://threads/<environmentId>/<threadId>`; links never send a message).
- Observed, undocumented: the installed 0.1.16 app handles those two forms and `t3code://pair`, and its `Info.plist` registers `t3code`. **Not opened.**
- To get the app link, swap `https://app.t3.codes/threads/E/T` for `t3code://threads/E/T`.

No T3 hook or local notification API besides MCP events was found.

### 3.4 Capabilities

| Capability | Support | Evidence |
|---|---|---|
| List sessions | **Partial** | Per project only; the user must pick projects (Local) |
| Needs-attention state | **Yes** | `waitingForInput` (Local); `thread.needs_input` event (Documented) |
| Last status | **Yes** | `status`; `thread.run_settled` |
| Project path | **Partial** | List returns `projectId`; Swaypad knows the path it asked with. `worktreePath` from `show`. |
| Open exact session | **Partial** | `https` link is documented; `t3code://` is not |
| Open diff | **No** | The app has a diff view (docs/user/diffs.md) but no link or command to open it was found |
| Latest failure | **Partial** | `outcome: failed`; `show` returns `error` text |
| Full permission detail | **No** | Events and CLI give only a kind or a count. The T3 MCP tool for pending requests covers questions, not approvals (tool description, seen in a T3 session). |

### 3.5 Privacy: drop these
`title`, `messages[].text`, `error`, `branch` if it is sensitive to you. Do not call `show --messages`.

---

## 4. Recommended implementation

### 4.1 Claude Code
Merge into `~/.claude/settings.json`, keeping anything already there. The path is a placeholder for wherever the built helper lives.

```json
{
  "hooks": {
    "SessionStart":       [{"hooks":[{"type":"command","command":"/Applications/Swaypad.app/Contents/Helpers/swaypad-hook","args":["claude"],"async":true,"timeout":5}]}],
    "UserPromptSubmit":   [{"hooks":[{"type":"command","command":"/Applications/Swaypad.app/Contents/Helpers/swaypad-hook","args":["claude"],"async":true,"timeout":5}]}],
    "PermissionRequest":  [{"hooks":[{"type":"command","command":"/Applications/Swaypad.app/Contents/Helpers/swaypad-hook","args":["claude"],"async":true,"timeout":5}]}],
    "Notification":       [{"matcher":"permission_prompt|idle_prompt|elicitation_dialog|elicitation_url_dialog|agent_needs_input","hooks":[{"type":"command","command":"/Applications/Swaypad.app/Contents/Helpers/swaypad-hook","args":["claude"],"async":true,"timeout":5}]}],
    "PostToolUseFailure": [{"hooks":[{"type":"command","command":"/Applications/Swaypad.app/Contents/Helpers/swaypad-hook","args":["claude"],"async":true,"timeout":5}]}],
    "Stop":               [{"hooks":[{"type":"command","command":"/Applications/Swaypad.app/Contents/Helpers/swaypad-hook","args":["claude"],"async":true,"timeout":5}]}],
    "StopFailure":        [{"hooks":[{"type":"command","command":"/Applications/Swaypad.app/Contents/Helpers/swaypad-hook","args":["claude"],"async":true,"timeout":5}]}],
    "Interrupt":          [{"hooks":[{"type":"command","command":"/Applications/Swaypad.app/Contents/Helpers/swaypad-hook","args":["claude"],"async":true,"timeout":5}]}],
    "SessionEnd":         [{"hooks":[{"type":"command","command":"/Applications/Swaypad.app/Contents/Helpers/swaypad-hook","args":["claude"],"timeout":1}]}]
  }
}
```
`SessionEnd` is left synchronous so it is not lost at exit; keep the helper fast.

State from polling (when Agent layer is open, or every few seconds):
```sh
claude agents --json --all
```
Open: run `claude --resume <sessionId>` in a new terminal at `cwd`. If the session is still running in another window, say so and do not resume it a second time.

### 4.2 Codex
`~/.codex/hooks.json` (merge, never touch `notify`):
```json
{
  "hooks": {
    "SessionStart":      [{"hooks":[{"type":"command","command":"/Applications/Swaypad.app/Contents/Helpers/swaypad-hook codex","async":true,"timeout":5}]}],
    "UserPromptSubmit":  [{"hooks":[{"type":"command","command":"/Applications/Swaypad.app/Contents/Helpers/swaypad-hook codex","async":true,"timeout":5}]}],
    "PermissionRequest": [{"hooks":[{"type":"command","command":"/Applications/Swaypad.app/Contents/Helpers/swaypad-hook codex","async":true,"timeout":5}]}],
    "PostToolUse":       [{"hooks":[{"type":"command","command":"/Applications/Swaypad.app/Contents/Helpers/swaypad-hook codex","async":true,"timeout":5}]}],
    "Stop":              [{"hooks":[{"type":"command","command":"/Applications/Swaypad.app/Contents/Helpers/swaypad-hook codex","async":true,"timeout":5}]}],
    "Interrupt":         [{"hooks":[{"type":"command","command":"/Applications/Swaypad.app/Contents/Helpers/swaypad-hook codex","async":true,"timeout":1}]}],
    "SessionEnd":        [{"hooks":[{"type":"command","command":"/Applications/Swaypad.app/Contents/Helpers/swaypad-hook codex","timeout":1}]}]
  }
}
```
Then tell the user: "Run `/hooks` in Codex and trust the Swaypad entries." Until then, show "installed, not trusted or no events yet". `PostToolUse` is only for clearing a "needs permission" mark; drop `tool_response`.

Open: `codex://threads/<session_id>` if the user uses the desktop app, else `codex resume <session_id>`. That hook `session_id` equals the thread id for root threads is stated for app-server threads; confirm with one live test.

### 4.3 T3 Code
Start simple, per project the user adds:
```sh
t3 thread list --project "<project path>" --json
```
Keep only `threadId`, `projectId`, `status`, `waitingForInput`, `updatedAt`, `link`. Open with the `https` link, or `t3code://threads/<env>/<thread>` marked experimental.

Later: MCP Events with a **Read only** sign-in for push updates.

### 4.4 Label these "not supported"
- Open diff (all three).
- Focus the existing terminal window or tab of a session (Claude Code, Codex).
- Approve or deny from Swaypad. Claude and Codex hooks could, but it would turn a trackpad flick into a permission grant. Show and jump only.
- Full approval detail for T3 Code.
- Latest failure reason for Codex tool calls (partial at best).
- Claude `claude://resume` links (undocumented).
- Sessions that started before the hooks were installed (except what `claude agents --json` and `t3 thread list` report).

### 4.5 Test before shipping
1. One live run of each hook event, capturing keys only, to confirm payloads on these versions.
2. That an async `PermissionRequest` hook leaves the permission prompt unchanged.
3. That an async `Stop` hook with no output adds nothing to either agent's context.
4. Codex trust flow, and whether the ChatGPT desktop app runs user hooks.
5. The `t3code://threads` link with the app closed and open.
