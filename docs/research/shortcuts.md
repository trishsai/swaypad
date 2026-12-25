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

Installed versions read: Safari 18.6, Chrome 159.0.8154.113, Arc 1.70.0, Brave 141.1.83.109, VS Code 1.140.0, Cursor 3.36.4, Xcode 26.3, zoom.us 6.7.7, DaVinci Resolve 20.3.2, Affinity 3.0.2, macOS 15.6.1.

## Traps to design around
1. **Arc is not Chrome.** In Arc, ⌘⌥← and ⌘⌥→ switch Spaces, not tabs. Tabs are ⌘⌥↑ and ⌘⌥↓.
2. **Xcode "next issue" is ⌘'**, not F8.
3. **VS Code and Cursor have no default key for "Run Test Task".**
4. **Blender zooms with ⌃= and ⌃- (Control, not Command).** Blender's default keymap has no J/K/L playback that I could find.
5. **Zoom, Teams and Meet use three different mute keys.** Match the app, and for Meet the browser tab, before sending anything.
6. **FaceTime lists no mute, camera or share shortcut.**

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
