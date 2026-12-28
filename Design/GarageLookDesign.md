# Garage Look Design (pinned blueprints, pixel art)

Status: decided
Build plan: [GarageLookExecutionPlan.md](GarageLookExecutionPlan.md)
Vision doc: [GameVision.md](GameVision.md)
Playable mockup: [Mockups/play.html](Mockups/play.html). Where this text and the mockup differ, the mockup shows the intended look.
Art prompts: [GarageArtPrompts.md](GarageArtPrompts.md)

## Problem

The garage (upgrade screen) feels low quality: flat dark boxes, tiny text, a long list in the side panel, and nothing that says which upgrade to look at. The player should feel they are planning their track on a garage wall, and see at a glance what they can buy.

## Proposal

The upgrade tree hangs on a wooden pegboard. Every upgrade is a blueprint held by one pin, and rope joins it to the upgrades it unlocks. The picked blueprint is shown on a clipboard on the right. Prices, effects and unlock order stay as they are.

## Player experience

- Moment-to-moment: look for green cards, pick one, read the clipboard, buy.
- Session shape: the wall starts nearly empty and grows upwards.
- Visible cue: buying makes the card jump, fills a level mark, and turns grey cards above it into blueprints.

## Core loop impact

Same earn, spend, grow loop. The spend step gets easier to read.

## The screen

| Part | Look |
|---|---|
| Wall | Darkened pegboard with a warm light in the middle; moves and zooms with the tree |
| Top bar | Wooden plank, yellow money plate, income per second, cream buttons |
| Card | Name on up to two lines, icon, level marks, one band at the bottom with the price or state |
| Clipboard | Name, large icon, level marks, one-line description, income before and after where it applies, a status line, buy button |

The wall holds upgrades only. Loose garage props were tried and removed: they looked clickable.

## Card states

Each state differs in words and picture as well as colour. Nothing blinks.

| State | Card | Band | Pin |
|---|---|---|---|
| Can buy | Green frame | Green, "BUY $90" | Red |
| Can't afford | Blue, duller icon | Dark, price, red fill showing how close you are | Red |
| Maxed | Gold frame, rosette | Gold, "MAXED" | Gold |
| Locked | Grey, padlock instead of the icon | "LOCKED" | Grey |
| Unknown | Grey, `???` and a question mark | "UNKNOWN" | Grey |
| Too far away | Not shown | | |

The selected card gets white corner brackets. The game's current rules for which upgrades are locked, unknown or hidden stay.

## Rope

- Drawn above the cards and below the pins, from the lower card's pin to a small ring under the upper card. It must not cover a name or price on the cards it joins.
- Nearly straight, twisted pixel rope with a dark outline and a shadow.
- Red when the upgrade is open, grey dashes when it is locked, yellow for the selected card's path back to the first upgrade.
- Two upgrades (Multi-Service Bay and Pro Coaching) need two others first. They get a rope from each, and both paths turn yellow.

## Information the mockup leaves out

- Class colour: a thin stripe under the card name.
- Track tag, for example "KART 4/8": a small paper label on the card's side edge, clear of the pin, ring and band.
- Car purchase cards keep the car's own picture.
- "Requires X" appears in the clipboard's status line only while the card is locked. With two requirements, it names those still missing.
- Zoom to Next, Reset View and Close stay in the top bar. The mockup's test buttons do not go into the game.

## Decisions

- Decided: pinned blueprints on a pegboard, in pixel art, using the user's own art.
- Decided: rope above the cards, one pin per card, no loose props.
- Decided: states as in the table above; the user asked for them to be clear at a glance.
- Decided: Silkscreen stays as the font. It is already in the game and fits the pixel art.
- Decided: only the garage changes first. The HUD and menus follow once it is judged in play.
- Decided: the long upgrade list leaves the side panel.

## Alternatives considered

- TV broadcast look: rejected, still read as a plain menu.
- Smooth blueprint style (6E): replaced by pixel art at the user's request.
- Art drawn in code: rejected, looked low quality.
- Thin red string behind the cards: rejected, hard to follow and partly hidden.
- Right-angle cream rope: rejected by the user.
- "Best buy" badge: left out. The green cards already answer "what can I buy?".

## Art

- The originals are the `.jpeg` files in `Content/Art/`; they are never edited.
- `Content/Art/Garage/` holds a first, smaller cut. The mockup uses a larger, cleaner cut in `Design/Mockups/art_hd/`, and the game should use that one.
- The sheets cover all 41 current upgrade icon names. There is no TV picture; the mockup uses an eye for TV Deal.

## Numbers / tuning

Starting values from the mockup, designed at 1920 x 1080. They belong in the UI theme or scene, not spread through scripts.

| Name | Starting value | What would move it |
|---|---|---|
| Card size | 216 x 244 (today 176 x 176) | Names do not fit, or cards crowd each other |
| Tree spacing | 260 across, 350 up, as today | Ropes are hard to follow |
| Clipboard size | 560 x 960 (today's panel is 496 wide) | The wall feels cramped |
| Card name / band text | 22 px / 25 px | Unreadable at the default zoom |
| Wall darkening | 50% | Cards do not stand out |

## Non-goals

- No change to prices, income or unlock order.
- No redesign of the race view, HUD or main menu yet.

## Open questions

- Should the HUD and menus follow this style?
- Do the car pictures look right on blueprint paper?
- Is an eye good enough for TV Deal, or should a TV icon be made?

## How we'll know it works

- With some money, the player can name every card they can buy from one screenshot, without clicking.
- Names and prices are readable in a 1920 x 1080 screenshot at the default zoom.
- On the full tree, any selected card's yellow path can be followed back to the start.
- Panning the full tree is as smooth as before: measure frame time before and after.

## Risks

- The mockup has 10 cards; the real tree has 83. Measured 2026-12-28 with today's smaller cards: no ropes cross, and none pass over another card. Measure again with the larger cards before finishing the rest.
- Pixel art shimmers at in-between zoom levels. Check while zooming; fixed zoom steps are the fallback.
- The garage will look unlike the rest of the game until the other screens follow.
