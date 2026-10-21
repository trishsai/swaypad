# Design

Swaypad should feel like an instrument that comes out while you hold a key and goes away when you let go. Everything follows from that.

## The idea

**Light follows your finger.** The guide is one dark slab with the proportions of the trackpad. A soft glow sits under your finger and the control you are on gets brighter, so you can see where you are before you read a word. The laptop on the website draws the same guide.

## The mark

A trackpad split in two by the path of a slide. The left half is lilac and the right half is coral. Files: [site/img/mark.svg](../site/img/mark.svg) and [Mark.swift](../app/Sources/Swaypad/Mark.swift). Keep half its height clear around it. Don't recolour, tilt or outline it.

## Colour

| Name | Value | Job |
|---|---|---|
| Dusk | `#4A2C8C`, with folds from `#8D68EE` to `#E9DDFF` and peach at the warm end | The website's background |
| Night | `#14031F` | The app's windows in dark mode. In light mode they are lilac paper, `#F4F0FA` |
| Plum | `#260435`, `#4B0B6B` | The guide, the keys you press on the website, and its bar |
| Orchid | `#A950B7`, `#C169CE` | Light: the glow under a finger, the folds in the background |
| Lilac | `#C7ADFA` | The main button, icons and the one thing that is live |
| Coral | `#FF8A80` | Half of the mark, and a session that needs you |

Lilac carries dark text, never white. Coral means "look here" in the app, so it isn't used for decoration there. The app's values are in [Theme.swift](../app/Sources/Swaypad/Theme.swift).

## Type

The app uses the system font. The website uses [Funnel Display](https://github.com/Dicotype/Funnel) for headlines and Funnel Sans for the rest (SIL Open Font License), cut down to the characters it needs. Numbers that change use tabular figures.

## Motion

- While a finger is down, what it controls follows it without delay. Things only overshoot after a release, when the finger gave them momentum.
- The guide appears in about a tenth of a second and leaves at once, unless there is a result to read.
- With Reduce Motion on, labels change without movement. The website swaps scenes instead of flying between them.

## The website

The page is one scene that never cuts. It is drawn live with three.js, from a laptop and its insides modelled in Blender ([laptop.py](../model/laptop.py), [inside.py](../model/inside.py)).

- **The opening is made of squares.** A star falls through an evening sky, bursts, and leaves the logo on its dark tile. The tile lies down, spreads into the lid of a MacBook, and the MacBook opens into the first scene. The logo is one object the whole way, so nothing is swapped in view. It is all broken into an ordered grid of small squares, which stay in the page's background afterwards. Scrolling, clicking or typing hurries it, and with Reduce Motion it is skipped.
- **Light behind, dark in front.** The background is soft purple. The laptop, the guide, the bar and the buttons are dark, with a lit upper edge and a real press, so they read as objects.
- **Words are built the same way.** Headlines and the wordmark fill in from the same grid ([squares.png](../site/img/squares.png)), and break up when a scene leaves.
- **Every scene is inside another one.** The camera goes into a key, a window, the trackpad or a memory chip, and the next scene is already there. Other times it backs out and the scene turns out to be a picture on a screen.
- **Scrolling drives it.** If you stop halfway through a change, it finishes on the nearer side.
- **The layouts are the app's own.** The site reads [profiles.json](../site/data/profiles.json), which the app exports.
- **Drawings are called drawings.** The laptop, its insides and the apps on its screen are made up for the page, and the page says so.
- **The sky covers the loading.** A small script draws the night sky on a thread of its own as soon as the page opens, and everything else loads behind it. The star only leaves once the laptop is ready to be built, and the 3D scene takes over on the same clock. On a slow connection the words come first and the opening is skipped.
- **The picture is fitted, not cropped.** For each scene the page measures where the words end and scales the laptop into the room that is left ([main.js](../site/js/main.js), `beside` and `below`). Sharpness follows the device: it goes up while frames are on time, and down only if that helps ([pace.js](../site/js/pace.js)).
- Without WebGL 2 or JavaScript, the same words come with still pictures.

## Behaviour that is part of the design

- The guide says what will happen before it happens.
- Where the finger lands decides the control. It does not change until the finger lifts.
- Sliding back undoes a step or cancels an action that has not run.
- Every gesture that does not run has a reason in plain words.

## How it was made

The interface was drawn with the Critly, Apple design and frontend design guidance as review checklists. No layout, artwork or component comes from them.
