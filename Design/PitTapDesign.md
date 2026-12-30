# Pit Tap Design

Status: draft / undecided (direction confirmed in chat 2026-12-20; to be tried as a prototype, numbers untested)
Vision doc: [GameVision.md](GameVision.md) (open question "Click action"); neighbour: [PitstopDesign.md](PitstopDesign.md)

## Problem

The click action today is hold-to-boost. It only works for one kart: the player cannot
watch five karts and catch the moment each one is in a corner. A boost is also the
same as playing at 2x or 4x speed, so it gives no skill and no choice. The player needs
a click that gives them something to do while the field races, that works at any field
size, and that upgrades can later take over.

## Proposal

When a kart is being serviced in a pit station, a ring appears around that station and
a second, larger ring closes in on it. The player taps the station when the two rings
meet.

- **Perfect tap:** the kart is released at once with its fuel/tyre work finished
  (decided in chat). A flash on the station and a small burst as it leaves show why.
- **Miss or no tap:** nothing happens; the stop runs at its normal service time.
- The rings are drawn on screen, at a fixed pixel size, but follow the station's world
  position. The click stays at the pit, where the reward is seen, and the ring stays
  readable on any track size.
- One ring per station, only while a kart is in it. Rings do not exist outside stops.

Smallest prototype: one ring on the existing abstract station counters, fixed window,
no upgrades, no cap on rings.

## Player experience

- Moment-to-moment: watch the race; when a kart pits, a ring closes in on its station;
  tap on the meet; the kart rejoins at once.
- Session shape: early game, with few karts and slow stations, every stop is a chance to
  tap. Later, pit upgrades take the job over (see open questions).
- Visible cue: closing ring, then a flash and burst on a perfect tap.

## Core loop impact

Replaces the boost placeholder as the early "keep the player entertained" click. It
strengthens the pit/uptime loop: a good tap gives the owner more earning time from the
same kart. It does not add a new income source.

## Decisions

- Decided (chat 2026-12-20): the click lives in the pit (variant D); the boost is dropped.
  Changed 2026-12-30: boost stays as a short burst with a recharge, because the first pit
  stop only comes after about five minutes.
- Decided: the interaction is anchored at the station, not in a HUD panel, because the
  visual reward must be where the click is.
- Decided: timing by closing ring, not by a bar.
- Decided: a perfect tap instantly releases the kart with the work finished.
- Decided: the narrowed non-goal for [PitstopDesign.md](PitstopDesign.md): the player
  never decides which kart pits or when; they only act on a stop already in progress.

## Alternatives considered

- Keep boost, make it field-wide - rejected: same as 2x/4x speed, no decision.
- Tow / marshal a spun kart (A) - parked, not rejected: balance risk, since the click
  would reward crashes and tempt tuning crash rate for the click. If revived, crash
  frequency stays tuned for spectacle only and the tow only shortens recovery.
- Battle click (B) and cash-collect click (C) - not chosen; C does not touch the racing.
- Timing bar per station (original D2) - rejected: unreadable on big tracks.
- HUD pit panel with rows per station - rejected: splits the click from the visual
  reward.
- One stop at a time - rejected: same readability problem, most stops unhelped.
- Shared beat, one tap helps every stop - rejected by the user (dislike).
- Priority tap (move a queued kart up) - rejected: too close to pit-calling.

## Numbers / tuning

All hypotheses, to test; values live in `Resources/ConfigData.gd`.

| Name | Starting value or range | Why this starting point | What would move it |
| ---- | ----------------------- | ----------------------- | ------------------ |
| Perfect window | ~0.15 s either side of the meet | tight enough to need a look, loose enough to hit | wider if misses are the norm, narrower if nearly every tap is perfect |
| Ring closing time | ~1.5-2 s | fits inside a 4-8 s stop with time left to retry | longer if rings feel rushed |
| Rings per stop | 1 (no retry in the first test) | simplest check of the timing | add a second ring if one try feels harsh |
| Ring size on screen | ~24-32 px outer | tap-target size on the largest planned track | measure on a screenshot of the biggest track |
| Max simultaneous rings | none at first; cap of ~3 if cluttered | overlap is likely rare | counted overlap in a 10-minute run |

## Non-goals

- No player-called pitstops; no choosing which kart pits.
- No penalty for a miss (no extra time, no cash).
- No ring or timing UI in the HUD; no per-station bars.
- No crew animation or station art beyond the flash/burst.

## Open questions

- **Instant finish may delete pit queues.** If every stop can be skipped, pit upgrades
  (rigs, crews) lose their value and the queue the player was meant to diagnose never
  forms. Levers: tight window, one try, rings only on some stops. Upgrade link: pit
  upgrades could widen the window, start rings sooner, or auto-perfect some stops.
- Fuel and tyre stations both, or one first? Default for the prototype: both (not yet
  answered by the user).
- Does the tap need a cooldown, or is one try per stop enough?
- Touch/pointer hit area on a tiny pit at the largest track size.
- Interaction with the narrowed pit non-goal when per-station geometry lands.
- Where upgrades retire the click: auto-perfect upgrade vs the click simply becoming a
  minor bonus.

## How we'll know it works

- Hypothesis: rings stay readable on big tracks -> Check: screenshot at the largest
  planned track, measure ring pixel size and count rings in a busy moment -> works if
  >= ~24 px and the player can say which station a ring belongs to; wrong if rings
  overlap or are missed.
- Hypothesis: the tap is fun, not a chore -> Check: a 10-minute session, count taps and
  misses -> works if the player taps most stops without being told; wrong if they stop
  tapping.
- Hypothesis: instant finish does not delete queues -> Check: pit+queue time share with
  perfect taps on vs off -> works if queues still form (share close to the 10-15% target
  in [PitstopDesign.md](PitstopDesign.md)); wrong if queues vanish.

## Risks

- Instant finish removes the pit bottleneck (see open questions). Cheapest early check:
  run the prototype with perfect taps forced on and read the logged queue time.
- Rings are rare early (few karts, few stops), so the click may offer too little to
  do. Check: stops per minute in the first session.
- Future fit: bigger circuits and more stations raise ring count; the cap above is the
  planned answer. Revisit when circuit generation lands or the station count passes 3.
