<p align="center"><img src="docs/images/cover.png" width="100%" alt="Swaypad. Hold a key, slide a finger, let go. The guide shows the volume at 62 while a finger slides up the right edge."></p>

<p align="center">
  <a href="https://github.com/trishsai/swaypad/actions/workflows/checks.yml"><img src="https://github.com/trishsai/swaypad/actions/workflows/checks.yml/badge.svg" alt="Checks"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-211e4e" alt="MIT license"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-211e4e" alt="macOS 14 or later">
  <img src="https://img.shields.io/badge/status-alpha-f4be6a" alt="Status: alpha">
</p>

<p align="center">
  <a href="https://swaypad.vercel.app/"><b>Try the demo in your browser</b></a> ·
  <a href="https://github.com/trishsai/swaypad/releases">Download</a> ·
  <a href="#what-works-today">What works today</a> ·
  <a href="#build-it">Build it</a> ·
  <a href="https://swaypad.vercel.app/docs/">Guide</a>
</p>

# Swaypad

A Mac app that turns the trackpad into controls for the app in front, but only while you hold a key.

**The problem.** A MacBook has a large, precise surface that mostly moves a pointer. Volume, tabs, zoom, timelines and coding sessions each have their own shortcuts, and they differ in every app. Tools that map gestures can do nearly anything, but you start with an empty grid and have to remember what you put where.

**What Swaypad does.** Hold the right ⌥ Option key and a guide appears on your screen showing what each part of the trackpad does *in this app*. Slide, watch it happen, let go. The trackpad is a trackpad again.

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

## Features

- **16 ready-made profiles** for browsers, editors, terminals, creative apps, meetings and coding agents. They switch with the app in front. [See them all](https://swaypad.vercel.app/#profiles)
- **An editor you can read.** Click an area on a picture of the trackpad and choose what it does. No code needed.
- **"Why didn't it work?"** Every gesture that did not run is listed with its reason, such as a menu command that is switched off or a missing permission.
- **Conflict warnings** when a layout meets a macOS gesture, another trackpad app or a taken key.
- **Coding sessions.** Hold ⇧ too, and you can move through Claude Code, Codex and T3 Code sessions, see which one needs you, read a permission request in full and open it. **No gesture can approve a request.**
- **A way out.** ⌃⌥⌘Esc turns everything off from the keyboard.
- Sensitivity, swapped edges for left-handed use, reduced motion and a dark theme.

| Controls | Why didn't it work? |
|---|---|
| ![The Controls window with the Safari layout](docs/images/controls.png) | ![A list of recent gestures, one blocked with its reason](docs/images/why.png) |

<sub>Drawn by the app itself (`Swaypad --render`) with sample sessions.</sub>

## What works today

Checked on a MacBook Air M2 with macOS 15.6. "Real" means it ran on the Mac with the real thing. "Simulated" means the code ran against made-up input.

| Part | State |
|---|---|
| Hold right ⌥, slide up the right edge, volume follows | **Real**, by hand, with the Alpha 1 download and another app in front: 702 touch readings, no permission granted |
| The other three edges, the middle and clicks | Simulated fingers |
| Handing focus back to your app after a hold | **Real**: 0.02 seconds by hand, up to 0.26 in other tries |
| Following the front app and switching profile | **Real** |
| ⌃⌥⌘Esc | macOS accepts the shortcut, and stopping mid-hold works. The key itself has **not been pressed by hand** |
| Listing Claude Code sessions and T3 Code threads | **Real** sessions |
| Claude Code hooks, permission details | Simulated |
| Everything for Codex | Simulated |
| Shortcuts, window moves, brightness and media keys | Built, **not yet run**. They need Accessibility |
| ⌃⌥Space as the key to hold | Simulated key press, real response |
| 🌐 or ⌃⌥ as the key to hold | Built, **not yet tried** |
| Intel Macs, Magic Trackpad, a second display, full screen apps | **Not tested**. The download includes an Intel build |
| The demo on the website | A drawing in your browser that follows the app's rules. It controls nothing on your Mac |

If something here works or fails on your Mac, [a short report](https://github.com/trishsai/swaypad/issues/new/choose) moves the project forward.

## Install

Download the zip from [Alpha 1](https://github.com/trishsai/swaypad/releases/tag/v0.1.0-alpha.1). You need macOS 14 or later and a built-in or Magic Trackpad.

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

The website is plain HTML, CSS and JavaScript with no build step: `python3 -m http.server` in `site/`.

## Permissions and privacy

| | Without permission | With Accessibility |
|---|---|---|
| Volume, guide, profiles, agent sessions | ✓ | ✓ |
| Pressing shortcuts, moving windows, brightness and media keys | | ✓ |

Swaypad never asks for Screen Recording, the microphone or your files. It has no account, analytics or server, and it does not record what you type or what is on screen. The last 50 gestures stay in memory to answer "why didn't it work?". A small log, `~/Library/Logs/Swaypad.log`, holds timings and touch counts.

Your Claude Code and Codex settings are changed only when you switch that tool on. A backup is made first, and switching it off removes only what Swaypad added.

## Configuration

Everything is in the app: the key to hold, sensitivity, swapped edges and each profile. Profiles are one JSON file that you can export and share. The [profile format](docs/PROFILES.md) is documented. An imported file can contain commands, so Swaypad lists them before you accept.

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
| [`app/`](app) | The Mac app in Swift: `SwaypadCore` (engine, no interface), `Swaypad` (interface), `swaypad-hook` (tiny helper for agent hooks), tests |
| [`site/`](site) | The website and its playable demo |
| [`docs/`](docs) | [Design](docs/DESIGN.md), [feasibility](docs/FEASIBILITY.md), [profile format](docs/PROFILES.md), [research](docs/research) |
| [`spikes/`](spikes) | The small test apps behind the feasibility report. Not part of the product |

## Tests

```sh
cd app && swift test                # engine, recognizer, profiles, hooks, volume
node scripts/check-links.mjs        # every local link and image, run from the top folder
```

There are 102 tests. They cover everything that does not need a finger. For a check on your own Mac, quit Swaypad and run `Swaypad.app/Contents/MacOS/Swaypad --check`. It takes focus for a moment, so save your typing for afterwards.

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
- T3 Code reports that a thread is waiting but not what it is asking.

## Other apps to look at

Swaypad is not the first to do this. [BetterTouchTool](https://folivora.ai) can script nearly everything, and [ZincWolf Trackpad](https://zincwolf.app/trackpad), [Trackpad2](https://github.com/ankitsny/trackpad2) and [MacPad](https://github.com/samrat2825/macpad) also use a held key. The [comparison](docs/research/competitors.md) has sources. Swaypad's own angle is a guide that previews each action, reasons when one fails, and live coding sessions.

## Contributing

The most useful help is trying it on your Mac and [reporting what happened](https://github.com/trishsai/swaypad/issues/new/choose). [CONTRIBUTING.md](CONTRIBUTING.md) has the setup and the few rules the project keeps. Report security problems [privately](SECURITY.md). Changes are in the [changelog](CHANGELOG.md).

## License

[MIT](LICENSE) © 2026 Trishanth Ghattamaneni. The website font, Geologica, is under the [SIL Open Font License](site/fonts/OFL.txt).

Swaypad is a working name. It is not affiliated with Apple or any app mentioned here.
