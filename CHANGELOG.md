# Changelog

## Alpha 4 (0.4.0-alpha.4), 2026-12-26

**The Ring**

- Hold the right ⌥ and ⌘ keys and eight actions you chose stand in a circle, the same in every app. Slide toward one and let go. Slide back to cancel.
- Saved commands on it always need a click.

**Writing**

- A layout for Notes, TextEdit, Pages, Word, Obsidian, Bear, iA Writer and Ulysses. Slide in the middle to move the text cursor by letter and by line, in one go. The edges move by word, select by word, and undo.
- Any layout can use the same free slide where both directions step.

**New actions**

- Open an app, picked from a list of the ones you have.
- Type a snippet. It leaves the clipboard alone, stops if another app comes to the front, and isn't typed into a password field.

**Sharing**

- Save a layout or the Ring as a `.swaypad` file. Opening one shows everything it can run, type, press or open, and changes nothing until you accept.
- Characters that could hide or reorder text in that list are written out.

**The website**

- A lighter look: soft purple light behind a dark MacBook, light app windows, buttons with the depth of a key, and new type.
- A new opening: a shooting star bursts into the logo, and the logo's tile spreads into the lid of a MacBook that turns round and opens.
- New scenes for the Ring and Writing.

None of the new parts has been tried by hand yet. They were tested with simulated fingers and keys. The [README](README.md#what-works-today) lists what is real.

## Alpha 3 (0.3.0-alpha.3), 2026-12-25

**New look**

- The guide is now dark plum glass, with a light that sits under your finger. New icon, menu bar mark and colours in light and dark mode.
- The website is rebuilt as one continuous scene you scroll through: into a key, through a window, inside the laptop, up to its memory and back out of the screen. You can play the trackpad in it, or hold Option on your own keyboard. The comparison tables have their own page.

**More layouts, 22 in all**

- T3 Code, Claude, Warp, and Claude Code inside Terminal, iTerm2 or Ghostty.
- You choose **Terminal keys** or **Claude Code keys** for each terminal in Controls. Swaypad doesn't guess which one is running.
- Terminal, iTerm2 and Ghostty gained marks, panes, page keys and text size where the app has them.
- ⇧ now opens the coding agents from any app, T3 Code included, because T3 Code has its own layout without ⇧.

**Fixed**

- A layout saved by an older version is brought up to date when it is read, and one of your own that shares a new layout's name is kept.
- Undoing every change to the layouts no longer looks like a damaged file.
- A terminal and its Claude Code layout no longer warn about each other.

None of the new layouts' shortcuts has been pressed in the real apps yet. They come from each app's documentation or menus, listed in [docs/research/shortcuts.md](docs/research/shortcuts.md).

## Alpha 2 (0.2.0-alpha.2), 2026-12-25

- A card beside the guide shows your coding sessions, the whole prompt before it is sent, and the changed file before it opens.
- The Agents screen has tabs for sessions, prompts and tools. The app reads a front app's menus so you can pick a command.
- Uses less memory while it waits. The guide is only built while you hold the key.
- Gives its memory back after the window was used: a minute after you close it, Swaypad quietly restarts itself.
- Starts building the guide as soon as ⌃⌥ go down.
- Coding agents: adds Grok, Antigravity, Copilot, Droid, Kiro and OpenCode beside Claude Code, Codex and T3 Code.
- Jumps to a session's Terminal or iTerm2 tab, or tmux pane. Other terminals only come to the front.
- Saved prompts on the agent layer's left edge. Sending needs a click after the whole message was on screen, so nothing sends until the guide shows it.
- Changed files on the bottom edge: slide through what git reports, click to open one.
- Starts a new agent session, with a model and effort level, after a click.
- Usage limits for Codex and Antigravity, off by default. Claude Code's are left out.
- Actions for any menu command of the front app and for muting the microphone. Undo and redo on Figma's bottom edge.
- Can keep the Mac awake while an agent reports it is working, off by default.
- `swaypad` command line tool, inside the app: agent status, and layout proposals. Swaypad shows each one, risky actions first, and changes nothing until you accept it.

Most of this has only been tested against stand-ins. [What was and was not run](docs/FEASIBILITY.md#alpha-2-engine-2026-12-25).

## Alpha 1 (0.1.0-alpha.1), 2026-12-25

First public build.

- Hold the right ⌥ Option key for a guide on screen. Five areas: four edges and the middle.
- 16 ready-made profiles that switch with the front app, and an editor for them.
- Volume that follows your finger, with no permission needed. Checked by hand on a MacBook Air M2.
- Shortcuts, window moves, media and brightness keys, with Accessibility.
- Claude Code, Codex and T3 Code sessions behind ⇧. No gesture approves a request.
- Conflict warnings, "Why didn't it work?", pause, and ⌃⌥⌘Esc as an emergency stop.

Many parts have not been tried on real hardware yet. The [README](README.md#what-works-today) lists which.
