# Garage Look Design (pinned blueprints, pixel art)

Status: shipped 2026-12-28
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
- Visible cue: buying makes the card jump, fills a level mark, and turns the mystery cards above it into blueprints.

## Core loop impact

Same earn, spend, grow loop. The spend step gets easier to read.

## The screen

| Part | Look |
|---|---|
| Wall | Darkened pegboard with a warm light in the middle; moves and zooms with the tree |
| Top bar | Wooden plank, yellow money plate, income per second, cream buttons |
| Card | Name on up to two lines, icon, level marks, one band at the bottom with the price or state |
| Clipboard | Name, large icon, level marks, short description, what it does, what it is good with, a status line, buy button. No income increase (see Upgrade text) |

The wall holds upgrades only. Loose garage props were tried and removed: they looked clickable.

## Card states

Each state differs in words and picture as well as colour. Nothing blinks.

| State | Card | Band | Pin |
|---|---|---|---|
| Can buy | Green frame | Green, "+ BUY $90" | Green |
| Can't afford | Blue, duller icon | Dark, price, red fill showing how close you are | Red |
| Maxed | Brown kraft paper, close to the wall's colour | Dark brown, "✓ MAX" | Dark brown |
| Unknown (not reachable yet) | Grey, `???` as the name, question mark instead of the icon | "UNKNOWN" | Grey |
| Too far away | Not shown | | |

Unknown cards are a mystery on purpose: the player sees that something comes next, but not what. There is no padlock or "LOCKED" state.

The **+** and **✓** are there so that nobody has to rely on colour, for example players who mix up green, red and brown.

Maxed cards must be easy to tell apart but never draw the eye: the player is done with them. Their filled level marks stay yellow (the mockup's dark marks looked the same as empty ones).

Zoomed out below 45%, names and prices are too small to read, so each card shows one large symbol: **+** can buy, **✓** maxed, **?** unknown. Cards you can't afford keep their icon.

Every pin shows the state of its own card. Selecting a card does not change its pin.

The selected card gets cyan corner brackets, the same colour as its path. The game's current rules for which upgrades are unknown or hidden stay.

## Rope

- Drawn above the cards and below the pins, from the lower card's pin to a small ring under the upper card. It must not cover a name or price on the cards it joins.
- Nearly straight, twisted pixel rope with a dark outline and a shadow.
- The colour follows the card the rope leads to:

| Rope | Leads to | Colours (edge, light, dark) |
|---|---|---|
| Green | An upgrade you can buy now | `#04230a #5cf06e #1f9a35` |
| Red | One you can't afford yet | `#2b0705 #f0503a #b3231a` |
| Dark brown | A maxed one | `#1c0f07 #7d5030 #5c3820` |
| Grey dashes | An unknown one | `#17120f #8b929b #6a7078` |
| Cyan, with a core twice as thick | The path from the selected card back to the first upgrade; wins over the other colours | `#04222b #4df3ff #12a9c9` |

- Ropes turn from red to green while money comes in, so measure the speed with all 83 upgrades.
- Two upgrades (Multi-Service Bay and Pro Coaching) need two others first. They get a rope from each, and both paths turn cyan.

## Upgrade text

The clipboard says what an upgrade does, never how much income it adds. A "+$12/min" line turns the tree into a hunt for the biggest number. It is also unfair: only cars and lap pay upgrades can show one, so speed, pit and driver upgrades look worthless.

1. **Description:** one short sentence about what happens at the track.
2. **Each level** (or **Effect** with a single level, **You have** when maxed): the plain rule, such as "+10% lap pay".
3. **Good with:** a hint about what makes it stronger. Never a number and never "best choice".

| Upgrade type | What it does | Good with |
|---|---|---|
| Lap pay (Sponsor Stickers, TV Deal) | "+10% lap pay" | More cars, faster laps |
| Overtake pay (Overtake Bonus, Highlight Reel) | "+$1 per overtake" | A full track |
| Pit pay (Pit Shop, Fuel Deal, Tyre Deal) | "Pit stops pay 3% of the lap pay since the last stop" | Lap pay upgrades |
| Perfect Stop | "+$5 per perfect stop" | Quick fingers |
| Car kits | "+X% top speed" | Owning more of that car |

Car purchases show the car's stats compared with the previous car, and "Track is full" when it applies. The total income stays in the top bar, so players see the result after buying.

## Information the mockup leaves out

- Class colour: a thin stripe under the card name.
- Track tag, for example "KART 4/8": a small paper label on the card's side edge, clear of the pin, ring and band.
- Car purchase cards keep the car's own picture.
- For an unknown card, the clipboard shows `???` and the status line says "Buy X to reveal". If X is unknown too, it says "Not discovered yet" and gives nothing away. With two requirements, it names those still missing.
- Zoom to Next, Reset View and Close stay in the top bar. The mockup's test buttons do not go into the game.

## Decisions

- Decided: pinned blueprints on a pegboard, in pixel art, using the user's own art.
- Decided: rope above the cards, one pin per card, no loose props.
- Decided: states as in the table above; the user asked for them to be clear at a glance.
- Decided: Silkscreen stays as the font. It is already in the game and fits the pixel art.
- Decided: only the garage changes first. The HUD and menus follow once it is judged in play.
- Decided: the long upgrade list leaves the side panel.
- Decided 2026-12-28: no income increase on upgrades; better descriptions instead.
- Decided 2026-12-28: maxed cards are brown and say MAX.
- Decided 2026-12-28: question marks instead of padlocks, to keep what comes next a mystery.
- Decided 2026-12-28: ropes to upgrades you can buy are green; the selected path is cyan; pins match their card's state, not the path.

## Alternatives considered

- TV broadcast look: rejected, still read as a plain menu.
- Smooth blueprint style (6E): replaced by pixel art at the user's request.
- Art drawn in code: rejected, looked low quality.
- Thin red string behind the cards: rejected, hard to follow and partly hidden.
- Right-angle cream rope: rejected by the user.
- Yellow selected path: replaced, yellow already means money and levels.
- White selected path: rejected by the user, too close to the grey ropes. Darkening the grey ropes did not solve it.
- Pink selected path: not chosen.
- Gold maxed cards: rejected, they drew more attention than the cards you can buy.
- Blue maxed cards with a cream band: rejected by the user, too much like a normal card.
- Cyan pins on the selected path: rejected by the user, a pin should match its card.
- Padlock on locked cards: replaced by the question mark.
- "Best buy" badge: left out. The green cards already answer "what can I buy?".

## Art

- The originals are the `.jpeg` files in `Content/Art/`; they are never edited.
- `Content/Art/Garage/` holds the game's pictures, taken from the larger, cleaner cut in `Design/Mockups/art_hd/` plus the icons cut from `icon set 2.jpeg`.
- Made from the user's art by recolouring: `cards/card_done.png` (brown, from the grey card), and `parts/pin_green.png` and `parts/pin_brown.png` (from the red pin). They exist only in `art_hd` and must still be copied to `Content/Art/Garage/`.
- Icons (2027-01-01): every upgrade that is not a car has its own picture; `Tests/car_parts_test.gd` fails if two share one. Icons not cut from the sheets come from the scripts in `Tools/PixelArt/`: each part is a small 3D model, lit from the top left and turned into 48x48 pixels (shown at exactly 2x, details thinner than one pixel turn into specks), because flat drawings had no depth next to the sheet icons. `solid.py` holds the colours, light and outlines for all of them. Rebuild from that folder with `python build.py <output folder>`, then copy the PNGs to `Content/Art/Garage/icons/`. The game icon (`icon.png`) comes from `python game_icon.py <output folder>`.
- No longer used: the gold card, gold pin, rosette and padlock.
- Examples from 12 other games: [Mockups/upgrade_tree_examples.png](Mockups/upgrade_tree_examples.png).
- The sheets cover all 41 current upgrade icon names. There is no TV picture; the mockup uses an eye for TV Deal.

## Numbers / tuning

Starting values from the mockup, designed at 1920 x 1080. They belong in the UI theme or scene, not spread through scripts.

| Name | Starting value | What would move it |
|---|---|---|
| Card size | 216 x 244 (today 176 x 176) | Names do not fit, or cards crowd each other |
| Tree spacing | 260 across, 350 up, as today | Ropes are hard to follow |
| Clipboard size | 560 x 960 (today's panel is 496 wide) | The wall feels cramped |
| Card name / band text | 22 px / 25 px | Unreadable at the default zoom |
| Zoom level where big symbols take over | 45% | Names are unreadable before the symbols appear |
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
- On the full tree, any selected card's cyan path can be followed back to the start.
- Panning the full tree is as smooth as before: measure frame time before and after.

## Risks

- The mockup has 10 cards; the real tree has 83. Measured 2026-12-28 with the 216 x 244 cards: no cards overlap, no ropes cross, and none pass over another card.
- Pixel art shimmers at in-between zoom levels. Check while zooming; fixed zoom steps are the fallback.
- The garage will look unlike the rest of the game until the other screens follow.
