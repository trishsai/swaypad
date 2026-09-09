# Design

Swaypad should feel like an instrument that comes out while you hold a key and goes away when you let go. Everything follows from that.

## The idea

**The slab sways towards your finger.** The guide is one dark shape with the proportions of the trackpad. It bulges a little in the direction you push and settles when you stop, so the direction is readable before the words are. The website's demo is a port of the same drawing.

## The mark

A slab that is already leaning up, with one lit point. It is the guide in the middle of a gesture. Files: [site/img/mark.svg](../site/img/mark.svg), and `Mark` in [SwellShape.swift](../app/Sources/Swaypad/SwellShape.swift). Keep clear space of one dot around it. Don't recolour the dot, tilt the mark or put it on a busy picture.

## Colour

| Name | Value | Job |
|---|---|---|
| Stone | `#DFE2E7` | The page and the app's windows |
| Paper | `#ECEEF2` | A raised band on the page |
| Ink | `#211E4E` | The guide, text, the main button |
| Ink, raised | `#322E6B` | Areas inside the guide |
| Lamp | `#F4BE6A` | The one live thing: a level, an armed action |

Lamp is a fill and never text on stone, where it would be too faint to read. If two things are lamp at once, one of them is wrong. The app also has a dark theme, in [Theme.swift](../app/Sources/Swaypad/Theme.swift). The guide stays ink in both.

## Type

The app uses the system font. The website uses [Geologica](https://fonts.google.com/specimen/Geologica) (SIL Open Font License), whose slant axis lets the headline lean with the demo. Numbers that change use tabular figures.

## Motion

- While a finger is down, the shape follows it with a tight, critically damped spring. It only overshoots after a release, when the finger gave it momentum.
- The guide appears in about a tenth of a second and leaves at once, unless there is a result to read.
- With Reduce Motion on, the shape stays still and labels change without movement.

## Behaviour that is part of the design

- The guide says what will happen before it happens.
- Where the finger lands decides the control. It does not change until the finger lifts.
- Sliding back undoes a step or cancels an action that has not run.
- Every gesture that does not run has a reason in plain words.

## How it was made

The interface was drawn with the Critly, Apple design and frontend design guidance as review checklists. No layout, artwork or component comes from them.
