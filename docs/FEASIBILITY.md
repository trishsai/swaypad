# Swaypad input feasibility

Checked 2026-12-25 on a MacBook Air M2 (Mac14,2), macOS 15.6.1, Xcode 26.3, Swift 6.2.4. No signing identity, one display, built-in speakers. Probe: `spikes/feasibility/`.

**Update, later on 2026-12-25:** the design moved to five areas of the trackpad that do different things. The first probe had shown nothing in a hands-on try. See [Trackpad areas](#trackpad-areas). It also found that a dictation app can already own Fn/Globe.

## Verdict

**Go, with one condition.** Volume, front-app profiles, the capture window, the watchdog and hot key registration work with no permission. The core promise, "a finger moves, the app underneath does not react, the pointer stays put", has **not** been proven, because it needs a finger. Run the manual script below before building the product on it. (**Settled later the same day** for the activation route: see [Real finger test](#real-finger-test-2026-12-25).)

"Ran here" means the probe did it on this Mac. "Synthetic" means the probe built the event itself and handed it to its own code, which says nothing about the hardware or the window server. "Documented" means an Apple page or SDK header says so. "Unverified" means exactly that.

| Requirement | Method | Permission | Evidence |
|---|---|---|---|
| Hold Fn/Globe | Event tap, `flagsChanged`, key code 63 | Accessibility | Logic ran here (synthetic). Tap creation and real key: **unverified** |
| Hold ⌃⌥Space | `RegisterEventHotKey`, press and release | None | Registration ran here (status 0). Handler ran here (synthetic). Real key: **unverified** |
| See Fn with no permission | `flagsState`, `keyState`, `NSEvent.modifierFlags` | None | Calls ran here with nothing held. Whether they show a held key: **unverified** |
| See other apps' mouse and scroll events | `NSEvent.addGlobalMonitorForEvents` | None | Ran here: received 24 of 24 mouse moves and 8 of 8 scrolls (user's real input, counts only) |
| See other apps' key presses | Same | Accessibility | Ran here: received 0 of 28 and 0 of 32 `keyDown` without it. Documented |
| Capture motion, no permission | Clear non-activating panel per screen | None | Ran here: hit-testable at 7 of 7 points, front app kept focus. Real finger routing: **unverified** |
| Capture motion, with permission | Active tap returns nil for move and scroll | Accessibility | **Unverified** |
| Freeze the pointer | `CGAssociateMouseAndMouseCursorPosition(0)` | None | Call returns success from a background app. **Effect unverified.** Apple documents it for a foreground app |
| Momentum does not leak after release | Keep swallowing until momentum ends | None or Accessibility | Momentum ignored in synthetic test. Real behaviour: **unverified** |
| Continuous volume | CoreAudio `VirtualMainVolume` | None | **Ran here**, numbers below |
| Mute | `kAudioDevicePropertyMute` | None | **Ran here**: toggled off and on again at volume 0, read back, restored |
| Devices without software volume | `AudioObjectIsPropertySettable` | None | Check ran here. No such device was attached: **unverified** |
| Front app and profile | `NSWorkspace.didActivateApplicationNotification` | None | **Ran here**: TextEdit 149 ms, Calculator 186 ms after the open request |
| Emergency stop | Separate hot key ⌃⌥⌘Esc | None | Registration ran here; stop mid-hold ran here (synthetic key). Real key: **unverified** |
| Watchdog | Background timer, `_exit` if main thread hangs | None | **Ran here**: hung child ended with status 70 in 1.6 to 1.8 s (limit set to 1 s) |
| Clean up on crash | Process death | None | Ran here: SIGKILL removed a capture panel (7 hit points before, 0 after). Tap removal and pointer reconnection: **unverified** |
| Post shortcuts, media keys | `CGEvent.post` | Accessibility | Events built here, never posted. **Unverified** |
| Check the app really has the shortcut | Accessibility menu bar attributes | Accessibility | Modifier decoding tested here. Reading a menu: **unverified** |
| Brightness | Brightness key events, stepped, no readout | Accessibility | Event built here, never posted. **Unverified** |

Self test, final build, app switching off: 37 of 37 from the shell (exit code 0) and 37 of 37 launched as its own app with `open`. The one full run with app switching passed 39 of 39; it was made before two small changes (keeping App Nap away from the watchdog, appending to the manual log) and before the mute toggle check was added. In all runs `AXIsProcessTrusted`, listen access and post access were false.

## Recommended architecture

One state machine (idle, held, draining), two interchangeable input sources.

**Fallback and first run (no permission):** Carbon hot key ⌃⌥Space, then the capture panels, then pointer disassociation. This is also the path to test first, since most of it already ran. It can change volume, mute, run a named Shortcut, open a URL and follow the front app. It cannot post keystrokes, media keys or brightness keys, or move windows. The UI should say so plainly.

**Default once Accessibility is granted:** an active event tap on its own thread for Fn/Globe (or Right Option, or ⌃⌥) and for swallowing motion, plus pointer disassociation. Keep ⌃⌥Space registered as a second activation key. Switch the default to the tap only after manual steps 4 and 5 pass. If the panel routes motion well and the tap does not, use the tap only for activation and keep the panel for capture.

Rules for both:

1. Do not freeze the pointer until the first trackpad motion. Fn plus arrows then has no side effects.
2. One finger is mouse movement, two fingers is scrolling. Lock that choice at the first motion and ignore the other until release. No multitouch API is needed.
3. Reconnect the pointer the moment the key is released, then keep swallowing momentum until it ends, a new scroll begins, or a short timeout passes.
4. Force a release after a hard time limit (20 s in the probe), on sleep, on session switch, and if the modifiers are seen to be up.
5. Emergency stop is a Carbon hot key that does not depend on the tap. It is delivered on the main thread, so the watchdog covers a hung main thread.
6. On `tapDisabledByTimeout` or `tapDisabledByUserInput`: cancel the hold, reconnect the pointer, then re-enable. Keep the callback tiny and do audio and Accessibility work elsewhere.
7. Before posting a shortcut: trusted, post access, menu item found and enabled, same front app as at press.

## Things that should change the engine design

* **A clear window lets clicks fall through.** With `ignoresMouseEvents` never set, the panel was hit at 0 of 7 points. Setting it to `false` explicitly gave 7 of 7.
* **Writing volume does not unmute.** 202 writes to a muted device left it muted. Raising volume must unmute on purpose, and the HUD must show mute.
* **`KeyStroke` stores a virtual key code, which is a key position, not a letter.** On a non-ANSI layout it may type something else. Store the character too and resolve the code from the current layout at run time. Menu items bound to arrows or Tab have no command character; match `AXMenuItemCmdVirtualKey`.
* **Tap to click is on for this Mac.** A light accidental tap while holding is a click, which would fire a `confirm` action. Consider requiring a physical press if it can be told apart (not investigated).
* **Synthetic scroll events report "not inverted"** even though natural scrolling is on here. Automated tests cannot check the scroll sign on real hardware.
* **⌃⌥Space is a macOS shortcut** ("Select next source in Input menu"). It is off on this Mac but can be on for people with several input sources. Detect it with `CopySymbolicHotKeys` and offer another combination.
* **⌃ held changes pointer behaviour.** Control-click arrives as a right click (the panel handles both). If the user enabled zoom by modifier-scroll, ⌃ plus two fingers may zoom the screen (unverified).
* **`ActivationKey.controlOption` and `rightOption` need Accessibility** as the model says. If manual step 3 shows that `flagsState` sees held modifiers without permission, polling could make them permission-free. Do not promise it yet.

## Activation

**Fn/Globe.** Watch `flagsChanged` with key code 63 and read `maskSecondaryFn`. Arrow and F keys also carry that flag, so the flag alone is not enough. If any other key goes down while Fn is held, the user is typing a chord: cancel.

**The Globe tradeoff, in plain words.** Globe is the nicest key to hold, but macOS already uses it. The Keyboard setting "Press Globe key to" can change input source, show the emoji picker, start dictation or do nothing. This Mac has never set it (`AppleFnUsageType` is absent), so the system default applies. Trackpad motion is not a key press, so letting go of Globe after a gesture may still run that action. A tap may or may not be able to stop it: the probe can log and drop the key code 179 events that are reported to accompany the action (`--swallow-globe`), but that is an experiment, not a known fix. The reliable answer is to ask the user to set the key to "Do Nothing". They lose their Globe tap shortcut; Swaypad should never change the setting for them. Many external keyboards handle Fn inside the keyboard and never send it to the Mac, so those users need another activation key.

**Carbon hot key.** No permission, and it reports both press and release. It needs a real key, so Fn alone or modifiers alone are not reliable choices. `RegisterEventHotKey` on Fn returned status 0 here, but whether it ever fires is unverified (manual step 3). Release order of ⌃, ⌥ and Space is unverified.

**Posting keystrokes** needs post-event access, which the Accessibility grant provides (`CGPreflightPostEventAccess`). Password fields turn on secure input, which is expected to hide keys from taps (unverified).

## Motion

* **Tap:** returning nil stops the app from receiving the event. It is commonly reported that it does not stop the pointer, so plan to disassociate as well. `--no-freeze` tests this.
* **Disassociation:** Apple says it works "while an application is in the foreground", and Swaypad is a background app. This is the biggest open risk. If it fails, try `CGWarpMouseCursorPosition` back to the anchor on each move (no permission, produces no events, also untested).
* **Panel:** borderless `.nonactivatingPanel` at screen saver level, never made key, one per screen. Full screen Spaces and open menus are unverified.
* **Phases:** `phase` and `momentumPhase` survive conversion to `NSEvent` (synthetic). Apple says momentum events stay with the view that was under the pointer at the flick, which supports keeping the panel up until momentum ends.
* **Sign:** with `isDirectionInvertedFromDevice` true, finger up is `-scrollingDeltaY` and finger right is `+scrollingDeltaX`; false flips both. Derived from the documented inversion, unverified on hardware.

## Volume, measured

Built-in speakers, virtual main volume settable, per-channel scalar not settable (so use the virtual property). Full 0 to 1 to 0 sweep, 202 writes, done while muted so nothing got loud.

| Run | Median | p95 | Max | Distinct values read | Max written minus read |
|---|---|---|---|---|---|
| Shell, first | 275 µs | 387 µs | 1.85 ms | 101 | 0.0000 |
| Own app | 489 µs | 910 µs | 12.7 ms | 101 | 0.0000 |
| Shell, second | 350 µs | 482 µs | 1.31 ms | 101 | 0.0000 |
| Shell, final build | 250 µs | 377 µs | 0.86 ms | 101 | 0.0000 |
| Own app, final build | 554 µs | 739 µs | 2.9 ms | 101 | 0.0000 |

The control is effectively continuous. Because of the 12.7 ms outlier, coalesce to one write per frame and keep it off the event tap thread. Volume (0.375) and mute (on) were restored and read back after every run. Full log of the last run: `~/Library/Caches/Swaypad-build/volume-sweep.csv`. Bluetooth, USB and HDMI outputs were not tested.

## System gestures

The public `CGEventType` list has no gesture types, so neither a public tap nor the panel should be expected to block Mission Control, Spaces, Show Desktop or Apps gestures (unverified). Cancel the hold if the Space or front app changes.

One and two finger motion arrives as ordinary mouse and scroll events, which is why it can be captured. Two exceptions to test: a two finger swipe starting at the **right edge** opens Notification Center (documented, and enabled on this Mac), and pinch, rotate and smart zoom are also two finger gestures. Swipe between pages is driven by scroll events, so capturing scroll should prevent it. Three finger drag is off on this Mac; if on, it produces drag events.

## Rejected options

`MultitouchSupport` (raw finger data), `DisplayServices` (brightness value) and `SkyLight` (background cursor control) are private frameworks. They can break in any update and are not the foundation. I found no public API to read or set built-in display brightness on Apple Silicon.

## Signing and the Accessibility grant

Ran here: two ad-hoc builds with different binaries got designated requirements `cdhash H"4762..."` and `cdhash H"7363..."`. Apple's TN3127 says ad-hoc code's requirement is tied to that specific version, so **expect the grant to be lost on every rebuild**.

For development, in order of preference:

1. Sign with a stable identity (an Apple Development certificate from Xcode with your Apple ID, or a self-signed code signing certificate made in Keychain Access). You have to create it; none exists on this Mac.
2. Meanwhile, `STABLE_DR=1 ./build.sh` signs ad-hoc with the requirement `identifier "app.swaypad.probe"`. Ran here: the requirement stayed the same across two different builds. Whether the grant then survives is unverified. It is weak security (any ad-hoc app claiming that identifier would match), so never ship it.

If a stale entry stops working, remove it in System Settings and add the app again. Never build inside the repo: the exFAT volume's `._` files break `codesign`.

## Rerun

```sh
cd spikes/feasibility
./build.sh
B="$HOME/Library/Caches/Swaypad-build"

# Shell run, gives an exit code, does not switch apps. Mutes sound for about 3 s.
"$B/SwaypadProbe.app/Contents/MacOS/SwaypadProbe" --selftest --no-switch; echo $?

# Full run under the app's own identity. Briefly opens TextEdit and Calculator.
open -g -n -W "$B/SwaypadProbe.app" --args --selftest
grep -E 'FAIL|RESULT' "$B/selftest.log"

# Signing check
codesign -d -r- "$B/SwaypadProbe.app"
```

## Manual script (about 15 minutes)

Setup, once:

```sh
cd spikes/feasibility && STABLE_DR=1 ./build.sh
APP="$HOME/Library/Caches/Swaypad-build/SwaypadProbe.app"
touch ~/Library/Logs/SwaypadProbe.log; tail -f ~/Library/Logs/SwaypadProbe.log   # leave running
```

Quit between steps from the "SP probe" menu bar item. The probe also quits itself after 10 minutes.

1. **No permission.** `open -n "$APP"`. Focus a long TextEdit document with audio playing. Hold ⌃⌥Space and check:
   * two fingers up and down: volume follows, the document does not scroll, up is louder;
   * one finger up and down: volume follows, the pointer does not move;
   * flick, then release at once: the document must not coast;
   * release ⌃⌥ before Space, then Space before ⌃⌥: the log shows a release both times;
   * click, then tap: nothing happens in TextEdit;
   * two fingers from the right edge, three and four finger swipes, pinch: note what still happens;
   * repeat over a full screen app and with a menu open.
2. **Emergency stop.** Hold ⌃⌥Space and press ⌃⌥⌘Esc. The log says `emergency`, the pointer works, further holds do nothing.
3. **What works without permission.** `open -n "$APP" --args --observe 30`. Hold Fn for 3 s, tap Fn, press an arrow, hold ⌃⌥, then ⌃⌥Space. Note which `.fn` and `ctrlOpt` fields turn true and whether `carbon Fn hot key` appears.
4. **Pointer freeze.** `open -n "$APP" --args --freeze-test 6` and move one finger: the pointer must stay, the log must show non-zero deltas and a fixed location. Then `--freeze-test 4 --die`: the pointer must move again after the probe kills itself. If it stays stuck, use the keyboard (Spotlight, Terminal) to run `open -n "$HOME/Library/Caches/Swaypad-build/SwaypadProbe.app" --args --freeze-test 1`, or log out.
5. **With Accessibility.** System Settings, Privacy & Security, Accessibility, add the app. `open -n "$APP"`; the log must say `mode=tap`.
   * Hold Fn and repeat step 1.
   * Release Fn after a gesture: did the emoji picker or input source appear? Repeat with `--args --swallow-globe`. Then, if you choose, set "Press Globe key to" to Do Nothing, repeat, and put it back.
   * `--args --no-freeze`: does the pointer move when the tap alone swallows events?
   * With Calculator in front, hold Fn, two fingers right then release: Scientific. Left: Basic. This tests the menu check and keystroke posting.
   * Fn plus arrows must still move the text cursor.
6. **Persistence.** Run `STABLE_DR=1 ./build.sh` again and relaunch. Is it still `mode=tap`?

Afterwards: quit the probe, remove it from Accessibility, and run `pgrep -l SwaypadProbe` (no output expected).

## Limits of this check

Also untested: `tapDisabledByTimeout` recovery, a second display, external keyboards and mice, secure input. The probe never tries to create a tap, read a menu or post an event while untrusted, so the "tap returns nil" fact comes from the task brief, not from this run. It calls no permission request API unless you pass `--ask`; I could not see the screen to confirm that no system prompt appeared.

## Apple documentation opened

* [CGEvent.tapCreate](https://developer.apple.com/documentation/coregraphics/cgevent/tapcreate(tap:place:options:eventsofinterest:callback:userinfo:))
* [tapDisabledByTimeout](https://developer.apple.com/documentation/coregraphics/cgeventtype/tapdisabledbytimeout)
* [maskSecondaryFn](https://developer.apple.com/documentation/coregraphics/cgeventflags/masksecondaryfn)
* [CGEventSource.flagsState](https://developer.apple.com/documentation/coregraphics/cgeventsource/flagsstate(_:)) and [keyState](https://developer.apple.com/documentation/coregraphics/cgeventsource/keystate(_:key:))
* [addGlobalMonitorForEvents](https://developer.apple.com/documentation/appkit/nsevent/addglobalmonitorforevents(matching:handler:))
* [CGAssociateMouseAndMouseCursorPosition](https://developer.apple.com/documentation/coregraphics/cgassociatemouseandmousecursorposition(_:)) and [CGWarpMouseCursorPosition](https://developer.apple.com/documentation/coregraphics/cgwarpmousecursorposition(_:))
* [nonactivatingPanel](https://developer.apple.com/documentation/appkit/nswindow/stylemask-swift.struct/nonactivatingpanel), [ignoresMouseEvents](https://developer.apple.com/documentation/appkit/nswindow/ignoresmouseevents), [windowNumber(at:)](https://developer.apple.com/documentation/appkit/nswindow/windownumber(at:belowwindowwithwindownumber:))
* [momentumPhase](https://developer.apple.com/documentation/appkit/nsevent/momentumphase), [isDirectionInvertedFromDevice](https://developer.apple.com/documentation/appkit/nsevent/isdirectioninvertedfromdevice)
* [didActivateApplicationNotification](https://developer.apple.com/documentation/appkit/nsworkspace/didactivateapplicationnotification)
* [AXIsProcessTrustedWithOptions](https://developer.apple.com/documentation/applicationservices/1459186-axisprocesstrustedwithoptions)
* [CGPreflightListenEventAccess](https://developer.apple.com/documentation/coregraphics/cgpreflightlisteneventaccess()), [CGPreflightPostEventAccess](https://developer.apple.com/documentation/coregraphics/cgpreflightposteventaccess()), [VirtualMainVolume](https://developer.apple.com/documentation/audiotoolbox/kaudiohardwareservicedeviceproperty_virtualmainvolume) (these three pages have no description; the SDK headers were used)
* [TN3127: Inside code signing: requirements](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements)
* [Keyboard settings on Mac](https://support.apple.com/guide/mac-help/keyboard-settings-kbdm162/mac)
* [Use Multi-Touch gestures on Mac](https://support.apple.com/en-us/102482)

`RegisterEventHotKey`, `CopySymbolicHotKeys` and the `AXMenuItemModifiers` values come from the Xcode 26.3 SDK headers (`CarbonEvents.h`, `AXAttributeConstants.h`).

## Trackpad areas

Added 2026-12-25. Second probe: `spikes/zones/`, a regular app with a window called **Swaypad Test** (`app.swaypad.test`). Five areas: left, right, top and bottom strips 18% deep (corners split on the diagonal) and the centre. The area a finger **lands** in stays selected until it lifts. Only the right strip does something real (system volume).

This section was written before a finger tried it. The answer is in [Real finger test](#real-finger-test-2026-12-25).

### Documented

* `NSTouch.normalizedPosition` and `deviceSize`, delivered to views that set `allowedTouchTypes = .indirect`. Resting fingers are left out unless `wantsRestingTouches` is set.
* Apple's archived [Handling Trackpad Events](https://developer.apple.com/library/archive/documentation/Cocoa/Conceptual/EventOverview/HandlingTouchEvents/HandlingTouchEvents.html): gesture events go to the **active application**, and a touch sequence is attached to the view under the pointer **when its first finger lands**. So a finger already down when a panel appears will not show in it.
* Third party, not Apple: [ris58h/Touch-Tab](https://github.com/ris58h/Touch-Tab) reads touches from a background menu bar app with Accessibility, using a tap on `NSEvent.EventTypeMask.gesture` and `NSEvent(cgEvent:).allTouches()`. See [SwipeManager.swift lines 71 to 108](https://github.com/ris58h/Touch-Tab/blob/0ad92aee497792445e3486f45469b7b16b20e49f/Touch-Tab/SwipeManager.swift#L71-L108) (commit `0ad92ae`, read 2026-12-25). Its tap is an active one at `.cghidEventTap`. Nothing in the public `CGEventType` list names this event type, so a macOS update could break it.

### Ran here (no finger, no Accessibility)

| What | Result |
|---|---|
| Area classification and "stays where it landed" | Passed (synthetic touches) |
| Right strip changes real volume, reads it back, unmutes when raising | Passed (synthetic finger). Volume and mute restored |
| Hot key with the switch on: capture starts, release ends it; emergency stop | Passed (synthetic Carbon events) |
| "Try without a key" starts capture | Passed |
| Watchdog | Hung child ended with status 70 after 1.6 s |
| **(a)** panel, not key | Window under the pointer, app not active, front app unchanged |
| **(b)** same panel made key | It became key and the other app stayed in front. `NSApp.isActive` reads **true** in this state |
| **(c)** activate from the background | macOS allowed it in the undisturbed runs. Handing focus back worked on the first attempt with the Mac idle. Two runs were disturbed by other apps coming to the front |
| Pointer freeze from a background app | The call returns success. In several runs the pointer still moved 4 to 24 pt and the app switched to warp-back; in others it held. The source of that motion was unknown, so **unverified** |
| App launch with `open -g -n` | Process alive, start logged, quit cleanly |

The final build passes 20 of 20 (`--selftest --activation`). The stage checks (a) to (c) passed 24 of 24 on an earlier build. Since then only self test cases, a second touch route for the window and on screen wording changed. They were not rerun because they take keyboard focus.

### Unverified

| Path | Question | Expectation (a guess until a finger tries it) |
|---|---|---|
| Window in front | Do touches and areas show? | Yes |
| (a) non-key panel | Touches to a background app? | No: Apple says the active application gets them |
| (b) key panel, app not in front | Same | Uncertain |
| (c) app active | Same | Yes, but it takes focus from the app being controlled |
| (d1) listen-only tap, (d2) active tap | Same, with Accessibility | Yes, going by Touch-Tab (which uses the active kind) |
| (e) global monitor for gesture events | Same, no permission | No |

Also unverified: whether polling `flagsState` sees held modifiers without permission; whether one and two finger motion gets through while the pointer is frozen; whether a held tap survives a rebuild with the stable requirement; full screen apps and open menus; the live Accessibility grant detection.

If only (d) works, areas need Accessibility. If only (c) works, Swaypad must become the active app during a hold, so shortcuts have to be sent after handing focus back.

### Why the hot key may not have arrived

First probe, second attempt: registration returned 0 and the log holds **no activation** for the whole run (04:10:53 to 04:13:17). Checked afterwards:

| Suspect | Evidence | Reading |
|---|---|---|
| Input source shortcut ⌃⌥Space | `CopySymbolicHotKeys`: disabled | Not it |
| Another app registered it | An exclusive registration of ⌃⌥Space succeeded; the same test on ⌥Space failed with -9878, so it does detect claims | No Carbon claim when checked |
| Secure input | Off | Not it when checked |
| An app filtering keys | `CGGetEventTapList`: A dictation app had enabled, non listen-only keyboard taps | Able to swallow keys. No evidence that it does for ⌃⌥Space |
| Nothing was pressed | The probe had no window, only a menu bar item that a notch can hide, and a clear panel | Cannot be ruled out |

The log cannot tell the last two apart. The new window shows each key as it arrives (from its own events, from polling and from the hot key), warns when a key goes down with ⌃⌥ held but the hot key stays silent, and offers ⌃⌥, Right Option, Globe or no key at all.

**Fn/Globe may be taken.** Dictation apps commonly use Fn as their hold-to-talk key, and Swaypad would start both. That is one reason ⌃⌥Space is the default.

### Run it

```sh
cd spikes/zones && ./build.sh
open -n "$HOME/Library/Caches/Swaypad-build/Swaypad Test.app"
tail -f ~/Library/Logs/SwaypadTest.log
```

On screen steps tick themselves. For the background question: switch on "Test over other apps", click another app, hold ⌃⌥Space (or use "Try without a key"), then lift and slide several times for about 10 seconds. The log ends each hold with one `result path …` line per route. Then grant Accessibility with the button and repeat, which adds (d1) and (d2). Emergency stop: ⌃⌥⌘Esc. A hold is cut off after 20 s.

## Real finger test, 2026-12-25

A person clicked Start on the test card in `spikes/zones/` and slid one finger, with another app in front and **no Accessibility**. From `~/Library/Logs/SwaypadTest.log`, a 15 s hold:

| Path | Result |
|---|---|
| (a) non-key panel | 0 events. Does not work |
| (b) key panel, app not in front | 0 events. Does not work |
| (c) app activated, key clear panel, view accepting indirect touches | **1,032 touch events** with exact positions; volume followed the finger. Works |
| (d1), (d2) gesture event taps | Not available without Accessibility. **Still unproven** |
| (e) global gesture monitor | 0 events. Does not work |

The pointer moved although disassociated and the probe fell back to warping it back. The person only did the slide: **no held key step is confirmed**.

### What the app does with this

`app/Sources/SwaypadCore/Input/` implements (c): remember the front app, show the panel, activate, read one finger, hand focus back, and only then type anything. Shortcuts stepped during a hold are queued and pressed after release. With Accessibility it tries (d2) first and drops to (c), for good on that macOS version, if the trackpad moves and no finger position arrives. That tap path has never run.

Found while building it, on this Mac, no finger (`Swaypad --check`, hot key events built in-process):

* Activating took focus in 0.02 to 0.30 s, and the app that had been in front had it again 0.03 to 0.04 s after the hold ended. Both on release and on emergency stop. The final build passed all 18 checks.
* `orderBack` and `order(.below, relativeTo:)` from an app that is not active do **not** put its window behind another app's window. A window one level below normal does stay behind, so Swaypad lowers its own window while it borrows focus and raises it when you next click or open it.
* `frontmostApplication` can be nil while an accessory app is the active one.

### The finished app, later the same day

⌃⌥Space went nowhere in two hands-on tries, although the app answered a system-wide simulated press of the same keys. Three keys at once is a poor thing to hold, so the default changed. A small probe with **no permission** then showed that macOS does report held modifiers to a background app, both through a global `flagsChanged` monitor and by polling `flagsState`, and that right Option can be told from left. The belief above that single keys need Accessibility was wrong.

With right Option as the default, a person held the key and slid a finger in the packaged Alpha 1 app, with another app in front and no Accessibility: focus after 0.03 s, 702 touch readings, volume from 0 to 78, focus returned 0.02 s after the end. The hold ended at the 20 s limit instead of on release.

Not verified: the other edges by hand, the polling safety net, how steady the pointer stays, full screen Spaces, a second display, posting queued shortcuts, and every part that needs Accessibility.

## Alpha 2 engine, 2026-12-25

Same Mac. "Real" means it ran against the real tool or macOS. "Stand-in" means a test supplied the other side. "Not run" means nobody has seen it work.

| Feature | Real | Stand-in or not run |
|---|---|---|
| Quiet restart after the window was used | 2 of 2 runs of the built app: 38.0 to 9.3 MB and 37.6 to 9.5 MB, one process left | Not run: whether the Accessibility grant and the menu bar item's place carry over |
| Guide on ⌃⌥Space | Building it from cold took 49 to 289 ms in a release build | Building now starts when ⌃⌥ go down. Not run with real keys. 50 ms is not guaranteed |
| Hook payloads | One throwaway Claude Code 2.1.358 session, temporary hooks, cheapest model | Every other tool: shapes taken from their documentation |
| Hook installers, OpenCode plugin | Temporary folders only. Nothing was installed on this Mac | No installed hook has been run by Grok, Antigravity, Copilot, Droid, Kiro, OpenCode or Codex |
| Jump to the exact tab | Finding a process's terminal. The Terminal script compiles | No Apple event was sent. iTerm2 and tmux are not installed here |
| Prompt sending | The new session script, run in zsh with a hostile message. Passing text on standard input | No send to Claude Code, Codex, T3 Code, Grok, Copilot or Droid was run. Whether `codex queue` reaches an open window is unknown |
| Changed files | Real git repositories in temporary folders | Opening a file in an editor |
| Menu commands | Read and pressed in a throwaway app; a disabled one and one in a background app were refused. Finder: 160 commands in 0.2 s | Other apps |
| Codex limits | `codex app-server`, 0.65 to 0.73 s, windows "5 hours" and "week" | |
| Antigravity limits | `agy usage --json`, 2.3 to 3 s. It writes its own log and cache | |
| Keep awake | The assertion appeared in `pmset -g assertions` and went away | Whether it holds off sleep for long |
| Microphone | State read | Never toggled |
| `swaypad` tool | The built binary, with a temporary home folder | |

### Claude Code hook fields

Field names seen, values not recorded:

| Event | Fields |
|---|---|
| `SessionStart` | `cwd`, `hook_event_name`, `session_id`, `source`, `transcript_path` |
| `UserPromptSubmit` | `cwd`, `hook_event_name`, `permission_mode`, `prompt`, `prompt_id`, `session_id`, `transcript_path` |
| `PostToolUse` | `context_window`, `cwd`, `duration_ms`, `effort`, `hook_event_name`, `model`, `permission_mode`, `prompt_id`, `session_id`, `tool_input`, `tool_name`, `tool_response`, `tool_use_id`, `transcript_path` |
| `Stop` | `background_tasks`, `context_window`, `cwd`, `effort`, `hook_event_name`, `last_assistant_message`, `model`, `permission_mode`, `prompt_id`, `session_crons`, `session_id`, `stop_hook_active`, `transcript_path` |
| `SessionEnd` | `cwd`, `hook_event_name`, `prompt_id`, `reason`, `session_id`, `transcript_path` |

Swaypad wrote down only the agent, time, folder, event, session id and tool name. No prompt, reply or tool input. `PermissionRequest` and `Notification` did not fire in this run.

### Left out, and why

* **Claude Code usage limits.** Claude Code gives them only to its status line, which holds one command. Wrapping it would mean rewriting that setting and running your command through a shell, and it only runs in an interactive session, so it could not be checked here.
* **Sending into an open terminal.** No tool documents it. A session open in a terminal is blocked with that reason.
* **One window or tab in Ghostty, VS Code and other terminals.** The app comes to the front and Swaypad says that is all it can do.

### Limits

* Menu items that hold your own content (history, bookmarks, recent files, window names) are skipped by their English titles. In other languages some may be listed. Nothing listed is stored.
* Figma's undo and redo are the standard ⌘Z and ⇧⌘Z, not checked against Figma's documentation.
* Listing changed files runs git in the session's folder, which can run filters that the repository's own settings name. **Open changes** already did this.
* Tools installed somewhere unusual, such as under a Node version manager, may show as not installed.

Idle memory with the window never opened, by `app/measure.sh`: 8.8 to 9.4 MB before this work, 9.2 to 9.7 MB after.

## Alpha 4, 2026-12-25

Same Mac. 227 tests, all passing (181 before). The universal build is signed ad hoc and passes `codesign --verify --strict --deep`. The new screens were looked at as `Swaypad --render` images. **Nothing in this section has been tried by hand: no finger, no key held, no keystroke or snippet sent to a real app.**

| Feature | Covered by tests, with stand-ins | Never run for real |
|---|---|---|
| Ring picking | The eight directions, dead zone, hysteresis at the borders, empty slots, one tick per change, cancel, click for risky actions | How the distances feel on a trackpad; the haptic tick |
| Ring as a layer | Command before or after movement, back to the layout or agent layer, running on Command release, emergency stop, borrowed focus | Command on a real keyboard: its right-hand flag, polling, the event tap, a click with Command held, ⌃⌥Space with Command added (whether macOS reports the hot key as released) |
| Writing layout | Character and line steps in one slide, no zig-zag on a diagonal, edges | Caret movement in any of the eight editors; whether the detents suit a finger |
| Held right Option | Made arrow and shortcut events carry only their own modifiers, from a private event source | Whether an app still sees Option while the real key is down, on either capture path |
| Caret steps without the event tap | Queued until the key is released, like other shortcuts | So without Accessibility's event tap the caret moves only after release |
| Snippets | Limits and refused characters, pieces that don't split characters, secure input, front app change, stop, records hold only the count | Typing into any app. Whether a line break inserts a line or sends the message, and whether a tab moves focus, differs by app and is unknown. Real secure input was not switched on |
| Open an app | A missing app is named; a present one is passed to the opener | `NSWorkspace` opening anything |
| `.swaypad` files | Refusals (size, version, unknown action, hidden characters), commands listed first, nothing saved before Accept, round trip | Finder double-click, dropping on the window or app icon, the file's icon, the save panel. The app was not registered with Launch Services |
| Old settings files | Load with the shipped ring; a damaged ring costs only the ring | A real Alpha 3 file from a person's Mac |
| New editor screens | Rendered: ring editor, Writing editor, review of a file | Clicking any of them; VoiceOver; Reduce Motion and Reduce Transparency switched on |

Limits:

* Swaypad cannot tell whether the app in front is showing an agent's permission prompt. A snippet or shortcut of your own goes to whatever has the keyboard, so one that types `y` or `1` could answer it. Nothing built in does.
* Idle memory was not measured again (`app/measure.sh` runs the app).
* A settings file that uses `openApp` or `text` is read as damaged by Alpha 3, which keeps a copy of it.

