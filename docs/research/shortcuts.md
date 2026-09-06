# Keyboard shortcuts per app (macOS)

Checked: 2026-12-25. Nothing was launched or changed. "Local" checks read files that ship inside the installed app.

## How to read this

| Mark | Meaning |
|---|---|
| VERIFIED-DOCS | Stated in the maker's own documentation or official source code. |
| VERIFIED-LOCAL | Found in the installed app's menu files, default keybindings, strings or bundled manual. |
| UNVERIFIED | Not confirmed. Do not ship it as a default without testing. |

Keys: ⌘ Command, ⌥ Option, ⌃ Control, ⇧ Shift.

**Scope.** Every shortcut below is for the app (or browser tab) in front. I found no default here that works from the background. Global options are noted where a source mentions one.

**Defaults only.** Users can rebind most of these. Function keys such as F8 may need the fn key, depending on a Mac setting.

**Keyboard layouts.** Shortcuts that use `[ ] = - ' ` and letters can land on different keys on non-US layouts. Tab, arrows and Page keys are safer. Test with at least one non-US layout. (This is engineering advice, not something I measured.)

Installed versions read: Safari 18.6, Chrome 159.0.8154.113, Arc 1.70.0, Brave 141.1.83.109, VS Code 1.140.0, Cursor 3.36.4, Xcode 26.3, zoom.us 6.7.7, DaVinci Resolve 20.3.2, Affinity 3.0.2, macOS 15.6.1, T3 Code (Beta) 0.1.16, Claude 20.3155.1, Terminal 2.14.

## Traps to design around
1. **Arc is not Chrome.** In Arc, ⌘⌥← and ⌘⌥→ switch Spaces, not tabs. Tabs are ⌘⌥↑ and ⌘⌥↓.
2. **Xcode "next issue" is ⌘'**, not F8.
3. **VS Code and Cursor have no default key for "Run Test Task".**
4. **Blender zooms with ⌃= and ⌃- (Control, not Command).** Blender's default keymap has no J/K/L playback that I could find.
5. **Zoom, Teams and Meet use three different mute keys.** Match the app, and for Meet the browser tab, before sending anything.
6. **FaceTime lists no mute, camera or share shortcut.**
7. **T3 Code's terminal reads some keys differently.** With it focused, ⌘K clears it and ⌘D splits it (elsewhere they open the command palette and the diff).
8. **Shift+Tab in Claude Code approves things.** It cycles permission modes, picks "allow for this session" on a file prompt and approves a plan. Terminal documents only ⌃⇧Tab for "previous tab", and whether that reaches the program when there is one tab was not tested.

## Browsers

Sources: [Safari guide](https://support.apple.com/guide/safari/keyboard-shortcuts-and-gestures-cpsh003/mac), [Chrome help](https://support.google.com/chrome/answer/157179?hl=en&co=GENIE.Platform%3DDesktop). Local: `MainMenu.nib` inside Safari.app and Arc.app.

| Action | Keys | App | Source | Status | Notes |
|---|---|---|---|---|---|
| Next / previous tab | ⌃Tab / ⌃⇧Tab, also ⇧⌘] / ⇧⌘[ | Safari | Safari guide; menu file | VERIFIED-DOCS, VERIFIED-LOCAL (⌃Tab) | Prefer ⌃Tab |
| Back / forward | ⌘[ / ⌘] | Safari | Safari guide; menu file | VERIFIED-DOCS, VERIFIED-LOCAL | |
| Reopen closed tab | ⇧⌘T | Safari | Safari guide | VERIFIED-DOCS | Also reopens a closed window |
| Zoom in / out | ⌘+ / ⌘- | Safari | Safari guide; menu file | VERIFIED-DOCS, VERIFIED-LOCAL | |
| Zoom reset | ⌘0 | Safari | menu file ("Actual Size") | VERIFIED-LOCAL | |
| Next / previous tab | ⌘⌥→ / ⌘⌥← | Chrome | Chrome help | VERIFIED-DOCS | |
| Back / forward | ⌘[ or ⌘← / ⌘] or ⌘→ | Chrome | Chrome help | VERIFIED-DOCS | ⌘← moves the cursor inside text fields |
| Reopen closed tab | ⇧⌘T | Chrome | Chrome help | VERIFIED-DOCS | |
| Zoom in / out / reset | ⌘+ / ⌘- / ⌘0 | Chrome | Chrome help | VERIFIED-DOCS | |
| Next / previous tab | ⌘⌥↓ / ⌘⌥↑ | Arc | menu file | VERIFIED-LOCAL | ⌃Tab opens a tab switcher; ⌘⌥←/→ changes Space |
| Back / forward | ⌘[ / ⌘] (also ⌘← / ⌘→) | Arc | menu file | VERIFIED-LOCAL | |
| Reopen closed tab | ⇧⌘T | Arc | menu file | VERIFIED-LOCAL | |
| Zoom in / out / reset | ⌘+ / ⌘- / ⌘0 | Arc | menu file | VERIFIED-LOCAL | |
| All of the above | Probably the same as Chrome | Brave | none | UNVERIFIED | Brave's help site refused my request, and Brave builds its menus in code, so the local files did not settle it |

## Writing

The Writing layout uses macOS's own text keys. Checked against Apple's [Mac keyboard shortcuts](https://support.apple.com/en-us/102650) page and Microsoft's [Office for Mac shortcuts](https://support.microsoft.com/en-us/accessibility/office-accessibility/common-office-for-mac-keyboard-shortcuts) page on 2026-12-25. None has been tried by hand from Swaypad in any of the editors.

| Action | Keys | App | Source | Status | Notes |
|---|---|---|---|---|---|
| Move by character and line | ← → ↑ ↓ | all | standard text keys | UNVERIFIED | Not on either page. No editor is known to differ |
| Move by word | ⌥← / ⌥→ | macOS text | Apple | VERIFIED-DOCS | Apple's page, not each editor's |
| Select by word | ⇧⌥← / ⇧⌥→ | macOS text | Apple | VERIFIED-DOCS | Apple's page, not each editor's |
| Undo | ⌘Z | macOS, Office | Apple; Microsoft | VERIFIED-DOCS | |
| Redo | ⇧⌘Z | macOS | Apple | VERIFIED-DOCS | |
| Redo in Word | ⇧⌘Z | Word | none | UNVERIFIED | Microsoft lists ⌘Y. ⇧⌘Z ships because one layout covers all the editors; test it first |

Bundle identifiers: TextEdit, Notes and Word from the installed apps; Bear, iA Writer, Ulysses and Pages (`com.apple.Pages`) from Apple's App Store lookup; Obsidian from its Homebrew cask; the older Pages (`com.apple.iWork.Pages`) from a Jamf community thread.

## VS Code and Cursor

Sources: [VS Code keybindings reference](https://code.visualstudio.com/docs/reference/default-keybindings), [VS Code macOS sheet](https://code.visualstudio.com/shortcuts/keyboard-shortcuts-macos.pdf). Local: `Contents/Resources/app/out/vs/workbench/workbench.desktop.main.js` in each app.

Cursor's own shortcut page now redirects to [docs.grok.com](https://docs.grok.com/build/agents-window/reference/keyboard-shortcuts). It covers the Agents Window and says VS Code's bindings are the baseline. So the Cursor editor rows rest on the local file.

| Action | Keys | App | Source | Status | Notes |
|---|---|---|---|---|---|
| Next / previous editor tab | ⌘⌥→ / ⌘⌥← (also ⇧⌘] / ⇧⌘[) | VS Code, Cursor | app file | VERIFIED-LOCAL | ⌃Tab cycles by recent use instead |
| Next / previous problem | F8 / ⇧F8 | VS Code, Cursor | reference; app file | VERIFIED-DOCS, VERIFIED-LOCAL | May need fn |
| Zoom in / out | ⌘= / ⌘- | VS Code, Cursor | reference; app file | VERIFIED-DOCS, VERIFIED-LOCAL | |
| Zoom reset | ⌘Numpad0 | VS Code, Cursor | reference; app file | VERIFIED-DOCS, VERIFIED-LOCAL | No keypad on MacBooks |
| Show or hide terminal | ⌃` | VS Code, Cursor | reference; app file | VERIFIED-DOCS, VERIFIED-LOCAL | Layout sensitive |
| Split terminal | ⌘\ | VS Code, Cursor | app file | VERIFIED-LOCAL | Terminal must have focus |
| Next / previous terminal pane | ⌘⌥→ / ⌘⌥← | VS Code, Cursor | app file | VERIFIED-LOCAL | Terminal must have focus. Same keys as editor tabs elsewhere |
| Scroll terminal page | Page Up / Page Down | VS Code, Cursor | app file | VERIFIED-LOCAL | fn ↑ / fn ↓ on MacBooks |
| Previous command in terminal | ⌘↑ | VS Code, Cursor | app file | VERIFIED-LOCAL | Needs shell integration (not checked) |
| Run test task | none by default | VS Code, Cursor | app file; reference | VERIFIED-LOCAL | Command `workbench.action.tasks.test` exists with no binding found |
| Go to file | ⌘P | VS Code | reference | VERIFIED-DOCS | |
| Go to file | ⌘P | Cursor | baseline only | UNVERIFIED | Expected the same as VS Code |
| Reopen closed editor | ⇧⌘T | VS Code, Cursor | reference; app file | VERIFIED-DOCS, VERIFIED-LOCAL | |
| Go back / forward | ⌃- / ⌃⇧- | VS Code | reference; app file | VERIFIED-DOCS, VERIFIED-LOCAL (back) | |
| Previous / next chat | ⌘[ / ⌘] | Cursor Agents Window | [docs.grok.com](https://docs.grok.com/build/agents-window/reference/keyboard-shortcuts) | VERIFIED-DOCS | Only in that window |

## Xcode

Apple's command shortcuts were read from `IDEKit.xcplugindata`, `IDEPegasusSourceEditor` and related plugin files inside Xcode.app.

| Action | Keys | Status | Notes |
|---|---|---|---|
| Next / previous editor tab | ⇧⌘] / ⇧⌘[ | VERIFIED-LOCAL | Window tabs are ⌃Tab / ⌃⇧Tab |
| Next / previous issue | ⌘' / ⇧⌘' | VERIFIED-LOCAL | Layout sensitive |
| Text bigger / smaller | ⌘+ / ⌘- | VERIFIED-LOCAL | In the source editor |
| Run tests | ⌘U | VERIFIED-LOCAL | |
| Test again | ⌃⌥⌘G | VERIFIED-LOCAL | |
| Open Quickly | ⇧⌘O | VERIFIED-LOCAL | |

## Terminals

Sources: [Terminal guide](https://support.apple.com/guide/terminal/keyboard-shortcuts-trmlshtcts/mac) and Terminal.app's `MainMenu.nib`; [iTerm2 documentation](https://iterm2.com/documentation-one-page.html); [Ghostty default keybinds in source](https://raw.githubusercontent.com/ghostty-org/ghostty/main/src/config/Config.zig) (main branch, so a released build may differ). iTerm2 and Ghostty are not installed here.

| Action | Terminal.app | iTerm2 | Ghostty |
|---|---|---|---|
| Next / previous tab | ⌃Tab / ⌃⇧Tab (DOCS) | ⌘→ / ⌘←, or ⌘} / ⌘{ (DOCS) | ⌃Tab / ⌃⇧Tab, or ⇧⌘] / ⇧⌘[ (DOCS) |
| New tab | ⌘T (DOCS, LOCAL) | UNVERIFIED | ⌘T (DOCS) |
| Split | ⌘D; close ⇧⌘D (DOCS, LOCAL) | ⌘D, ⇧⌘D (DOCS) | ⌘D right, ⇧⌘D down (DOCS) |
| Move between panes | none listed | ⌘⌥arrows, or ⌘[ / ⌘] (DOCS) | ⌘[ / ⌘], or ⌘⌥arrows (DOCS) |
| Text bigger / smaller | ⌘+ / ⌘- (DOCS, LOCAL) | UNVERIFIED | ⌘= / ⌘- (DOCS) |
| Text default size | ⌘0 (LOCAL) | UNVERIFIED | ⌘0 (DOCS) |
| Page up / down in the log | ⌘PageUp / ⌘PageDown (DOCS, LOCAL) | UNVERIFIED | ⌘PageUp / ⌘PageDown (DOCS) |
| Top / bottom of log | ⌘Home / ⌘End (DOCS, LOCAL) | UNVERIFIED | ⌘Home / ⌘End (DOCS) |
| Previous / next mark | ⌘↑ / ⌘↓ (DOCS, LOCAL) | ⇧⌘↑ / ⇧⌘↓, needs shell integration (DOCS) | Previous / next prompt ⌘↑ / ⌘↓ (DOCS) |

DOCS means VERIFIED-DOCS and LOCAL means VERIFIED-LOCAL. iTerm2 also offers a global hotkey that the user sets up.

### Added for the ready-made terminal layouts (checked 2026-12-25)

| Action | Keys or command | App | Source | Status |
|---|---|---|---|---|
| Previous / next mark | ⇧⌘↑ / ⇧⌘↓ | iTerm2 | [iTerm2 documentation](https://iterm2.com/documentation-one-page.html) | VERIFIED-DOCS. Needs shell integration |
| Previous / next prompt | ⌘↑ / ⌘↓ | Ghostty | [Config.zig](https://raw.githubusercontent.com/ghostty-org/ghostty/main/src/config/Config.zig) | VERIFIED-DOCS. Needs Ghostty's shell integration |
| Split pane | ⌘D | Terminal | [Apple](https://support.apple.com/guide/terminal/keyboard-shortcuts-trmlshtcts/mac), menu file ("Split Pane") | VERIFIED-DOCS, VERIFIED-LOCAL. A second view of the same session |
| Split pane | ⌘D | iTerm2, Ghostty | documentation and source above | VERIFIED-DOCS |
| Previous / next tab | menu command Window › Show Previous Tab / Show Next Tab | Terminal | `MenuCommands.loctable` in AppKit, which adds these to tabbed windows | VERIFIED-LOCAL (titles). Not tried in a running Terminal. English titles only |

Not used: clear (⌘K in all three) because the scrollback cannot be brought back, and iTerm2 page keys and text size, which were not found.

## Warp

Source: [Warp keyboard shortcuts](https://docs.warp.dev/getting-started/keyboard-shortcuts), macOS table. Checked 2026-12-25. Warp is not installed here. The bundle ID `dev.warp.Warp-Stable` is the defaults domain named in [Warp's documentation](https://docs.warp.dev/llms-full.txt).

| Action | Keys | Status |
|---|---|---|
| Previous / next tab | ⇧⌘{ / ⇧⌘} | VERIFIED-DOCS |
| Previous / next pane | ⌘[ / ⌘] | VERIFIED-DOCS |
| Split pane right | ⌘D | VERIFIED-DOCS |
| Select previous / next block | ⌘↑ / ⌘↓ | VERIFIED-DOCS |
| Font smaller / bigger | ⌘- / ⌘= | VERIFIED-DOCS |

## T3 Code

Sources: T3 Code's default keybindings ([packages/shared/src/keybindings.ts at v0.1.16](https://github.com/pingdotgg/t3code/blob/v0.1.16/packages/shared/src/keybindings.ts), the same rules in `~/.t3/userdata/keybindings.json` here, and [docs/user/keybindings.md](https://github.com/pingdotgg/t3code/blob/v0.1.16/docs/user/keybindings.md)); zoom from the View menu in the installed app; terminal key handling from [apps/web/src/keybindings.ts](https://github.com/pingdotgg/t3code/blob/v0.1.16/apps/web/src/keybindings.ts). Checked 2026-12-25.

| Action (command) | Keys | `when` | With the terminal focused |
|---|---|---|---|
| Previous / next thread (`thread.previous`, `thread.next`) | ⇧⌘[ / ⇧⌘] | always | Switches terminals instead (`terminal.previous`, `terminal.next`) |
| Back / forward (`navigation.back`, `navigation.forward`) | ⌘[ / ⌘] | `!terminalFocus` | Nothing |
| Show or hide terminal (`terminal.toggle`) | ⌘J | always | Same |
| Show or hide right panel (`rightPanel.toggle`) | ⌥⌘B | always | Same |
| Expand right panel (`rightPanel.toggleMaximized`) | ⌥⌘E | always | Same |
| Show or hide sidebar (`sidebar.toggle`) | ⌘B | always | Same |
| Go to file (`filePicker.toggle`) | ⌘P | `!terminalFocus` | Nothing |
| Zoom out / in | ⌘- / ⌘= | app menu | Same |

VERIFIED-DOCS, and VERIFIED-LOCAL for the installed version. Not used: ⌘K and ⌘D (trap 7), and everything that sends, stops, settles, pins or closes.

## Claude desktop app

Sources: the menu definitions inside `/Applications/Claude.app/Contents/Resources/app.asar`, version 20.3155.1, read without launching it, and Anthropic's [desktop app documentation](https://code.claude.com/docs/en/desktop#keyboard-shortcuts), which covers the Code tab. Checked 2026-12-25. Bundle ID `com.anthropic.claudefordesktop` from its `Info.plist`.

| Action (menu item) | Keys | Status |
|---|---|---|
| Previous / next chat, task or session (Go) | ⇧⌘[ / ⇧⌘] | VERIFIED-LOCAL, VERIFIED-DOCS (sessions) |
| Back / Forward (Go) | ⌘[ / ⌘] | VERIFIED-LOCAL |
| Search (Go) | ⇧⌘K | VERIFIED-LOCAL |
| Show or hide sidebar | ⌘B | VERIFIED-LOCAL |
| New chat, task or session | ⌘N | VERIFIED-LOCAL, VERIFIED-DOCS (session) |
| Show or hide changes (the diff pane) | ⇧⌘D | VERIFIED-LOCAL, VERIFIED-DOCS. Code tab; the menu switches it off elsewhere |
| Zoom in / out | ⌘+ / ⌘- | VERIFIED-LOCAL |

## Claude Code in a terminal

Sources: [interactive mode](https://code.claude.com/docs/en/interactive-mode), [keybindings](https://code.claude.com/docs/en/keybindings) and [fullscreen rendering](https://code.claude.com/docs/en/fullscreen). Checked 2026-12-25. The pages describe the newest release; 2.1.346 is installed here. People can rebind most of these in `~/.claude/keybindings.json`.

| Action | Keys | Status | Notes |
|---|---|---|---|
| Transcript viewer on / off | ⌃O | VERIFIED-DOCS | |
| Task checklist on / off | ⌃T | VERIFIED-DOCS | |
| Search prompt history | ⌃R | VERIFIED-DOCS | Only Return would run a match, and nothing presses it |
| Move running work to the background | ⌃B | VERIFIED-DOCS | Inside tmux it takes two presses |
| Interrupt | Esc | VERIFIED-DOCS | On a permission prompt it declines. Queued messages are sent next. Always needs a click |
| Scroll the conversation half a screen | Page Up / Page Down | VERIFIED-DOCS (fullscreen rendering) | In the classic renderer the terminal decides what these do |

Not used:
- **Shift+Tab, Return, Tab and ⌃Tab.** They can approve, accept or submit (trap 8).
- **Rewind (Esc twice).** What the first Esc does depends on what is on screen (interrupt, decline, or clear a draft), and how Claude Code reads two presses sent together was not tested.
- **⌃C and ⌃D.** A second press exits.
- **{ and }** to jump between prompts. They work only in the transcript viewer; anywhere else they type a character.

## Meetings

| Action | Keys | App | Source | Status | Notes |
|---|---|---|---|---|---|
| Mute / unmute | ⇧⌘A | Zoom | `en.lproj/Localizable.strings` in zoom.us | VERIFIED-LOCAL | Holding Space unmutes briefly (same file) |
| Camera on / off | ⇧⌘V | Zoom | [Zoom article](https://support.zoom.com/hc/en/article?id=zm_kb&sysparm_article=KB0067050) | UNVERIFIED | Seen only in a search excerpt; the page did not load for me |
| Share screen | ⇧⌘S | Zoom | same | UNVERIFIED | Same reason. The article is reported to offer a "global shortcut" option; not confirmed on Mac |
| Mute / unmute | ⇧⌘M | Teams | [Microsoft](https://support.microsoft.com/en-us/accessibility/teams/keyboard-shortcuts-for-microsoft-teams) | VERIFIED-DOCS | ⌥Space unmutes briefly |
| Camera on / off | ⇧⌘O | Teams | same | VERIFIED-DOCS | |
| Share tray | ⇧⌘E | Teams | same | VERIFIED-DOCS | Opens the tray; does not start sharing by itself |
| Mute / unmute | ⌘D | Google Meet | [Google](https://support.google.com/a/users/answer/9896256?hl=en&co=GENIE.Platform%3DDesktop) | VERIFIED-DOCS | Meet tab must be focused; ⌘D bookmarks on other pages |
| Camera on / off | ⌘E | Google Meet | same | VERIFIED-DOCS | |
| Present | ⌃⌘T | Google Meet | same | VERIFIED-DOCS | |
| Raise hand | ⌃⌘H | Google Meet | same | VERIFIED-DOCS | |
| Mute, camera, share | none listed | FaceTime | [Apple](https://support.apple.com/guide/facetime/keyboard-shortcuts-fctma3b7b94b/mac) | VERIFIED-DOCS (absence) | The page lists window and layout keys only |

## Media and creative apps

Sources: the manual shipped at `/Applications/DaVinci Resolve/DaVinci Resolve Manual.pdf` (PDF pages given), [Final Cut Pro guide](https://support.apple.com/guide/final-cut-pro/keyboard-shortcuts-ver90ba5929/mac), [Figma help](https://help.figma.com/hc/en-us/articles/360040328653-Use-Figma-products-with-a-keyboard), [Blender default keymap in source](https://raw.githubusercontent.com/blender/blender/main/scripts/presets/keyconfig/keymap_data/blender_default.py) and [Blender manual](https://docs.blender.org/manual/en/latest/interface/keymap/blender_default.html).

| Action | Keys | App | Status | Notes |
|---|---|---|---|---|
| Play back / stop / play forward | J / K / L | DaVinci Resolve | VERIFIED-LOCAL (p. 728) | Press J or L again to go faster |
| Previous / next frame | ← / → | DaVinci Resolve | VERIFIED-LOCAL (p. 727) | ⇧← / ⇧→ is one second |
| Timeline zoom out / in | ⌘- / ⌘= | DaVinci Resolve | VERIFIED-LOCAL (p. 711) | ⇧Z fits |
| Play back / stop / play forward | J / K / L | Final Cut Pro | VERIFIED-DOCS | ⌃J, ⌃K while editing text |
| Previous / next frame | ← / → | Final Cut Pro | VERIFIED-DOCS | ⇧← / ⇧→ is 10 frames |
| Zoom in / out / fit | ⌘+ / ⌘- / ⇧Z | Final Cut Pro | VERIFIED-DOCS | |
| Canvas zoom in / out | ⌘+ / ⌘- | Figma | VERIFIED-DOCS | |
| Other Figma keys (frames, brush) | | Figma | UNVERIFIED | Not on the page read |
| Brush size smaller / larger | [ / ] | Photoshop | UNVERIFIED | Commonly cited. Adobe's help site refused my request |
| Canvas zoom in / out | ⌘+ / ⌘- | Photoshop | UNVERIFIED | Same |
| Brush size, canvas zoom | | Affinity | UNVERIFIED | affinity.help refused my request. The menu file lists "Actual Size" as ⌘8, but most Affinity keys are not in that file |
| 3D view zoom | ⌃= / ⌃-, numpad + / -, ⌃ middle drag, trackpad pinch | Blender | VERIFIED-DOCS | |
| Brush size / strength | F / ⇧F, then drag | Blender | VERIFIED-DOCS | Paint and sculpt modes |
| Previous / next frame | ← / → | Blender | VERIFIED-DOCS | ↑ / ↓ jumps keyframes |
| Play | Space | Blender | VERIFIED-DOCS | Space's action is a user setting |
| J / K / L | none found | Blender | VERIFIED-DOCS (absence in keymap source) | |

## Not covered
Adobe Acrobat is installed but no action in the brief needed it, and Adobe's shortcut page refused my request. Nothing here was tested by pressing keys.
