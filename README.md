<p align="center"><a href="https://swaypad.vercel.app/"><img src="docs/images/cover.jpg" width="100%" alt="Swaypad. Hold a key. Slide a finger. A laptop with its trackpad lit up, and the same guide on its screen showing Next track."></a></p>

<p align="center">
  <a href="https://github.com/trishsai/swaypad/actions/workflows/checks.yml"><img src="https://github.com/trishsai/swaypad/actions/workflows/checks.yml/badge.svg" alt="Checks"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-4b0b6b" alt="MIT license"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-4b0b6b" alt="macOS 14 or later">
  <img src="https://img.shields.io/badge/status-alpha-a950b7" alt="Status: alpha">
</p>

<p align="center">
  <a href="https://swaypad.vercel.app/"><b>Try the demo in your browser</b></a> ·
  <a href="https://github.com/trishsai/swaypad/releases">Download</a> ·
  <a href="#coding-agents">Coding agents</a> ·
  <a href="#memory">Memory</a> ·
  <a href="#what-works-today">What works today</a> ·
  <a href="#build-it">Build it</a> ·
  <a href="https://swaypad.vercel.app/docs/">Guide</a>
</p>

# Swaypad

A Mac app that turns the trackpad into controls for the app in front, but only while you hold a key. Hold ⇧ too and it runs your coding agents: Claude Code, Codex, T3 Code, Grok Build and five more.

**The problem.** A MacBook has a large, precise surface that mostly moves a pointer. Volume, tabs, zoom, timelines and coding sessions each have their own shortcuts, and they differ in every app. Tools that map gestures can do nearly anything, but you start with an empty grid and have to remember what you put where.

**What Swaypad does.** Hold the right ⌥ Option key and a guide appears on your screen showing what each part of the trackpad does *in this app*. Slide, watch it happen, let go. The trackpad is a trackpad again.

<p align="center"><a href="https://swaypad.vercel.app/"><img src="docs/images/tour.webp" width="100%" alt="A tour of the website: the camera goes through a key, a window and the trackpad, into the laptop, up to its memory, and back out of the screen."></a></p>

<sub>The website, recorded. It is a drawing you can play with, not the app itself. [Open it](https://swaypad.vercel.app/)</sub>

## The five areas

Where your finger lands decides what it controls, until you lift it.

| Area | Move | Usually |
|---|---|---|
| **Right edge** | up and down | Volume, in every app |
| **Left edge** | up and down | Zoom or text size, or brightness |
| **Top edge** | left and right | Tabs, tracks or coding sessions |
| **Bottom edge** | left and right | Problems, frames or log pages |
| **Middle** | four directions, and a click | One-off things such as Back or Open terminal |

![Three states of the guide: the VS Code layout, three tabs forward in Safari, and Back waiting for release](docs/images/guide.png)

Edges act as you slide, and sliding back undoes the step. The middle waits until you let go, so sliding back cancels it. Anything disruptive, such as leaving a meeting, also needs a click.

## The Ring

Hold right ⌥ and ⌘ together. They sit side by side, so one thumb covers both. Eight things you chose stand in a circle, the same eight in every app: open an app, press a shortcut, type a snippet, run a saved command. Slide toward one and let go, or slide back to cancel.

![The Ring at rest, with Calendar picked, and with a saved command waiting for a click](docs/images/ring.png)

It starts with a screenshot, the microphone, play or pause, Calendar, Terminal, Notes, Safari and Finder.

## Writing

In Notes, TextEdit, Pages, Word, Obsidian, Bear, iA Writer and Ulysses, the middle of the trackpad moves the text cursor, the way sliding on an iPhone's space bar does. Letters sideways and lines up and down, in one slide. The top edge jumps by word, the bottom edge selects by word, and the left edge undoes and redoes.

## Coding agents

Hold right ⌥ and ⇧ in any app.

![Three states of the agent guide: a session that needs permission, a prompt ready to send with one click, and a changed file](docs/images/agents.png)

- **See who needs you.** A light for each session. Click to jump to the next one waiting.
- **Send a saved prompt.** Slide the left edge to choose. The card shows the whole message and where it is going, and only a click sends it. A prompt can include the text you have selected.
- **See what changed.** Slide the bottom edge through the files git lists in that project, and click to open one.
- **Read a permission request in full**, then answer it in the session. **No gesture can approve a request**, and Swaypad won't send a prompt to a session that is waiting for your answer.
- **Start another session** in the same project, with the model and effort you chose where the tool allows it.
- **Check what is left** of your Codex and Antigravity limits, and keep the Mac awake while an agent works. Both are off until you turn them on.

**Let your agent design your trackpad.** Ask it for a layout and it can propose one with the command line tool inside the app. Swaypad lists every shortcut and command the layout would run, and you accept or decline.

```sh
/Applications/Swaypad.app/Contents/Helpers/swaypad --help
```

| Tool | Status | Permission requests | Send a saved prompt | Open the session | Tried so far with |
|---|---|---|---|---|---|
| Claude Code | Yes | Read in full | Background or ended sessions | Yes | Real sessions, and one real run of its hooks |
| Codex | Yes, once you trust the hooks | Read in full | Queued as the next turn | Yes | Limits for real, the rest with samples |
| T3 Code | Projects you add | Says it's waiting | Yes | Yes, by its link | Real threads. Sending not tried |
| Grok Build (was Cursor) | Yes | Says it's waiting, terminal only | Ended terminal sessions | Terminal. Desktop comes to the front | Samples |
| GitHub Copilot CLI | Yes | Says it's waiting | Ended sessions | Yes | Samples |
| Droid | Yes | Says it's waiting | Ended sessions | Yes | Samples |
| Kiro | Yes | Read in full | No | Yes | Samples |
| Antigravity | Yes | No | No | Yes | Limits for real, the rest with samples |
| OpenCode | Yes | Says it's waiting | No | No | Samples |

"Samples" are made-up reports written from that tool's own documentation. **Sending a prompt has not been run against any real agent yet.**

## Shortcuts for your tools

These come ready-made. Slide the top edge to walk along, slide back to undo.

| | Top edge | Middle | Click |
|---|---|---|---|
| **T3 Code** | Threads | ↑ wider panel, ↓ terminal, ← sidebar, → changes | Go to a file |
| **Claude** | Chats | ↑ new chat, ↓ changes, ← sidebar, → search | |
| **Claude Code** in Terminal, iTerm2 or Ghostty | Tabs | ↑ task list, ↓ interrupt (needs a click), ← search history, → run in background | Read the transcript |
| **Terminal, iTerm2, Ghostty, Warp** | Tabs | ↑ ↓ jump between commands, ← → panes, where the app has them | Split the pane |

Swaypad never guesses that Claude Code is running. You switch a terminal to its keys in Controls. [All of them, with sources](docs/PROFILES.md#ready-made-layouts-for-coding).

## Memory

Swaypad waits all day for one key, so it should cost almost nothing while it waits. It sits at **8.8 MB, less than a quarter of BetterTouchTool's 40.5 MB**.

![Nine equal glass boxes filled with keycaps, one for each megabyte. Swaypad's box is nearly empty at 8.8 MB. SlideSense is at 8.5, MacPad and Padrail 10.3, Trackpad2 18.1, ZincWolf Trackpad 19.8, Brink 20.4, BetterTouchTool 40.5 and TrackStudio 42.5](docs/images/memory.jpg)

The guide is only built while you hold the key. A minute after you close Swaypad's window, it quietly restarts itself to hand back what the window used.

<sub>Median of three launches on a clean GitHub Mac with macOS 15.8.3, from Apple's `footprint` tool, the figure Activity Monitor calls Memory. Windows were closed where that was possible: Brink's setup panel and BetterTouchTool's first notice stayed open, and ZincWolf had no licence entered. First launches, with their welcome screens, are not counted. Swaypad uses about 40 MB while its own window is open. [The run](https://github.com/trishsai/swaypad/actions/runs/51860877436), [Swaypad's own run for Alpha 4](https://github.com/trishsai/swaypad/actions/runs/51923481784), done the same way a day later, and [the script](scripts/memory/bench.sh).</sub>

## And the rest

- **23 ready-made layouts** for browsers, editors, terminals, writing, creative apps, meetings and coding agents. They switch with the app in front. [Try them all](https://swaypad.vercel.app/#layouts)
- **Any menu command.** Swaypad reads an app's own menus, so you pick a command from a list instead of looking up its shortcut.
- **Snippets.** Put an address or a sign-off on any area or on the Ring. Swaypad types it, leaves the clipboard alone, and won't type into a password field.
- **Share a layout as a file.** Send someone the `.swaypad` file. It opens in a review that spells out every app, shortcut, snippet and command in it, and adds nothing until they accept.
- **An editor you can read.** Click an area on a picture of the trackpad and choose what it does. No code needed.
- **"Why didn't it work?"** Every gesture that did not run is listed with its reason, such as a menu command that is switched off or a missing permission.
- **Conflict warnings** when a layout meets a macOS gesture, another trackpad app or a taken key.
- **A way out.** ⌃⌥⌘Esc turns everything off from the keyboard.
- Sensitivity, swapped edges for left-handed use, reduced motion and a dark theme.

| Controls | Agents |
|---|---|
| ![The Controls window with the Safari layout](docs/images/controls.png) | ![The Agents window with three sample sessions, one of them needing permission](docs/images/agents-window.png) |

<sub>Drawn by the app itself (`Swaypad --render`) with sample sessions.</sub>

## How it compares

Other good apps also turn a trackpad into controls. These are the closest ones. Cells link to the maker's own page. "–" means we could not find it there, not that it is missing.

| | Swaypad | [BetterTouchTool](https://folivora.ai) | [ZincWolf Trackpad](https://zincwolf.app/trackpad) | [Trackpad2](https://github.com/ankitsny/trackpad2) | [MacPad](https://github.com/samrat2825/macpad) |
|---|---|---|---|---|---|
| Coding agents | **Nine tools, live status** | [Codex](https://folivora.ai/features/actions/) | [Shortcut pads for four](https://zincwolf.app/trackpad) | – | – |
| Reads a permission request to you | **Yes, from three tools** | – | – | – | – |
| Shows a whole prompt before it's sent | **Yes** | – | – | – | – |
| Browse what an agent changed | **Yes** | – | – | – | – |
| Tells you why a gesture didn't run | **Yes** | – | – | – | – |
| Layouts per app | Yes | [Yes](https://docs.folivora.ai/docs/configuration/global-vs-app-specific/) | Yes | Yes | Yes |
| On-screen guide | Yes, names each action | [Yes](https://docs.folivora.ai/docs/trackpad-mouse/magic-mouse-trackpad/) | Yes | Yes | Yes |
| Eight actions in a circle | Yes, on ⌥ and ⌘ | [If you build the menu](https://community.folivora.ai/t/tutorial-circular-floating-menu-that-can-be-shown-by-long-right-click-or-gesture/39847) | – | – | – |
| Slide to move the text cursor | Yes, in Writing | – | – | – | – |
| Type a snippet | Yes | [Yes](https://folivora.ai/features/actions/) | – | Yes | Yes |
| Share a layout as a file | Yes, and you see all of it first | [Yes](https://docs.folivora.ai/docs/configuration/presets/) | – | Yes | – |
| Any menu command | Yes, from a list | [Yes](https://folivora.ai/features/actions/) | – | – | – |
| AI can edit your setup | Yes, you accept each layout | [Yes](https://folivora.ai/features/) | – | – | – |
| Draw shapes | No | [Yes](https://folivora.ai/features/trackpad-gestures/) | Yes | No | Yes |
| Memory while waiting | **8.8 MB** | 40.5 MB | 19.8 MB | 18.1 MB | 10.3 MB |
| Price | Free, open source | [$15 or $25](https://folivora.ai/buy/) | $19.99 | Free, open source | Free, open source |

BetterTouchTool does far more outside the trackpad, and it can approve Codex requests, which Swaypad leaves out on purpose. Checked 25 December 2026, with [sources and more apps](docs/research/competitors.md).

## What works today

Checked on a MacBook Air M2 with macOS 15.6. "Real" means it ran on the Mac with the real thing. "Simulated" means the code ran against made-up input.

| Part | State |
|---|---|
| Hold right ⌥, slide up the right edge, volume follows | **Real**, by hand, with the Alpha 1 download, and another app in front: 702 touch readings, no permission granted |
| The other three edges, the middle and clicks | Simulated fingers |
| Handing focus back to your app after a hold | **Real**: 0.02 seconds by hand, up to 0.26 in other tries |
| Following the front app and switching profile | **Real** |
| ⌃⌥⌘Esc | macOS accepts the shortcut, and stopping mid-hold works. The key itself has **not been pressed by hand** |
| Listing Claude Code sessions and T3 Code threads | **Real** sessions |
| Claude Code hooks | **Real**, one run. Permission details are simulated |
| Hooks of the other tools | Simulated, from their documentation |
| The agent card, choosing prompts and files | Simulated fingers and sample sessions, real windows, a real git folder |
| Sending a prompt, starting a session, jumping to an open terminal tab | Built, **not yet run** |
| Codex and Antigravity limits | **Real** |
| The Ring, the Writing layout, snippets, opening an app from an area | Simulated fingers and keys. **Not yet tried by hand** |
| Opening a shared layout file | Tested with files. **Double-clicking one in Finder not yet tried** |
| Picking and running a menu command | **Real** in a test app. Reading Finder's menus too |
| Shortcuts (including every one in the terminal, T3 Code and Claude layouts), window moves, brightness, media and microphone keys | Built, **not yet run**. All but the microphone need Accessibility |
| Going back to low memory after the window was open | **Real**, 38 MB to about 9 MB, twice |
| ⌃⌥Space as the key to hold | Simulated key press, real response |
| 🌐 or ⌃⌥ as the key to hold | Built, **not yet tried** |
| Intel Macs, Magic Trackpad, a second display, full screen apps | **Not tested**. The download includes an Intel build |
| The demo on the website | A drawing in your browser that follows the app's rules. It controls nothing on your Mac |

If something here works or fails on your Mac, [a short report](https://github.com/trishsai/swaypad/issues/new/choose) moves the project forward.

## Install

Download the zip from [Alpha 4](https://github.com/trishsai/swaypad/releases/tag/v0.4.0-alpha.4). You need macOS 14 or later and a built-in or Magic Trackpad.

1. Unzip it and move **Swaypad** to Applications.
2. Open it. Apple has not notarized this build, so macOS will refuse.
3. Go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway** ([Apple's instructions](https://support.apple.com/guide/mac-help/mh40616/mac)).
4. Hold the right ⌥ Option key, wait for the guide, and slide a finger up the right edge of the trackpad.

Only do this if you trust the source. If you'd rather not, build it yourself.

## Build it

You need Xcode 26 or its command line tools. There are no packages to download, no keys and no configuration files.

```sh
git clone https://github.com/trishsai/swaypad.git
cd swaypad/app
./bundle.sh        # builds Swaypad.app and prints where it is
```

Your build is signed for your Mac only, so macOS may ask for Accessibility again after each rebuild. Set `SIGN_ID` to a code signing identity to avoid that.

The website is plain HTML, CSS and JavaScript: `python3 -m http.server` in `site/`. After a change in `site/js`, run `node scripts/site/build.mjs` to bundle it.

## Permissions and privacy

| | Without permission | With Accessibility |
|---|---|---|
| Volume, guide, profiles, agent sessions, saved prompts | ✓ | ✓ |
| Pressing shortcuts, menu commands, moving windows, brightness and media keys, selected text in a prompt | | ✓ |

Swaypad never asks for Screen Recording, your files or to listen to the microphone. macOS may ask before it selects a Terminal or iTerm2 tab. It has no account, analytics or server, and it does not record what you type or what is on screen. The last 50 gestures stay in memory to answer "why didn't it work?". A small log, `~/Library/Logs/Swaypad.log`, holds timings and touch counts.

Your coding tools' settings are changed only when you switch that tool on. A backup is made first, and switching it off removes only what Swaypad added.

## Configuration

Everything is in the app: the key to hold, sensitivity, swapped edges and each profile. Profiles are one JSON file. A shared layout is the same format with a `.swaypad` ending. The [profile format](docs/PROFILES.md) is documented. An imported file can contain commands, so Swaypad lists them before you accept.

## How it works

```mermaid
flowchart LR
  K["Held key"] --> I["Input source<br/>touches as 0 to 1 positions"]
  T["Trackpad"] --> I
  I --> R["Gesture recognizer<br/>area, direction, steps"]
  P["Profile for the front app"] --> R
  R --> E["Engine"]
  E --> G["Guide on screen"]
  E --> A["Actions<br/>volume, shortcuts, windows"]
  H["Agent hooks and session lists"] --> E
  C["Conflict checks"] --> E
```

macOS sends touch positions only to the app in front. So for the length of a hold, Swaypad steps in front with an invisible panel, reads one finger, then hands focus back and only then sends anything. If your app does not come back to the front, nothing is sent. With Accessibility on, it first tries an event tap that leaves focus alone. It uses public APIs only, with no private multitouch framework. The tests behind these choices, including what failed, are in [docs/FEASIBILITY.md](docs/FEASIBILITY.md).

| Folder | What is in it |
|---|---|
| [`app/`](app) | The Mac app in Swift: `SwaypadCore` (engine, no interface), `Swaypad` (interface), `swaypad-hook` (tiny helper for agent hooks), `swaypad` (command line tool), tests |
| [`site/`](site) | The website and its playable demo |
| [`model/`](model) | The Blender scripts that build the website's laptop and its insides |
| [`docs/`](docs) | [Design](docs/DESIGN.md), [feasibility](docs/FEASIBILITY.md), [profile format](docs/PROFILES.md), [research](docs/research) |
| [`spikes/`](spikes) | The small test apps behind the feasibility report. Not part of the product |

## Tests

```sh
cd app && swift test                # engine, recognizer, profiles, hooks, volume
node scripts/check-links.mjs        # every local link and image, run from the top folder
```

There are 227 tests. They cover everything that does not need a finger. For a check on your own Mac, quit Swaypad and run `Swaypad.app/Contents/MacOS/Swaypad --check`. It takes focus for a moment, so save your typing for afterwards.

## Known limits

- **Alpha.** Not notarized, with no automatic updates.
- The right ⌥ key types accents and symbols on some keyboards. A quick press still does; only holding it alone for a moment starts Swaypad. If that gets in your way, choose another key in Settings.
- A hold ends by itself after 20 seconds.
- Put your finger down *after* the guide appears. A finger already resting on the trackpad is not seen until you lift it.
- Without the event tap, your app briefly loses focus while you hold, and shortcuts run when you let go instead of as you slide.
- The pointer may move slightly during a hold.
- Brightness has no number, because macOS has no public way to read it.
- Some HDMI and USB audio devices don't let macOS change their volume.
- macOS keeps its own three and four finger gestures, and a two finger swipe from the right edge still opens Notification Center.
- Most tools report that a session is waiting but not what it is asking.
- Swaypad can't type into a session that is open in a terminal. No tool offers a supported way.
- Changed files are the project's uncommitted changes from git, whoever made them.

## Contributing

The most useful help is trying it on your Mac and [reporting what happened](https://github.com/trishsai/swaypad/issues/new/choose). [CONTRIBUTING.md](CONTRIBUTING.md) has the setup and the few rules the project keeps. Report security problems [privately](SECURITY.md). Changes are in the [changelog](CHANGELOG.md).

## License

[MIT](LICENSE) © 2026 Trishanth Ghattamaneni. The website uses [three.js](https://threejs.org) (MIT) and subsets of [Funnel Display and Funnel Sans](https://github.com/Dicotype/Funnel) under the [SIL Open Font License](site/fonts/OFL.txt).

Swaypad is a working name. It is not affiliated with Apple or any app mentioned here.
