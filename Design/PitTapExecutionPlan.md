# Pit Tap Build & Execution Plan

Breaks down [PitTapDesign.md](PitTapDesign.md) (status: draft, direction confirmed by
the user in chat 2026-12-20; "start" given) and [GameVision.md](GameVision.md) into
6 sessions (each ~1-2 files, session 1.1 touches 4 small files). Any future session can
pick up the next unchecked item whose dependencies are `[x]`, verify it, and check it
off - only the orchestrator changes checkboxes.

## Facts the plan is built on (checked in code 2026-12-20)

- Only the **front kart** in the pit box is serviced (`SimPitstop._try_start_next_pit_service`
  requires `_pit_slot(kart) == 0`), and a kart's fuel and tyre services run **one after the
  other** (fuel first). So at most **one ring** exists at any moment. The design's "one ring
  per station" and "max simultaneous rings" are therefore reduced to "one ring per stop,
  on the front kart" in this prototype.
- Stations are abstract counters (`_fuel_servicing`, `_tyre_servicing`, timers
  `_fuel_service_timer`, `_tyre_service_timer` on `RaceSimulator`). They have no position,
  so the ring is anchored on the kart being serviced, which sits in the box.
- A stop ends in `SimPitstop._finish_pit_stop(kart)`; a perfect tap reuses it.
- Karts are `Node2D`s under `Track.world_root` (which the follow camera zooms), so their
  screen position is `kart.get_global_transform_with_canvas().origin`.
- `Track._input` picks karts for the follow camera on left click; the ring must take its
  click first. In Godot, `_input` runs on children before their parent, so a child overlay
  added to `Track` sees the click first and can call `set_input_as_handled()`.
- `RaceSimulator.time_scale` (dev keys 1x/2x/4x) speeds the sim. Ring times are in **sim
  seconds**, not scaled; at 4x the ring is 4x faster in real time. Dev-only, noted as a
  future item.

## How to Use This Plan

1. Pick a session whose **Depends on** items are `[x]`. `[~]` does not count.
2. **Parallel sessions:** same `[PARALLEL GROUP]` tag = disjoint files, safe to run
   together. No tag = one at a time, in order.
3. **Verification after every session:**
   `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --editor --quit 2>&1 | Select-Object -Last 50`
   (registers new `class_name` types), then a runtime run:
   `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/smoke_test.tscn 2>&1 | Select-Object -Last 50`
   Both must show zero script errors. Code style: tabs only, typed GDScript, no comments
   (AGENTS.md); tuning values live in `Resources/ConfigData.gd`.
4. `[VISUAL CHECK]` sessions: clean headless run earns `[~]`; the user runs the game,
   looks at the session's Visual check line, and confirms. Only then `[~]` -> `[x]`.

### Status states

- `[ ]` - Not started, or verification failed and it needs fixing.
- `[~]` - Implemented and headless-clean, awaiting visual confirmation. Not finished;
  satisfies no `Depends on:`.
- `[x]` - Finished and verified (plus user visual confirmation if tagged).

## Dependency & Parallelism Map

```text
Phase 1: Simulation rules
  └── [Session 1.1] Config, event and sim tap logic
            │
            ├───────────────────────────────┐
            ▼                               ▼
Phase 2: Ring on screen            Phase 3: Measurement
  [Session 2.1] Ring + tap input     [Session 3.1] diag_pit_tap harness
     (PitTapRing.gd, Track.gd)          (Tests/diag_pit_tap.*)
     [PARALLEL GROUP A]                 [PARALLEL GROUP A]
            │                               │
            ▼                               │
  [Session 2.2] Feedback flash              │
     [VISUAL CHECK]                         │
            │                               │
            └───────────────┬───────────────┘
                            ▼
Phase 4: Docs
  [Session 4.1] Record results, update docs - Depends on: 2.2, 3.1
```

## Phase 1 - Simulation rules

### [x] Session 1.1 - Config, event and sim tap logic
- **Depends on:** None
- **Files to modify:**
  - `Resources/ConfigData.gd` (add three exports)
  - `Scripts/GameEvents.gd` (add one signal)
  - `Scripts/Track/RaceSimulator.gd` (state vars and one-line forwarders only)
  - `Scripts/Track/Sim/SimPitstop.gd` (the logic)
- **Tasks:**
  1. `ConfigData.gd`: add `@export var pit_tap_enabled: bool = true`,
     `@export var pit_tap_ring_time: float = 1.75` (sim-seconds from ring start to the
     meet), `@export var pit_tap_window: float = 0.15` (sim-seconds either side of the
     meet that count as perfect). No comments.
  2. `GameEvents.gd`: add `signal PitTapResolved(vehicle: Node2D, perfect: bool)` next to
     the other racing events.
  3. `RaceSimulator.gd`: add state `var _pit_tap_kart: Kart = null`,
     `var _pit_tap_elapsed: float = 0.0`, `var _pit_tap_open: bool = false`. Add one-line
     forwarders to `_pit` for: `get_pit_tap_kart() -> Kart` (returns the kart only while
     the ring is open, else null), `get_pit_tap_progress() -> float` (elapsed / ring time,
     so 1.0 is the meet), `get_pit_tap_window_fraction() -> float` (window / ring time),
     `try_pit_tap() -> bool`, and `_cfg_pit_tap_*` getters (follow the existing
     `_cfg_*` forwarder pattern, with `DEFAULT_PIT_TAP_*` constants as fallback when
     `config_data` is null).
  4. `SimPitstop.gd` logic:
     - In `_start_pit_service`, if `pit_tap_enabled` and `sim._pit_tap_kart != kart`, set
       `_pit_tap_kart = kart`, `_pit_tap_elapsed = 0.0`, `_pit_tap_open = true`. (So the ring
       opens only on the first service of a stop: one try per stop.)
     - In `_update_pit_stop`, while `_pit_tap_open` and `_pit_tap_kart == kart`, add
       `delta_time` to `_pit_tap_elapsed`. When it passes `ring_time + window`, close
       the ring (`_pit_tap_open = false`) and emit `GameEvents.PitTapResolved(kart, false)`.
     - `try_pit_tap()`: return false if not open. If `abs(elapsed - ring_time) <= window`
       it is perfect: for every bit in `_remaining_pit_services(kart)` plus any service in
       progress, erase the kart from `_fuel_queue` / `_tyre_queue`, clear the matching
       `_*_servicing` and timer, mark it done in `kart.pit_services_done`, then call
       `_finish_pit_stop(kart)`, close the ring, emit `PitTapResolved(kart, true)`, return
       true. Otherwise (too early or too late) close the ring, emit
       `PitTapResolved(kart, false)`, return false. No penalty on a miss.
     - In `_finish_pit_stop` and in `_prune_pit_queues` (invalid or non-pit kart): set
       `_pit_tap_kart = null` and `_pit_tap_open = false` when it matches that kart.
- **Done criteria:** editor scan and smoke test both show zero script errors. With
  `pit_tap_enabled = false` pit stops behave exactly as before (no ring state ever set).

## Phase 2 - Ring on screen

### [x] Session 2.1 - Ring overlay and tap input `[PARALLEL GROUP A]`
- **Depends on:** Session 1.1
- **Files to create:**
  - `Scripts/PitTapRing.gd` (`class_name PitTapRing`, extends `Control`)
- **Files to modify:**
  - `Scripts/Track.gd` (add the overlay as a child of Track once, after `simulator` is
    created; nothing else)
- **Tasks:**
  1. `PitTapRing.gd`: `mouse_filter = MOUSE_FILTER_IGNORE`, full-rect, `setup(simulator:
     RaceSimulator, is_blocked: Callable)`. Constants (not config, they are screen
     pixels): `FIXED_RING_RADIUS: float = 14.0`, `CLOSING_RING_START_RADIUS: float = 44.0`,
     `HIT_RADIUS: float = 32.0`, `LINE_WIDTH: float = 2.0`.
  2. `_process`: read `simulator.get_pit_tap_kart()`. When null, hide and stop drawing.
     Otherwise get the screen position with
     `kart.get_global_transform_with_canvas().origin`, call `queue_redraw()`.
  3. `_draw`: a fixed ring at `FIXED_RING_RADIUS`; a closing ring whose radius lerps from
     `CLOSING_RING_START_RADIUS` to `FIXED_RING_RADIUS` as `get_pit_tap_progress()` goes 0
     -> 1, and stays at the fixed size until the ring closes. Tint the fixed ring green
     during the window (progress within `get_pit_tap_window_fraction()` of 1.0).
  4. `_input`: on left mouse press, if not `is_blocked.call()` and the ring is open and
     the click is within `HIT_RADIUS` of the ring centre, call `simulator.try_pit_tap()`
     and `get_viewport().set_input_as_handled()`. Clicks elsewhere are ignored (they still
     reach the boost button and the follow-camera pick).
  5. `Track.gd`: after `simulator = RaceSimulator.new()` and `world_root.add_child(...)`,
     create `PitTapRing`, `add_child` it (after `world_root`, so it draws above karts), and
     call `setup(simulator, Callable(self, "_menu_visible"))`.
- **Done criteria:** editor scan, then smoke test, zero script errors. Headless check
  that the overlay exists under `Track` and `get_pit_tap_kart()` is null when no kart is
  in the pit box.

### [~] Session 2.2 - Feedback flash on tap `[VISUAL CHECK]`
- **Depends on:** Session 2.1
- **Files to modify:**
  - `Scripts/PitTapRing.gd`
- **Tasks:**
  1. Connect `GameEvents.PitTapResolved` in `_ready`.
  2. On perfect: a green ring that expands from `FIXED_RING_RADIUS` to about twice that
     over 0.3 s while fading out, drawn at the kart's screen position (use a `Tween`).
  3. On miss: the fixed ring fades out grey over 0.2 s. No sound, no penalty text.
  4. The flash must keep following the kart for its 0.3 s even though the ring is closed
     (store the kart reference in the flash state).
- **Done criteria:** editor scan and smoke test pass. Tagged `[VISUAL CHECK]` -
  orchestrator marks `[~]`, not `[x]`.
- **Visual check (user, in the editor):** play Mugello with a couple of karts; let a kart
  pit (F-key cheat or wait for low fuel). A closing ring should appear around the kart in
  the box. Tap the ring as the rings meet: the kart should leave at once with full
  fuel/tyres and a green flash. Tap early or let it pass: nothing changes, grey fade.
  Also click elsewhere on the track: the follow camera pick still works, and the boost
  still works. Check at least one other track (Spa) for ring size and readability, and say
  whether the ring is large enough to hit comfortably.

## Phase 3 - Measurement

### [x] Session 3.1 - Pit tap diagnostic harness `[PARALLEL GROUP A]`
- **Depends on:** Session 1.1
- **Files to create:**
  - `Tests/diag_pit_tap.gd`
  - `Tests/diag_pit_tap.tscn` (one Node with the script, like `Tests/diag_pitqueue.tscn`)
- **Tasks:**
  1. Model on `Tests/diag_pitqueue.gd`: load `res://Scenes/main.tscn`, hide the main menu,
     find `Track.gd`'s `simulator`, `set_mistakes_enabled(false)`, spawn 4 karts, set
     `fuel` to 12.0 on each so they pit together, `Engine.time_scale = 4.0`, run about 230
     scene-seconds.
  2. Mode via `OS.get_cmdline_user_args()`: `tap_off` (default: set
     `config_data.pit_tap_enabled = false`), `tap_perfect` (each frame, if
     `get_pit_tap_kart() != null` and `get_pit_tap_progress() >= 1.0`, call
     `try_pit_tap()`), `tap_miss` (call `try_pit_tap()` at progress 0.3).
  3. Per run measure: completed stops, mean seconds per stop (PIT_ENTRY through
     PIT_EXIT), pit share = (kart-seconds in PIT_ENTRY + PIT_STOP + PIT_EXIT) / total
     kart-seconds, and the longest queue (`_pit_order.size()`).
  4. Print one summary line per run, e.g. `PITTAP mode=tap_perfect stops=.. mean_stop_s=..
     pit_share=.. max_queue=..`. Add a watchdog `create_timer(150.0, true, false, true)`
     that prints and quits.
- **Done criteria:** editor scan passes. Run the harness three times (one per mode) with
  `| Select-Object -Last 30`; each prints its summary line and exits on its own. Record
  the three lines in the session report (they are the evidence for session 4.1).

## Phase 4 - Docs

### [ ] Session 4.1 - Record results and update docs
- **Depends on:** Sessions 2.2, 3.1
- **Files to modify:**
  - `Design/PitTapDesign.md` (status -> `prototype`; record measured numbers; fix the
    "rings per station" wording to "one ring per stop on the front kart"; mark the max
    simultaneous rings row as not needed)
  - `Design/TuningNotes.md` (a `PitTap` section with the three constants and why)
  - `TODO.md` (update the early-click item with the measured result and the remaining
    items below)
- **Tasks:**
  1. Copy the three `PITTAP` summary lines from session 3.1 into the design doc under
     "How we'll know it works", and state plainly whether `pit_share` with perfect taps is
     still close to the 10-15% target in `PitstopDesign.md` (works) or collapses (wrong).
  2. Add the user's visual-check answers from session 2.2 (ring size, hit comfort).
  3. If pit share collapses, write it as an open question with the levers already listed
     in the design (tighter window, fewer rings, upgrade-gated). Do not change values here.
- **Done criteria:** no script changes; the three docs consistent with each other; the
  editor scan still passes.

## Future improvements (not sessions)

- **Retire the boost:** the design drops it, but removing it touches `Track.gd`
  (`_update_boost`, `OnBoostButtonDown/Up`), the full-screen `TextureButton` in
  `Scenes/track.tscn`, `MainViewUi.gd` (boost bar), `ConfigData` boost fields and the
  sim's boost-risk code. Do this as its own plan once the user accepts the pit tap.
- **Small burst on a perfect tap:** a pooled particle burst from `EffectPool` when the kart
  leaves; the first build only has the flash.
- **Per-service rings and upgrade hooks:** pit upgrades that widen `pit_tap_window`, start
  the ring sooner, or auto-perfect some stops (design open question).
- **Game speed:** ring times are sim seconds, so dev time_scale 2x/4x speeds the ring up;
  decide whether to scale it if a player-facing speed control is added.
- **Retro mode alignment:** check the overlay position when `retro_mode` is on.
- **Cooldown / retry:** only if one try per stop feels too harsh.
- **Tow-a-spun-kart (A):** parked in the design.
