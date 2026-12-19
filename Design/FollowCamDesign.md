# Follow Cam Design

Status: decided — user confirmed proceeding to build (2026-12-18); crop test skipped. Revised 2026-12-19: follow works on authored (photo) tracks too, tested on Mugello.
Vision doc: [GameVision.md](GameVision.md)
Related: [ArtStyleDesign.md](ArtStyleDesign.md) (fixed full-field camera is the base; cinematic zoom is an opt-in mode), [CoreLoopDesign.md](CoreLoopDesign.md) (click action is a separate open question)

## Problem

The player currently watches the whole field from a fixed top-down view and has no way to lean in on one kart. The open question in `ArtStyleDesign.md` ("opt-in cinematic zoom mode later: trigger rules, dead zone, hold time") still has no answer, and the vision's click action is narrowed but unsettled (tow / send-out / battle-aimed). The player-facing question is: **can an opt-in, camera-only follow view on a single kart add spectacle and a reason to look closer, without breaking the idle "watch the field" fantasy or the fixed full-field base camera?**

## Proposal

Add an **opt-in cinematic follow mode** that is a pure view change: it never changes kart state, money, boost rules, or sim speed. The base camera stays the decided fixed full-field view at all times; follow mode is entered and left on demand.

- **Entry (decided):** click a kart. The click only moves the camera; it does no gameplay action.
- **View:** zoom to an integer 2× and smooth-follow the clicked kart's on-screen body position. No rotation, no slow-motion, no pause.
- **Exit (decided):** click on empty track, or press `Esc`. Returns to the exact base framing with a short ease.
- **Scope of v1 (revised 2026-12-19):** all circuits, authored (photo) tracks included — Mugello is the main test track. A copy of the photo is drawn inside the zooming world root, so it zooms with the karts; the full-screen boost button stays in place (invisible) for input only. The HUD garage pit picture is hidden while following, because it sits over the photo's pits in screen space and would float over the wrong spot when zoomed.
- **Prototype path:** because picking must coexist with the full-screen boost button, a first code spike may use a hotkey (`C`) + `Tab` cycling to validate that following one kart is interesting at all, before solving click picking. Click entry follows if that spike reads well.

## Player experience

- **Moment-to-moment:** the owner leans in on a kart (a leader, a spinner, a fresh pit merge) for a while, watches its line and the karts around it, then pops back to the whole field. The field stays visible; nothing is dimmed or letterboxed.
- **Session shape:** first minutes — full field is still the default and what you learn; follow is a discovery. Mid-game — useful for watching a bought kart merge from the pits or a spin recover. Long-term — reusable for any future event focus (pass pairs) without rework.
- **Visible cue:** a 2–3 px selection ring in the kart's class accent colour, plus a small HUD chip "Following: Sport #3 · Esc to exit". The followed kart is the largest moving thing on screen.

## Core loop impact

No new loop and no economy change. This is spectacle under the earn → spend → grow loop: it makes the moments the player paid for (pit merges, passes, spins) more watchable. It does not earn or cost money and does not gate any purchase.

## Decisions

- Decided: **opt-in cinematic mode, not the base** — because `ArtStyleDesign.md` explicitly makes "no camera zoom as the base presentation" a non-goal; the fixed full-field view stays default.
- Decided: **camera only, no gameplay action on click** — keeps the open gameplay click question (tow / send-out / battle-aimed) separate and avoids coupling camera work to economy.
- Decided: **manual exit (click empty / `Esc`)** — the player stays in control; no auto-timeout fights their attention.
- Decided: **integer 2× zoom** — keeps the native 1 px grid square and avoids the shimmer of non-integer zoom on a nearest-filtered canvas.
- Decided: **no rotation, no slow-motion, no pause** — rotation shimmer is an open question in `ArtStyleDesign.md`, and slow-mo contradicts the idle money-keeps-flowing fantasy and the 4× speed feature.
- Decided: **boost is unavailable while in follow mode** — the same left button is reserved for camera; boost resumes immediately on exit. (A click never spools boost.)
- Decided: **do not dim or hide other karts** — the field is what the vision says the player watches.
- Decided: **follow the kart's body position, not its guide point** — the player sees the kart, so the camera must match what they clicked.
- Decided (2026-12-19): **follow works on authored tracks, Mugello first** — the user tests on Mugello; the photo is drawn inside the world root so it zooms with the karts, and the garage pit overlay hides while following.
- Decided: **implementation stays isolated** — no `Camera2D` and no `CanvasLayer` refactor in v1; use a world-root transform so the mode can be deleted cheaply. `Camera2D` + `CanvasLayer` is recorded as a deferred alternative.

## Alternatives considered

- **Chunky/hero zoom (3–4×, rotation, slow-mo, dimmed field)** — rejected: cannot watch the field any more, and fights the idle fantasy and 4× speed feature. Allowed only as a later experiment.
- **1.5× loose zoom** — rejected as too weak: the kart is barely bigger, so the click adds little; also non-integer zoom breaks the pixel grid.
- **Pan only, no zoom** — rejected: the fixed view already shows the whole circuit, so panning alone adds nothing.
- **Auto-director (cut to spun/passed kart automatically)** — deferred: tests a different question (events vs agency). Only if manual following proves boring while events are fun. The existing event signals (`OvertakeCompleted`, `VehicleSpun`, etc.) make this a caller change later.
- **`Camera2D` + moving all UI into a `CanvasLayer`** — deferred: touches `main.tscn` and every UI anchor and is the most expensive thing to reverse. Revisit if the world-root transform limits us (limits, shake, smoothing).
- **`Area2D` per-kart collision picking** — deferred: unverified picking order vs. the boost button's GUI input, and harder to test headless. Press-guard picking in `_input` is simpler and deterministic.
- **Follow during authored (photo) tracks** — first rejected for v1 (the track image would stay fixed while the world zooms); reversed 2026-12-19 by drawing a copy of the photo inside the world root.

## Numbers / tuning

All in `Resources/ConfigData.gd` / `ConfigData.tres`, never hard-coded.

| Name | Starting value or range | Why this starting point | What would move it |
| ---- | ----------------------- | ----------------------- | ------------------ |
| `cinematic_zoom` | 2.0 (integer only) | 4× kart pixels, keeps the 1 px grid square | 1.5 or 3 only after the crop test |
| `cinematic_enter_time` | 0.2 s | Fast enough to feel responsive | Longer if motion sickness |
| `cinematic_exit_time` | 0.3 s | Slow enough to keep place | — |
| `cinematic_smoothing_time` | 0.15 s at 1× | Tight follow without lag | Scale by `time_scale` (×4 at 4×) or lag grows 4× |
| `cinematic_lookahead_factor` | 0.25 s × speed | Keeps a fast kart from leaving the frame | Raise if kart exits frame at 4× |
| `cinematic_lookahead_max` | 150 px | Cap so slow karts don't drift off-centre | — |
| `cinematic_pick_radius` | 30 px (≈ kart body) | Matches ~48×64 px karts | Derive from sprite size, then clamp |
| `cinematic_dead_zone` | 0 px in v1 | Tightest follow first; tune if jittery | Add ~80–100 px if the camera never rests |
| `cinematic_hold_before_exit` | n/a (manual) | Exit is manual by decision | — |

## Non-goals

Rotation, slow-motion, pause, replay, letterbox/cinematic bars, filters, cockpit view, gameplay actions on click, auto-director, base-camera change, touch, new autoload, sim or economy changes, saving the mode between sessions, a dead-zone tuning pass beyond v1.

## Open questions

- Does following one kart stay interesting for ≥30 s, or is it boring? (The dwell measurement answers this.)
- Dead zone and hold time: 0 px / manual for v1; tune after the first playtest.
- Boost availability while following: disabled in v1 (same button). Revisit if players miss boosting.
- Authored tracks: included (2026-12-19). The zoomed photo uses smooth (linear) filtering instead of nearest, by user choice (2026-12-19).
- Whether to migrate to `Camera2D` + `CanvasLayer` later (deferred alternative).
- Whether click picking's miss rate is acceptable at 40 karts / 4×.

## How we'll know it works

- Hypothesis: a 2× follow on one kart is interesting to watch → Check: median dwell ≥30 s, at least one 60 s dwell, ≥2 re-entries per 10-minute session across 3+ testers → Wrong if: median <10 s, no re-entry, or time-to-next-purchase rises >25%.
- Hypothesis: the mode does not fight idle watching → Check: testers can retell the followed kart's story ("it got passed", "it spun") → Wrong if: they only remember motion.
- Hypothesis: click picking is reliable → Check: miss rate (clicks hitting no kart) logged and low → Wrong if: frequent misses annoy.
- Hypothesis: the world-root transform is safe → Check: F3 rebuild at identity, karts stay on track at 4× in mode, HUD global rects unchanged.
- Visual claims: measure first — kart readable and not sliding off-centre, no kerb shimmer, HUD stays put, exit returns to exactly the old view, boost works after exit.

## Risks

- **Input conflict with boost:** the full-screen boost button owns left click. Mitigation: press-guard in `Track._input`; validate with a headless harness pushing synthetic events.
- **Authored tracks look broken while zoomed:** the track image would stay fixed. Mitigation: a copy of the photo lives under the world root; circuits are only built at identity transform (track switch and F3 reset the camera first).
- **4× is unwatchable:** kart may outrun smoothing. Mitigation: scale smoothing by `time_scale`; cap the mode to 1×/2× if needed; never pause the sim.
- **Following one kart is boring:** the whole value question. Mitigation: the zero-code crop test and the dwell measurement; kill rule if median <10 s.
- **Overlapping karts at 40 karts:** tie-break by distance to the click, then by leader (frontmost).
- **Upgrades/settings menu overlap with `Esc`:** menus consume `ui_cancel` in `_input`; Track uses `_unhandled_input`. Mitigation: guard by checking `visible` explicitly; close menu first.
- **World-root transform vs. circuit building:** `CircuitBuilder` uses `track_path.global_transform`. Mitigation: build/rebuild only at identity (gate F3 during the mode).
- **Dirty working tree:** `Track.gd`, `track.tscn`, `main.tscn`, `ConfigData.*` are modified/uncommitted. Re-check before editing.
- **Reversibility:** deleting the mode is one script + ~10 lines in `Track.gd` + config fields (~15 min) if kept isolated.

## Handoff

**Decided:** opt-in cinematic follow mode, click entry (camera only), manual exit, 2× integer zoom, no rotation/slow-mo, boost off while following, world-root transform, procedural-only v1, all tuning in `ConfigData`.
**Still open:** whether following one kart stays interesting (dwell test), dead zone/hold time, boost availability, authored-track support, `Camera2D` migration, click miss rate.
**Doc:** `Design/FollowCamDesign.md`
**Next step (separate):** zero-code crop test first; if it reads well, an execution plan for a hotkey prototype (Option A) then click picking — not done here.
