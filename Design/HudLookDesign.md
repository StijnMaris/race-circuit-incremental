# HUD and Menu Look Design (race control, pixel art)

Status: decided 2026-12-29
Build plan: [HudLookExecutionPlan.md](HudLookExecutionPlan.md)
Mockup: [Mockups/ui/hud.html](Mockups/ui/hud.html). Where this text and the mockup differ on looks, the mockup wins.
Art: `Content/Art/game ui kit 4.jpeg`; cut pieces in `Mockups/ui/kit4/`.
Related: [GarageLookDesign.md](GarageLookDesign.md) (the garage keeps its own look)

## Problem

The race screen and menus are plain dark boxes with small text. They should look like a present-day race circuit and belong to someone who owns it, not like a workshop or a sci-fi machine.

## Proposal

One UI kit for the race screen and every menu: charcoal panels with a thin light border, a label tab, a small red and white kerb stripe, and red main buttons. The track and background do not change.

## Player experience

- Moment-to-moment: watch the track; read money at the top; hold to boost and watch the gauge fill; click the pit building to upgrade.
- Visible cue: every panel and button is from the same kit, so anything red is the main thing to press.

## Core loop impact

None. Earn, spend and grow work as before.

## Race screen

| Part | Where | Shows |
|---|---|---|
| Money bar | Top left | `$` tab, earnings, income per minute, kart count |
| Menu button | Top right | Three-line symbol |
| Kart panel | Right side, only while following a kart | See below |
| Boost gauge | Bottom centre | "BOOST X1.40" in the tab, segments fill with the boost |
| Pit building | On the track | Outline and "GARAGE" sign on hover; opens the garage |

There is no Garage button: the pit buildings already do that.

### Kart panel

| Area | Content |
|---|---|
| Tab | Kart class name |
| Top field | Laps |
| Large box | Speed |
| Three fields | Fuel, tyres (red when 25% or lower), weight |
| Seven rows | Corners, throttle, late braking, slipstream, consistency, aggression, form |

## Menus

All use the same window with the title in its tab, over a darkened race screen.

| Screen | Content |
|---|---|
| Main menu | Red Play; dark Change save, Settings, Credits, Quit |
| Saves | Three slots with money, karts, date; red Play; Copy and Delete |
| Settings | Display, window size, VSync, three volume block rows, Reset, red Done |
| Credits | Names, engine, red Done |

## Decisions

- Decided: kit 4 for everything, one kit only.
- Decided: modern circuit look. No bolts, vents, glow, wood or blueprints.
- Decided: no Garage button.
- Decided: track, background and garage screen stay as they are.
- Decided: Silkscreen stays as the font.

## Alternatives considered

- Garage art on the race screen: rejected, it reads as a workshop, not a track owner.
- Kit 1 (bolted metal): rejected, too futuristic.
- Code-drawn colour themes: rejected, looked flat.
- Scenery and in-world signs: parked; this pass is UI only.

## Numbers / tuning

Mockup sizes at 1920 x 1080.

| Name | Value | What would move it |
|---|---|---|
| Screen edge margin | 24 px | Panels feel cramped |
| Money bar | 920 x 139 | It covers track at smaller window sizes |
| Kart panel | 369 x 648 | It hides too much of the track |
| Boost gauge | 517 x 163 | It covers the bottom loop |
| Menu window | 760 x 816 | Rows do not fit |
| Money text | 42 px | Unreadable at 1280 x 720 |

## Non-goals

- No change to prices, income, boost or race behaviour.
- No new HUD information.
- No scenery.

## Things the mockup does not show (decided 2026-12-29)

- Laps total on the top bar: dropped; the kart panel shows laps.
- Track view button: dark button under the menu button.
- Kart panel: speed records and tyre care are dropped, they do not fit.
- Hint line and "Following: ... Esc to exit": small dark box bottom left.
- Delete-save and overwrite confirmations: small window, red confirm.
- The HUD button opens the main menu, not Settings.

The mockup's "Kart info" button is a stand-in: in the game, following a kart opens the panel.

## Unchanged

Pass and pay popups, money flash, pit tap ring, pit service bars, dev panel.

## How we'll know it works

- Money, income and boost are readable in a 1280 x 720 screenshot.
- No panel covers the pit building or the start line.
- Every screen can be left and entered with the mouse and Esc, as today.

## Risks

- The kit pictures are JPEG with a magenta background, so edges may show a pink fringe. Clean them when cutting for the game.
- Stretched pieces can blur the pixel art; use nine-slice with fixed borders.
