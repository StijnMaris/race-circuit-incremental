# Pitstop Build & Execution Plan

Breaks down [PitstopDesign.md](PitstopDesign.md) and [GameVision.md](GameVision.md)
into 6 sessions. Any future session can pick up the next unchecked item whose
dependencies are `[x]`, verify it, and check it off — only the orchestrator
changes checkboxes.

## How to Use This Plan

1. Pick a session whose **Depends on** items are `[x]`. `[~]` does not count.
2. **Parallel sessions:** same `[PARALLEL GROUP]` tag = disjoint files, safe to
   run together. No tag = one at a time, in order.
3. **Verification after every session:**
   `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --editor --quit`
   plus a runtime smoke run (`Tests/smoke_test.tscn`) when new APIs are added.
4. `[VISUAL CHECK]` sessions: clean headless run earns `[~]`; the user runs the
   game, looks at/presses the session's Visual check line, and confirms.
   Only then `[~]` → `[x]`.

### Status states

- `[ ]` — Not started, or verification failed and it needs fixing.
- `[~]` — Implemented and headless-clean, awaiting visual confirmation.
  Not finished; satisfies no `Depends on:`.
- `[x]` — Finished and verified (plus user visual confirmation if tagged).

## Dependency & Parallelism Map

```
Phase 1: Foundations
  ├── [Session 1.1] ConfigData pitstop tuning exports (ConfigData.gd) [PARALLEL GROUP A]
  └── [Session 1.2] GuideState PIT_ENTRY / PIT_STOP (GameEnums.gd) [PARALLEL GROUP A]
            │
            ▼
Phase 2: Kart state
  └── [Session 2.1] Kart fuel/tyre gauges + pit_merge_timer (Kart.gd) — Depends on: 1.1, 1.2
            │
            ▼
Phase 3: Economy guardrail
  └── [Session 3.1] Economy pit-adjacent pass-pay skip (Economy.gd) — Depends on: 2.1
            │
            ▼
Phase 4: RaceSimulator core
  └── [Session 4.1] Pit entry/stop/service, wear depletion, queues, merge timer (RaceSimulator.gd) — Depends on: 2.1, 3.1
            │
            ▼
Phase 5: Track integration
  └── [Session 5.1] Reset gauges on track switch; spawn karts full (Track.gd) — Depends on: 4.1
            │
            ▼
Phase 6: Visual check
  └── [Session 6.1] VISUAL CHECK — pitstops working in the running game — Depends on: 5.1
```

## Phase 1 — Foundations

### [x] Session 1.1 — ConfigData pitstop tuning exports `[PARALLEL GROUP A]`
- **Depends on:** None
- **Files to modify:**
  - `Resources/ConfigData.gd` (add pitstop tuning exports)
- **Tasks:**
  1. Add fuel tuning exports: `fuel_tank_laps_rental: float = 18.0`, `fuel_tank_laps_sport: float = 11.0`, `fuel_trigger_threshold: float = 20.0` (percent remaining), `fuel_service_time: float = 5.0` (sim-seconds), `pit_lane_speed_factor: float = 0.5`, `empty_fuel_crawl_factor: float = 0.5`, `spawn_gauge_variance: float = 8.0` (percent).
  2. Add tyre tuning exports: `tyre_life_laps_rental: float = 14.0`, `tyre_life_laps_sport: float = 9.5`, `tyre_wear_trigger: float = 80.0` (percent worn), `tyre_service_time: float = 6.5` (sim-seconds).
  3. Add pit logic exports: `pit_merge_cooldown: float = 3.0` (sim-seconds after merge before passes pay), `service_mode: int = 0` (0 = strict, 1 = top-up), `topup_floor: float = 50.0` (percent; only used in top-up mode).
  4. Add `pit_entry_check_distance: float = 5.0` (how far past start/finish to check thresholds).
- **Done criteria:** Headless editor scan exits cleanly with zero script errors. ConfigData.tres loads without missing-field warnings.

### [x] Session 1.2 — GuideState PIT_ENTRY / PIT_STOP `[PARALLEL GROUP A]`
- **Depends on:** None
- **Files to modify:**
  - `Scripts/GameEnums.gd` (add two states to GuideState enum)
- **Tasks:**
  1. Add `PIT_ENTRY` and `PIT_STOP` to the `GuideState` enum, after `PIT_EXIT`.
- **Done criteria:** Headless editor scan exits cleanly with zero script errors.

## Phase 2 — Kart state

### [x] Session 2.1 — Kart fuel/tyre gauges + pit_merge_timer
- **Depends on:** Session 1.1, Session 1.2
- **Files to modify:**
  - `Scripts/Kart/Kart.gd` (add gauge fields, init, degraded check)
- **Tasks:**
  1. Add fields to Kart: `fuel: float = 100.0`, `tyre_condition: float = 100.0`, `pit_services_needed: int = 0`, `pit_services_done: int = 0`, `pit_merge_timer: float = 0.0`.
  2. In `apply_vehicle_class()`, after copying base stats, set `fuel = 100.0` and `tyre_condition = 100.0` (full tank, new tyres). Add random spawn variance: `fuel -= randf_range(0.0, configData.spawn_gauge_variance)` if configData is available via parent; otherwise use a default variance of 8.0. Clamp to [0, 100].
  3. Update `_is_degraded()` to return `tyre_condition <= 30.0` (tyre wear shows as smoke/wide lines). Fuel degradation is handled separately via speed factor in RaceSimulator.
  4. Add a helper method `reset_gauges()` that sets `fuel = 100.0`, `tyre_condition = 100.0`, `pit_services_needed = 0`, `pit_services_done = 0`, `pit_merge_timer = 0.0`. Used by Track on track switch.
- **Done criteria:** Headless editor scan + smoke test (`Tests/smoke_test.tscn`) exit cleanly. No new script errors. Existing smoke test lines still print.

## Phase 3 — Economy guardrail

### [x] Session 3.1 — Economy pit-adjacent pass-pay skip
- **Depends on:** Session 2.1
- **Files to modify:**
  - `Scripts/Economy.gd` (add pit_merge_timer check in OnOvertakeCompleted)
- **Tasks:**
  1. In `OnOvertakeCompleted`, after the existing `passed_laps == 0` check, add: read `pit_merge_timer` from both passing and passed vehicles via `.get("pit_merge_timer")`. If either timer is > 0.0, skip payment (print "PASSPAY skip: pit-adjacent" and return).
  2. This closes the gap where a mid-race pitter keeps its lap count but a pass caused by pit reordering would still pay.
- **Done criteria:** Headless editor scan exits cleanly. Smoke test passes. No new script errors.

## Phase 4 — RaceSimulator core

### [x] Session 4.1 — Pit entry/stop/service, wear depletion, queues, merge timer
- **Depends on:** Session 2.1, Session 3.1
- **Files to modify:**
  - `Scripts/Track/RaceSimulator.gd` (add pit logic throughout)
- **Tasks:**
  1. Add guide states handling: in `_step_guide`, skip mistake rolls and boost-risk rolls for `PIT_ENTRY` and `PIT_STOP` states (same as existing skip for `PIT_EXIT`/`MISTAKE`/`SPIN_RECOVERY` in `_update_overtaking` and the mistake/boost-risk blocks). In `_update_overtaking`, skip `PIT_ENTRY`/`PIT_STOP` karts (add to the existing `continue` condition alongside `PIT_EXIT`).
  2. Add wear depletion in `_step_guide` for racing states (CRUISE, FOLLOW, PASS_SETUP, PASS_COMMIT, REJOIN_LINE): deplete fuel by `configData fuel burn rate * guide_speed * delta / lap_length` scaled by class tank size; deplete tyre_condition by `configData tyre wear rate * guide_speed * delta * (1.0 + abs(slice.curvature) * 10.0) / lap_length` scaled by class tyre life. Clamp fuel to [0, 100], tyre_condition to [0, 100]. Use config values if available (simulator has no configData ref; read from a stored reference or hardcode defaults matching ConfigData). Actually, add a `config_data: ConfigData` export/field to RaceSimulator and have Track set it in _ready (Track already has configData).
  3. Add pit entry check: when a racing kart's `distance_along_track` is within `configData.pit_entry_check_distance` of 0 (just past start/finish) and it has not already been checked this lap, evaluate thresholds: if `fuel <= configData.fuel_trigger_threshold` OR `tyre_condition <= (100.0 - configData.tyre_wear_trigger)`, set `pit_services_needed` bitmask (bit 0 = fuel, bit 1 = tyres), set `state = PIT_ENTRY`, and add to the appropriate station queue(s).
  4. Add queue management fields: `_fuel_queue: Array[Kart]`, `_tyre_queue: Array[Kart]`, `_fuel_servicing: Kart` (or null), `_tyre_servicing: Kart` (or null), `_fuel_service_timer: float`, `_tyre_service_timer: float`.
  5. In `_step_guide`, handle `PIT_ENTRY` state: set `target_v = pit_lane_offset` (move to pit lane), `guide_speed = pit_lane_speed * configData.pit_lane_speed_factor`. When `absf(lateral_offset - pit_lane_offset) < 4.0` (reached pit lane), check if the first needed station is free; if free, pop from queue, set `_fuel_servicing` or `_tyre_servicing`, start service timer, transition to `PIT_STOP`. If station busy, set `guide_speed = 0.0` (wait in pit lane).
  6. In `_step_guide`, handle `PIT_STOP` state: set `guide_speed = 0.0`, `target_v = pit_lane_offset`. Decrement the active service timer(s). When a service timer reaches 0: mark that service done (set the corresponding bit in `pit_services_done`), clear the servicing kart, check if more services needed. If more services needed and the next station is free, start it immediately; otherwise stay in `PIT_STOP` and queue for the next station. If all services done: set `pit_merge_timer = configData.pit_merge_cooldown`, reset `pit_services_needed = 0`, `pit_services_done = 0`, refuel (`fuel = 100.0`) if fuel was serviced, reset `tyre_condition = 100.0` if tyres were serviced, transition to `PIT_EXIT`.
  7. Handle top-up mode: if `configData.service_mode == 1` (top-up), when servicing fuel and `tyre_condition <= configData.topup_floor`, also add tyres to `pit_services_needed`. When servicing tyres and `fuel <= configData.topup_floor`, also add fuel.
  8. In `_step_guide`, handle `PIT_EXIT` state: add `pit_merge_timer = maxf(0.0, pit_merge_timer - delta)` countdown for all karts (not just PIT_EXIT). The existing PIT_EXIT merge logic stays unchanged.
  9. Add fuel speed factor: in `_desired_speed` or `_eff_top_speed`, when `fuel < 30.0`, multiply by `clampf(fuel / 30.0, configData.empty_fuel_crawl_factor, 1.0)`. When `fuel <= 0.0`, kart crawls at `empty_fuel_crawl_factor` speed to pit entry.
  10. Add a `config_data: ConfigData` field to RaceSimulator. Track.gd sets it in `_ready`.
- **Done criteria:** Headless editor scan + smoke test exit cleanly with zero script errors. No new errors. Smoke test still prints all expected lines including `SMOKE ALL DONE`.

## Phase 5 — Track integration

### [x] Session 5.1 — Reset gauges on track switch; spawn karts full
- **Depends on:** Session 4.1
- **Files to modify:**
  - `Scripts/Track.gd` (reset gauges, set config_data on simulator)
- **Tasks:**
  1. In `Track._ready()`, after creating the simulator, set `simulator.config_data = configData`.
  2. In `_reset_karts_on_current_circuit()`, call `kart.reset_gauges()` for each kart (added in Session 2.1).
  3. In `_spawn_kart()`, ensure newly spawned karts have full gauges (they should via Kart.apply_vehicle_class defaults, but verify `reset_gauges()` is called after apply_vehicle_class).
- **Done criteria:** Headless editor scan + smoke test exit cleanly. Smoke test still prints all expected lines. No new script errors.

## Phase 6 — Visual check

### [~] Session 6.1 — VISUAL CHECK: pitstops working in the running game `[VISUAL CHECK]`
- **Depends on:** Session 5.1
- **Files to modify:** None (verification only)
- **Tasks:**
  1. Run the game in the editor (F5). Watch for ~5 minutes at 1x speed, then at 4x speed.
  2. Verify: (a) a worn kart visibly degrades before pitting (wide lines, smoke), (b) the kart peels into the pit lane and stops at a station rather than teleporting, (c) a queue is readable when two karts arrive together, (d) the kart merges back from the pit exit rather than reappearing, (e) no pass popup appears on a pit-reordered position change.
- **Done criteria:** Headless run passes (no new script errors). Tagged `[VISUAL CHECK]` — orchestrator marks `[~]`, not `[x]`.
- **Visual check (user, in the editor):** Run main scene; watch a kart wear down, peel into pits, stop, service, merge back. Confirm no pass popup on pit-reordered overtake. Confirm gauges are NOT visible on track (only conceptually in pit). Confirm no clutter from gauge bars during racing.

## Future improvements (not sessions)

- Spatial station geometry (fuel rig + tyre station positions in the pit lane) — deferred until visit histogram proves separation earns its keep.
- Crew animation and station art — deferred.
- Service-speed and extra-box upgrades — deferred (count first, speed later).
- Fuel sputter visual (amber puff) — deferred; tyre wear puffs cover the first build.
- Marshal board (HUD-forward diagnosis) — deferred; test whether world cues suffice at 4x first.
- Per-kart gauges visible in pit UI — deferred; progress bar above station is enough for first build.
- Queue hold vs release between stations — defaulting to hold; test with 3-4 karts.
- Wear rates on corner-complex circuits — all numbers are ellipse baselines; re-judge later.