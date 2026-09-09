# Profile format

An export is one JSON file. The complete set that ships with Swaypad is [site/data/profiles.json](../site/data/profiles.json), so use it as the example.

```json
{ "format": "swaypad.profiles", "version": 1, "profiles": [ … ] }
```

## A profile

| Field | Meaning |
|---|---|
| `id` | Unique text. |
| `name` | Shown in the list and in the guide. |
| `mode` | `system`, `browser`, `code`, `creative`, `meeting`, `agents` or `custom`. |
| `bundleIDs` | Apps it applies to, such as `com.apple.Safari`. Empty means every app that has no profile of its own. |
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

## Actions

| Action | Notes |
|---|---|
| `keystroke` | `keyCode` is the key's position on the keyboard; `display` is what people see. |
| `media` | `playPause`, `next`, `previous` |
| `window` | `left`, `right`, `maximize`, `center` |
| `screenshot` | Opens the macOS screenshot controls. |
| `shortcut` | `name` of a shortcut in the Shortcuts app. This is how Focus is switched. |
| `sendSelection` | Copies the selection and passes it to the named shortcut. |
| `shell` | `name`, `command`, `directory`. |
| `openURL` | A web address or an app link. |
| `agent` | `nextNeedingAttention`, `previousSession`, `nextSession`, `openSession`, `openDiff`, `runSavedTest`, `reviewPermission`. None of them can approve a request. |
| `sequence` | A list of actions. Stops at the first one that fails. |

Read a profile someone sends you before importing it. `shell`, `shortcut` and `openURL` do whatever the file says; Swaypad lists them on the import screen.
