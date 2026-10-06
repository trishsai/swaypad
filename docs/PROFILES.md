# Profile format

An export is one JSON file. The complete set that ships with Swaypad is [site/data/profiles.json](../site/data/profiles.json), so use it as the example.

```json
{ "format": "swaypad.profiles", "version": 1, "profiles": [ … ] }
```

## Ready-made layouts for coding

The right edge is volume in all of them. Shortcuts and their sources are in [research/shortcuts.md](research/shortcuts.md).

| Layout | Top edge | Bottom edge | Left edge | Middle | Click |
|---|---|---|---|---|---|
| T3 Code | thread | back, forward | zoom | ↑ expand right panel, ↓ terminal, ← sidebar, → right panel | go to file |
| Claude | chat | back, forward | zoom | ↑ new chat, ↓ changes, ← sidebar, → search | |
| Terminal | tab | page up, down | text size | ↑ previous mark, ↓ next mark | split pane |
| iTerm2 | tab | | | ↑ ↓ marks, ← → panes | split pane |
| Ghostty | tab | page up, down | text size | ↑ ↓ prompts, ← → panes | split pane |
| Warp | tab | block | text size | ← → panes | split pane |
| Claude Code (Terminal, iTerm2, Ghostty) | tab | scroll | text size (not in iTerm2) | ↑ task list, ↓ interrupt (needs a click), ← search history, → run in background | transcript |

- **T3 Code.** The activation key alone gives T3 Code's own shortcuts; add Shift for the coding agents layer, as in any app. With T3 Code's terminal focused, the top edge switches terminals and back, forward and go to file do nothing.
- **Claude Code.** Swaypad never guesses that Claude Code is running. In Controls, choose **Claude Code keys** for Terminal, iTerm2 or Ghostty, and **Terminal keys** to go back. Nothing in that layout presses Return, Tab or Shift+Tab. In Terminal its tabs are chosen from the menu, which needs English menu titles.

## A profile

| Field | Meaning |
|---|---|
| `id` | Unique text. |
| `name` | Shown in the list and in the guide. |
| `mode` | `system`, `browser`, `code`, `creative`, `meeting`, `agents` or `custom`. |
| `bundleIDs` | Apps it applies to, such as `com.apple.Safari`. Empty means every app that has no profile of its own (`system`), Shift in any app (`agents`), or, for the built-in Claude Code layouts, switched off. |
| `edges` | `left`, `right`, `top`, `bottom`. Leave one out and that edge acts as part of the middle. |
| `centre` | `vertical` and `horizontal`: the four directions in the middle. |
| `click` | One control for a click while holding. Optional. |
| `sensitivity` | 0.25 to 4. 1 is normal. |
| `isBuiltIn` | Always treated as false on import. |

## What an edge or direction holds

Either one value that follows the finger:

```json
{ "continuous": { "_0": "volume" } }
```

`volume` is read back from macOS and shown as a real percentage. `brightness` presses the brightness keys and shows no number, because macOS has no public way to read it.

Or a pair of opposite controls. `positive` is up on the left and right edges, and right everywhere else.

```json
{ "pair": {
    "negative": { "label": "Previous tab", "symbol": "square.on.square", "commit": "step",
      "action": { "keystroke": { "_0": { "display": "⌃⇧⇥", "keyCode": 48, "control": true, "shift": true, "command": false, "option": false } } } },
    "positive": { "…": "…" } } }
```

`symbol` is an SF Symbols name.

## When it runs

| `commit` | Behaviour | Use it for |
|---|---|---|
| `step` | Runs at every step of travel. Sliding back runs the opposite control. | Tabs, zoom, frames |
| `release` | Waits until you let go of the key. Slide back to cancel. | Most things |
| `confirm` | Waits for a click while you still hold. Letting go cancels. | Anything disruptive |

`runSavedTest` and `startSession` are always `confirm`, whatever the file says.

## Actions

| Action | Notes |
|---|---|
| `keystroke` | `keyCode` is the key's position on the keyboard; `display` is what people see. |
| `menu` | `path`: the titles from the menu bar down, such as `["File", "New Tab"]`, two to six of them, never the Apple menu. Needs Accessibility. Pressed only in the app that was in front when you held the key. Titles are in the app's language. |
| `media` | `playPause`, `next`, `previous` |
| `microphone` | `{}`. Mutes or unmutes the default microphone. |
| `window` | `left`, `right`, `maximize`, `center` |
| `screenshot` | Opens the macOS screenshot controls. |
| `shortcut` | `name` of a shortcut in the Shortcuts app. This is how Focus is switched. |
| `sendSelection` | Copies the selection and passes it to the named shortcut. |
| `shell` | `name`, `command`, `directory`. |
| `openURL` | A web address or an app link. |
| `agent` | `nextNeedingAttention`, `previousSession`, `nextSession`, `openSession`, `openDiff`, `runSavedTest`, `reviewPermission`, `previousPrompt`, `nextPrompt`, `previousFile`, `nextFile`, `startSession`, `lowerEffort`, `raiseEffort`. None of them can approve a request. Prompts are chosen on an edge and sent by a click while your finger is still there; a file is opened the same way. |
| `sequence` | A list of actions. Stops at the first one that fails. |

Read a profile someone sends you before importing it. `shell`, `shortcut` and `openURL` do whatever the file says; Swaypad lists them on the import screen.

## From the command line

The app includes a tool at `Swaypad.app/Contents/Helpers/swaypad`, so a coding agent can write a layout for you. It is not on your `PATH`.

| Command | Does |
|---|---|
| `status` | Agent sessions as JSON, those waiting for you first. |
| `layout list [id]` | The layouts in use, or one of them as a document. |
| `layout schema` | The JSON Schema of a document. |
| `layout check <file\|->` | Checks a document. Changes nothing. |
| `layout propose <file\|->` | Checks it and leaves it for you to accept. |

Nothing applies until you accept it in Swaypad. Accepting adds a new layout and never overwrites one. Commands, links, shortcuts and menu commands are listed first, and a shell command always needs a click to run. `--help` has a small example.
