# Swaypad competitor research

Checked: 2026-12-25. Sources are official sites, official docs, official repos or App Store listings that I fetched on that date. Nothing was installed or run, so this records what each maker says, not how well it works. Star counts and dates come from the GitHub API on the same day.

"Not stated" means I did not find the claim on the official pages I read. It does not mean the app lacks the feature.

## Read this first: the core idea already exists

"Hold a key, the trackpad becomes a control pad, release and it is normal again" is already sold, including per-app layouts.

| Product | What it says it does | Source |
|---|---|---|
| ZincWolf Trackpad | Hold Right Command (changeable, including fn and combos). Edge sliders, 1 to 8 top buttons, a draw pad, a layout per app, 42 ready-made pads (31 for named apps, including Claude, ChatGPT, Codex, Xcode, VS Code, Terminal, Figma, Zoom), on-screen indicator or full pad or nothing, a haptic tick per slider step, two-finger gestures stay with macOS, layouts export as files. $19.99 once, macOS 14+, notarized. | https://zincwolf.app/trackpad |
| Trackpad2 | Hold Right Command (changeable). Cursor stays still, brightness and volume edges, per-app top buttons, tab carousel, haptics at 4 strengths, editable layouts with JSON export. Free, MIT. Repo created 2026-12-24. | https://github.com/ankitsny/trackpad2 |
| MacPad | Hold Right Command (changeable). Translucent on-screen pad that mirrors the trackpad, sliders, up to 8 buttons, layouts per app, drawn shapes. Free, MIT. Says it takes after ZincWolf. Repo created 2026-12-24. | https://github.com/samrat2825/macpad |

So Swaypad should not be described as the first or only hold-a-key trackpad pad.

## Each tool

### BetterTouchTool
- Trackpad taps, clicks, swipes, drawings and more on 1 to 5 fingers. https://folivora.ai/features/trackpad-gestures/
- App-specific gestures: yes, with global gestures and per-app overrides. https://docs.folivora.ai/docs/configuration/global-vs-app-specific/
- Modifier-held gestures: yes ("Trigger only if specific modifier keys are pressed"). Also a HUD overlay and extra haptic feedback per gesture. https://docs.folivora.ai/docs/trackpad-mouse/magic-mouse-trackpad/
- Continuous controls: yes (volume, brightness, MIDI values, scripts). https://docs.folivora.ai/docs/trackpad-mouse/continuous-gestures/
- Floating menus and widgets. https://docs.folivora.ai/docs/floating-menus/overview/
- Presets and preset sharing. https://docs.folivora.ai/docs/configuration/presets/
- Price: $15 (2 years of updates) or $25 lifetime, 45-day trial. https://folivora.ai/buy/
- Open source: no public source found.

### Multitouch
- Trackpad and Magic Mouse gestures, key and mouse button remaps, includes Rectangle Pro. macOS 14+, free for 30 days, 3 devices per license. https://multitouch.app/
- $19.99 USD (Paddle price API, product 525491). https://checkout.paddle.com/api/2.0/prices?product_ids=525491
- The official localization repo has the strings "Disable Gestures for %@", "Optional Modifier Keys", "Adjust Volume", "Adjust Screen Brightness" and "Provide haptic feedback where possible". https://github.com/rxhanson/Multitouch-Community
- Per-app gesture mappings, HUD and ready-made profiles: not stated.
- Open source: the localization repo is public. No public app source found.

### Swish
- Window, Dock and menu bar control by trackpad gestures and hotkeys. $16 once, also on Setapp. https://highlyopinionated.co/swish/
- Release notes mention a "Super Modifier", a list of excluded apps, browser tab gestures and, since 1.8, live animated snap previews. https://github.com/chrenn/swish-dl/releases
- Haptics: not stated on a visible official page. The words about haptic feedback in the site's HTML are inside a commented-out block, so I did not count them.
- Continuous sliders: not stated. Open source: no public app source found.

### GlideBar
- The only Mac app I found with this exact name is "GlideBar - Floating Touch Bar" in the Mac App Store: a floating on-screen bar with per-app "Smart App Contexts", a media scrubber, system sliders and mic mute. Free, version 1.3, macOS 13+. https://apps.apple.com/us/app/glidebar-floating-touch-bar/id6807047118
- It is not presented as a trackpad gesture tool. If the brief meant a different "GlideBar", I did not find it.

### Middle and MiddleClick
- Middle: middle click only (3-finger click or tap, 4-finger tap, force touch, fn plus click, Magic Mouse). macOS 14+, free for 7 days. https://middleclick.app/ Price $7.99: https://checkout.paddle.com/api/2.0/prices?product_ids=573204
- MiddleClick is a separate free GPL-3.0 project. https://github.com/artginzburg/MiddleClick A paid successor, WheelClick ($4.99 extras), is at https://wheelclick.app/

### Jitouch
- Multi-touch and drawn-character gestures for trackpad and Magic Mouse. https://www.jitouch.com/
- GPL-3.0, 477 stars, last push 2026-12-06. https://github.com/JitouchApp/Jitouch
- HUD, haptics, profiles: not checked in enough detail to state.

### Loop
- Window manager: hold a trigger key and move the pointer in a radial menu, with preview and keyboard shortcuts. Free, GPL-3.0, about 12,000 stars. https://github.com/MrKai77/Loop
- Its string catalog includes "Haptic feedback" and "Excluded Apps". https://github.com/MrKai77/Loop

### Rectangle Pro
- Window manager with a modifier-plus-cursor "window throw", snap areas and a footprint preview. macOS 13.5+, free for 10 days, 3 devices. https://rectangleapp.com/pro/
- $9.99 USD: https://checkout.paddle.com/api/2.0/prices?product_ids=580977
- Its strings include "Haptic feedback" and "Ignore %@". https://github.com/rxhanson/Multitouch-Community

### Hammerspoon
- Free, MIT scripting tool. You can build gesture-like behaviour, per-app rules and drawn HUDs yourself. https://github.com/Hammerspoon/hammerspoon
- Gesture events and touch data: https://www.hammerspoon.org/docs/hs.eventtap.event.html
- The home page says Hammerspoon 2 needs macOS 27 or later. https://www.hammerspoon.org/

### Karabiner-Elements
- Free, Unlicense keyboard customizer with per-app conditions. https://github.com/pqrs-org/Karabiner-Elements
- Its MultitouchExtension can change keys while a finger is on the trackpad. It is not a trackpad gesture engine. https://karabiner-elements.pqrs.org/docs/manual/misc/multitouch-extension/

### Edge-slider and zone apps (newer)
| App | Notes | Source |
|---|---|---|
| TrackStudio | $5 once, 3-day trial, macOS 13+. Edges, corners, custom areas, per-app scenes, haptics. Zones are described as part of the trackpad, not a hold-a-key mode. | https://trackstudio.xyz/ |
| Slidr | $4.99 once, macOS 12+. Edge sliders, haptics, native HUD, optional "Hold-to-Slide Key", per-app pause. | https://slidr.xyz/ |
| EdgeBar | $9 once, macOS 13+. Edge volume and brightness, native HUD, optional required modifier. | https://edgebar.xyz/ |
| Haptiker | $7.99, 7-day trial. Four edge controls. | https://haptiker.app/ |
| Brink | Free, macOS 13+. Edge sliders, haptic ticks, optional "Require Fn or Option". | https://zerowing.in/brink/ |
| Padrail | Free, macOS 13+. Edge controls, an edge can "Adapt to the app". No license file found. | https://github.com/iancona/padrail |
| SlideSense | Free, MIT, about 240 stars. | https://github.com/shashvat1965/slidesense |

### Coding-agent status apps (no trackpad control)
| App | Notes | Source |
|---|---|---|
| CodeIsland | Free, MIT. Agent status, approvals and replies in the notch. About 2,650 stars. | https://github.com/wxtsky/CodeIsland |
| AgentWave | Free, MIT. Menu bar alerts with keyboard light and haptics when agents finish or need approval. | https://github.com/cankulekci/AgentWave |
| Herdbell | Menu bar app for Claude Code, Codex, Cursor and others, with approve and reply. | https://herdbell.com/ |
| NotchCenter | $7.99 notch app with AI agent approvals, macOS 14+. | https://notchcenter.com/ |

## What is and is not different about Swaypad

Not different (others already claim these):
- Hold a key to turn the trackpad into a control pad (ZincWolf, Trackpad2, MacPad).
- Layouts that follow the front app (ZincWolf, Trackpad2, MacPad, BetterTouchTool).
- On-screen guide, haptic ticks, edge sliders, ready-made profiles, export and import.
- Free and open source options.

Possibly different:
- Coding agent state inside the trackpad pad: jump to the next session that needs you, open that exact session, show what it is asking. I found no trackpad control app that claims this. This was a limited web and GitHub search, so say "we have not found one", not "the only one". The agent status apps above cover the status part without a trackpad, and ZincWolf already ships static shortcut pads for Claude and Codex.

Unverified:
- The planned Control Option Space path that needs no permission. It is written in the Swaypad code comments (`app/Sources/SwaypadCore/Model/Contracts.swift`). I did not test whether the whole feature (reading finger positions, stopping the pointer) works without permission.

## Design notes from this research
- Trackpad2 and MacPad say they read finger positions through Apple's private MultitouchSupport framework. https://github.com/ankitsny/trackpad2 and https://github.com/samrat2825/macpad. That route rules out the Mac App Store.
- ZincWolf says the permission is called "Accessibility" before macOS 27, "Device Control and Data Access" on 27.0 to 27.2, and "System & App Protection Override" on 27.3 and later. https://zincwolf.app/trackpad. I did not check this against an Apple page. Setup screens should be tested on each.
- Right Command is the common default key, and leaving two-finger scrolling alone is common.

## Table for the public website

Only claims with an official source. "Not stated" is not the same as "no". Recheck prices before publishing.

| App | Per-app gestures or layouts | Modifier or held key | Continuous controls | On-screen guide or HUD | Haptics | Ready-made profiles | Price (USD) | Open source |
|---|---|---|---|---|---|---|---|---|
| BetterTouchTool | [Yes](https://docs.folivora.ai/docs/configuration/global-vs-app-specific/) | [Yes](https://docs.folivora.ai/docs/trackpad-mouse/magic-mouse-trackpad/) | [Yes](https://docs.folivora.ai/docs/trackpad-mouse/continuous-gestures/) | [Yes](https://docs.folivora.ai/docs/trackpad-mouse/magic-mouse-trackpad/) | [Yes](https://docs.folivora.ai/docs/trackpad-mouse/magic-mouse-trackpad/) | [Presets](https://docs.folivora.ai/docs/configuration/presets/) | [$15 or $25](https://folivora.ai/buy/) | No public source found |
| ZincWolf Trackpad | [Yes](https://zincwolf.app/trackpad) | [Yes](https://zincwolf.app/trackpad) | [Yes](https://zincwolf.app/trackpad) | [Yes](https://zincwolf.app/trackpad) | [Yes](https://zincwolf.app/trackpad) | [42 pads](https://zincwolf.app/trackpad) | [$19.99](https://zincwolf.app/trackpad) | No public source found |
| Trackpad2 | [Yes](https://github.com/ankitsny/trackpad2) | [Yes](https://github.com/ankitsny/trackpad2) | [Yes](https://github.com/ankitsny/trackpad2) | [Yes](https://github.com/ankitsny/trackpad2) | [Yes](https://github.com/ankitsny/trackpad2) | [Built-in layouts](https://github.com/ankitsny/trackpad2) | [Free](https://github.com/ankitsny/trackpad2) | [MIT](https://github.com/ankitsny/trackpad2) |
| MacPad | [Yes](https://github.com/samrat2825/macpad) | [Yes](https://github.com/samrat2825/macpad) | [Yes](https://github.com/samrat2825/macpad) | [Yes](https://github.com/samrat2825/macpad) | Not stated | Not stated | [Free](https://github.com/samrat2825/macpad) | [MIT](https://github.com/samrat2825/macpad) |
| Multitouch | [Per-app disable](https://github.com/rxhanson/Multitouch-Community) | [Yes](https://github.com/rxhanson/Multitouch-Community) | [Volume, brightness](https://github.com/rxhanson/Multitouch-Community) | Not stated | [Yes](https://github.com/rxhanson/Multitouch-Community) | Not stated | [$19.99](https://checkout.paddle.com/api/2.0/prices?product_ids=525491) | No public app source found |
| Swish | [Excluded apps](https://github.com/chrenn/swish-dl/releases) | [Yes](https://github.com/chrenn/swish-dl/releases) | Not stated | [Snap previews](https://github.com/chrenn/swish-dl/releases) | Not stated | Not stated | [$16](https://highlyopinionated.co/swish/) | No public app source found |
| TrackStudio | [Yes](https://trackstudio.xyz/) | [To draw areas](https://trackstudio.xyz/) | [Yes](https://trackstudio.xyz/) | [Yes](https://trackstudio.xyz/) | [Yes](https://trackstudio.xyz/) | [Scenes](https://trackstudio.xyz/) | [$5](https://trackstudio.xyz/) | No public source found |
| Slidr | [Per-app pause](https://slidr.xyz/) | [Optional](https://slidr.xyz/) | [Yes](https://slidr.xyz/) | [Native HUD](https://slidr.xyz/) | [Yes](https://slidr.xyz/) | Not stated | [$4.99](https://slidr.xyz/) | No public source found |
| GlideBar - Floating Touch Bar | [Yes](https://apps.apple.com/us/app/glidebar-floating-touch-bar/id6807047118) | Not stated | [Sliders](https://apps.apple.com/us/app/glidebar-floating-touch-bar/id6807047118) | [Floating bar](https://apps.apple.com/us/app/glidebar-floating-touch-bar/id6807047118) | Not stated | Not stated | [Free](https://apps.apple.com/us/app/glidebar-floating-touch-bar/id6807047118) | No public source found |
| Rectangle Pro | [Ignore an app](https://github.com/rxhanson/Multitouch-Community) | [Yes](https://rectangleapp.com/pro/) | Not stated | [Footprint preview](https://rectangleapp.com/pro/) | [Yes](https://github.com/rxhanson/Multitouch-Community) | Not stated | [$9.99](https://checkout.paddle.com/api/2.0/prices?product_ids=580977) | No public app source found |
| Loop | [Excluded apps](https://github.com/MrKai77/Loop) | [Yes](https://github.com/MrKai77/Loop) | Not stated | [Menu and preview](https://github.com/MrKai77/Loop) | [Yes](https://github.com/MrKai77/Loop) | Not stated | [Free](https://github.com/MrKai77/Loop) | [GPL-3.0](https://github.com/MrKai77/Loop) |
| Middle | Not stated | [fn + click](https://middleclick.app/) | Not stated | Not stated | Not stated | Not stated | [$7.99](https://checkout.paddle.com/api/2.0/prices?product_ids=573204) | No public source found |
| Jitouch | Not stated | Not stated | Not stated | Not stated | Not stated | Not stated | [Free](https://github.com/JitouchApp/Jitouch) | [GPL-3.0](https://github.com/JitouchApp/Jitouch) |
| Hammerspoon | [Scriptable](https://www.hammerspoon.org/) | [Scriptable](https://www.hammerspoon.org/docs/hs.eventtap.event.html) | Not stated | [Scriptable](https://www.hammerspoon.org/) | Not stated | Not stated | [Free](https://github.com/Hammerspoon/hammerspoon) | [MIT](https://github.com/Hammerspoon/hammerspoon) |
| Karabiner-Elements (keyboard tool) | [Yes (keys)](https://github.com/pqrs-org/Karabiner-Elements) | [Yes (keys)](https://github.com/pqrs-org/Karabiner-Elements) | Not stated | Not stated | Not stated | Not stated | [Free](https://github.com/pqrs-org/Karabiner-Elements) | [Unlicense](https://github.com/pqrs-org/Karabiner-Elements) |

Before publishing: open each linked page again and confirm each cell, and add a "checked on" date. Swaypad's own row should list only what the shipped build does.
