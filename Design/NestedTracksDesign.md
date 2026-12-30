# Nested Tracks Design

Status: three levels built (2026-12-25): kart track inside club track inside Mugello (GP track). Nordschleife not built. Items under "Open questions" are not decided.
Vision doc: [GameVision.md](GameVision.md) · Core loop: [CoreLoopDesign.md](CoreLoopDesign.md) · Venue: [VenueDesign.md](VenueDesign.md) · Saves: [SaveGameDesign.md](SaveGameDesign.md)

## Problem

Progression feels off (checked in code and data, 2026-12-25):

- All classes share one track with one kart limit (8, up to 20 with upgrades).
  Junk, Rental and Sport alone can fill 19 places, so a later, better kart is
  paid for but waits in a queue and never appears.
- Every class earns the same per lap, so expensive classes take very long to
  earn their price back.
- The first upgrade costs 5 while the first lap pays about 1.

## Proposal

Four tracks nested inside each other, with a fractal zoom-out feel: the kart
track sits inside the club track, which sits inside the GP track, which sits
inside a very long Nordschleife-style track. Each car class belongs to one track.

| Track | Classes |
|---|---|
| Kart track | Junk, Rental, Sport |
| Club track | Super Kart, MX5, S2000, GT4, Formula 4 |
| GP track | GT3, Formula 2, MP4/4, Formula 1 |
| Nordschleife | All classes mixed on one lap |

Rules:

- Each track has its own kart limit, so karts on one track never block another.
- Each track has its own pay rate, higher on bigger tracks. Base pay stays per
  distance with no class multiplier.
- Zooming out to a new track is the big unlock moment.
- The first upgrade (Base Pay step) gets cheaper: cost 5 -> 1.

## Player experience

- Start: a small kart track fills the screen.
- Unlock: the view zooms out and the whole kart track turns out to be the infield
  of the club track. The same happens again for the GP track and Nordschleife.
- Nordschleife is the payoff: slow cars become traffic for fast ones.
- From far out, karts are tiny, so the player needs a quick way to zoom back in.

## Decisions

- Decided: **nested tracks with classes tied to a track** - it solves the full
  track, keeps four different speeds per track for passing, and makes growth
  something you see.
- Decided: **cheaper first upgrade** (cost 1).
- Decided: **the upgrade balance pass is not part of this design.** Many upgrades
  are still to be added, so prices, pay rates and price growth wait.

- Decided (user, 2026-12-25): **Mugello is the club track** for now, with the
  kart track in its infield.
- Decided (user, 2026-12-25): **the next track is bought as its own upgrade**
  ("Club Track", after the Sport Kart) and comes with one free MX-5, just as the
  kart track starts with one Junk Kart. Super Kart, MX-5 and Formula 4 need it.
- Decided (user, 2026-12-25): **inner tracks keep racing and earning**, fully
  simulated.
- Decided (user, 2026-12-25): **the kart track has a pit lane**, drawn by code
  until the art for a small pit building exists.

- Decided (user, 2026-12-25): **the club track has its own layout**, and
  **Mugello is now the GP track**. Mugello is temporary: a layout that fits
  around the club track better will replace it later.
- Decided (user, 2026-12-25): **the GP track is bought as its own upgrade**
  ("GP Track", after Formula 4) with one free GT3. GT3 and Formula 2 need it.
- **Formula 4 stays on the club track**: it starts the single-seater branch.

## Three levels: what changed since the first test

This replaces the lines below that put the club classes and GT3 and up on
Mugello.

- `Scenes/ClubTrack.tscn` and `Scenes/KartTrack.tscn` both use
  `Scripts/Track/InnerTrack.gd`.
- The club track is drawn at about a quarter of its picture size to fit in
  Mugello's infield, right of the pit building.
- The view button and mouse wheel step between kart, club and GP track.
- Old saves that own a GT3, Formula 2, MP4/4 or Formula 1 get the GP Track.
- A club lap is about 4000 px long (Mugello 3700, kart track 1450). All pay
  rates are still 1.0.

## First test: how it is built

- `Scenes/KartTrack.tscn` holds the kart track: image, driving line, pit
  distances and pay rate. Its position and scale place it inside Mugello.
- `Track.gd` sends each kart to its own track's simulator. Both tracks use the
  same kart limit number, counted per track.
- GT3, Formula 2, MP4/4 and Formula 1 race on Mugello until a GP track exists.
- Driver training, base pay, pit bays and pit speed work on both tracks.
- Mugello pays 1.9 times (`lap_pay_multiplier`; 1.5 left a GT3 earning less than a
  Formula 4) so it earns more per lap than the
  club track, and the base rate is 0.0007 so a kart lap pays at least $1. Kart and
  club use 1.0. Upgrade prices and the overtake bonus are unchanged until the balance
  pass. A kart track lap pays about $1.01 at the start, so the first upgrade
  ($2) takes 2 laps.
- Old saves that own a Super Kart, MX-5 or Formula 4 get the Club Track on loading.
- Nesting is only on when `main.tscn` is the running scene, so older test scenes
  still race on Mugello alone. `Tests/nested_tracks_test.tscn` turns it on.
- Measured cost per frame at normal speed: about 1.2 ms per track with 8 karts,
  about 4 ms per track with 20 karts.

## Alternatives considered

- **Swap on full** (a new kart replaces the slowest one on a single track) - now used
  per track (user, 2026-12-30), because separate tracks still sold more cars than fit.
  First reason against it: not
  picked; it removes the queue but adds no sense of growth.
- **Pay per class** (faster classes earn more per lap) - now used for the GP cars
  (user, 2026-12-30), because a Formula 1 took 86 minutes to earn its price back.
  First reason against it: the pay rate
  per track covers the same gap and keeps the "no class multiplier" decision.

## First test

Kart track inside club track only, rough art, one zoom-out unlock.

- Works if: the zoom-out reads as "my track was part of something bigger", and
  racing on both tracks is readable.
- Wrong if: the zoom feels like a plain level change, or the far view is
  unreadable.
- Do not judge earning speed in this test; balance has not been done.

## Open questions

- Are all tracks still fully simulated with three or four tracks? Two are fine;
  the fallback is simple moving cars on unwatched tracks that pay their average
  income.
- Is Nordschleife filled with the karts already owned, or bought separately?
- Which upgrades are per track (kart limit, pits) and which are global (driver
  training, base pay)?

## What this changes elsewhere

- The circuit move deferred in `CoreLoopDesign.md` becomes adding an outer track
  while the inner ones stay.
- `VenueDesign.md` capacity tiers would become per track.
- Code assumes one track, for example `Economy.gd` stores one lap length. Saves
  need to know which tracks are unlocked.

## Risks

- **Performance:** several full race simulations may be too slow (unmeasured).
- **Track art:** the current Mugello, Spa and Silverstone layouts were not made to
  nest, so new layouts are needed.
- **Short first track:** lap pay is per distance, so a lap on a small kart track
  pays less than today. The first upgrade may then take more than one lap even at
  cost 1; check when the track exists.
