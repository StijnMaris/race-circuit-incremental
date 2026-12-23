# Game Vision — Racing Game

What this game is meant to be: the intent and feel. Technical design and current
implementation live in the related documents below — this file is the north star
they should be judged against.

## Related documents

- [Three-Path Cruise Design](ThreePathCruiseDesign.md) — current racing-line design: 3 fixed cruise paths per slice. Former track and car architecture: [Hybrid Rubber Leash Design](Archive/HybridRubberLeashDesign.md) (1D Guide + 2D Body, corridor model, overtaking, mistakes, events). (Superseded designs live in [Archive/](Archive/).)
- [Core Loop Design](CoreLoopDesign.md) — decided test sequence: mixed field first, then clean-pass pay; track/circuit/prestige deferred behind triggers. Answers below are annotated, not dropped.

## Elevator pitch

A top-down idle/incremental game about owning a kart track. You are not a driver
and there are no rival opponents: AI-driven karts race on your circuit, earn you
money, and you reinvest it to grow the operation.

## Player fantasy

- **Idle track owner** — think go-kart track owner. The circuit and the karts on
  it are yours; the field drives itself.
- Moment-to-moment you mostly watch the racing and decide what to buy. A simple
  click action exists mainly to keep the player entertained at the start, before
  upgrades become the main interaction. Its exact mechanic is decided later.
- You are not a team owner with rival opponents, and you do not drive a kart yourself.

## Core loop

1. Watch the field race — overtakes, mistakes, crashes.
2. Earn money from the racing. All karts on the track earn for the track owner.
3. Spend it on better/new karts, upgrading existing karts, improving the track,
   or moving to a bigger, better circuit — plus other upgrades not yet finalised.
4. Grow: bigger field, faster karts, better circuit.
5. **Prestige** as part of the core loop once growth flattens, then grow again.

Long-term direction is endless growth plus progression to bigger circuits, with
prestige resets cycling the growth. Roguelite-style runs are **not** part of the
starting vision; they may be revisited later.

## Feel and spectacle

What the player should enjoy watching, in priority order:

1. **Clean, skill-based overtakes** — cars on different lines, braking and pace
   differences deciding passes.
2. **Visible mistakes** — deep lines, running wide or off-track, drifts, and
   crashes as entertainment.
3. A hint of **karting spectacle** on top.

- The goal is a racing/karting feel. Realism is deprioritised — it usually
  overcomplicates things.
- Ideally no overlap between karts; racing-style avoidance.
- Liveliness matters: not all karts follow the same line. Mistakes, drifts, and
  crashes are desirable. Faked-without-physics behaviour is acceptable;
  physics-based would also be fine if it serves the feel.
- Lap accuracy is a bonus, not important.

## Economy intent

- Income comes from owning the track: **all** karts on it earn for the player.
- Per-lap income is the current placeholder because it was easiest to implement.
  It is not the final model — the income sources need to become more interesting
  over time to keep gameplay engaging.
- Spending goes on karts (buying better ones, upgrading existing ones), the track
  itself (improving it, or moving to a bigger, better one), and other upgrades
  whose catalogue is not yet finalised.

## Perspective and presentation

- **Top-down** preferred, chosen for ease.
- Art style and platform assumptions are still open (see below). The current
  placeholder sprite is not a presentation commitment.

## Constraints and non-goals

- **No manual track authoring** — no hand-placed waypoints or outlines. Track
  generation is automated (see [Three-Path Cruise Design](ThreePathCruiseDesign.md)).
- No manual driving: the player never drives a kart.
- No AI opponents or rival teams: there is no opposition to beat, only growth.
- Realism is not a goal.

## Open questions

Decisions deliberately deferred — this doc states direction, not answers, for:

- **Income:** Direction decided in [Core Loop Design](CoreLoopDesign.md) — modest base pay plus a bonus for clean passes, tested in that sequence order. Base pay decided 2026-12-22 as per distance (track usage fee: each lap pays `rate × circuit lap length`, handed over at the lap line), so circuit length does not change income per minute and faster classes earn more by covering more distance. Ownership income: work-scaled pit-lane takings decided 2026-12-22 ([TrackIncomeDesign.md](TrackIncomeDesign.md)), landing with Stage 3; attendance/gate receipts and other sources recorded there as later candidates. Still open: the exact pass-bonus size/anti-farm rule.
- **Upgrades:** First test spend decided in [Core Loop Design](CoreLoopDesign.md) — choose the next kart (Rental vs Sport), visibly joining from the pits; no driver screens in the first tests. Fuel-related upgrades are a decided direction (longer on-track time → more earnings), and kart upgrades default to per-kart/per-class-type scope (variety and realistic part names; global scope only for shared pit/track/income things). Still open: the full catalogue beyond that (exact fuel upgrades, per-kart tunes, per-class/global and track upgrades, and prices) — candidate axes are mapped in [Core Loop Design](CoreLoopDesign.md) by what they buy (pace, uptime, or income rate), to be prioritised/cut after the first tests.
- **Circuits:** Deferred by [Core Loop Design](CoreLoopDesign.md) behind explicit triggers (two valid generated circuits, readable mixed-field passes, players hitting the field cap). Still open: how moves work and what carries over (a panel hypothesis — karts/unlocks carry, old track upgrades reset — is recorded there as *not decided*).
- **Prestige:** Deferred with circuits above. Still open: what resets, what is kept/granted, and when (panel hypothesis recorded as *not decided* in [Core Loop Design](CoreLoopDesign.md)).
- **Click action:** Direction chosen 2026-12-20, prototype pending - a timing click at the pit: a closing ring on a station, a perfect tap releases the kart with its work finished. Doc: [PitTapDesign.md](PitTapDesign.md) (draft). Boost dropped (same as 2x speed); tow-a-spun-kart parked. Still open: stops possibly deleting pit queues, and how upgrades retire the click.
- **Cinematic follow cam:** designed as an opt-in camera-only mode in [FollowCamDesign.md](FollowCamDesign.md); it is not the gameplay click action above, which remains open.
- **Crashes:** First core-loop tests decided as spectacle with a time cost only — a spun kart earns nothing while recovering, no cash repair bill. Still open: whether a cash cost is ever added (revisit if time-loss proves invisible in income).
- **Pits, fuel, and race format:** Direction decided in [Core Loop Design](CoreLoopDesign.md) — running stays infinite/continuous for now; pitstops are automatic only (no player pit-calling/babysitting); fuel and tyres are separate service tracks with separate pit stations/crews, because fuel upgrades buy longer on-track earning time and separate stations let the owner invest in the actual bottleneck (fuel rigs vs tyre crews, station count/service speed vs tank/tyre endurance). A finite show race is a liked later candidate, not a priority. Still open: visit trigger/top-up rules, station layout and capacity/queueing, and the exact upgrade catalogue. Pit upgrade branch decided 2026-12-22 (one column per service type + a multi-service keystone gated by both speed nodes): [PitstopDesign.md](PitstopDesign.md); repair and cleaning remain candidate services there, not designed.
- **Session shape:** Continuous running decided for now (see above; a show race may come later). Still open: target session length, offline progress, and saving.
- **Presentation:** Art style decided — native 1 px world grid, fixed full-field camera, 2 px design unit, class identity by chassis silhouette × accent colour, event-driven pooled effects, optional SubViewport retro toggle, free screenshot gate first. Desktop-only (Windows) confirmed. Doc: [ArtStyleDesign.md](ArtStyleDesign.md) (status: decided).
- **Endgame:** Endless prestige cycling, or a final goal to work toward?

## Note on current implementation

The code today does not yet match this vision in places: income is
per-lap from your own cars, and the click action is a boost button. Both are
placeholders inherited from the original idle-clicker idea, not commitments of
this vision.
