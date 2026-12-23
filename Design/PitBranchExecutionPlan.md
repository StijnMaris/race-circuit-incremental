# Pit Upgrade Branch Build & Execution Plan

Breaks down the "Pit upgrade branch" section of
[PitstopDesign.md](PitstopDesign.md), [UpgradeTreeDesign.md](UpgradeTreeDesign.md)
and [GameVision.md](GameVision.md) into 7 sessions (each ~1–4 files). Any
future session can pick up the next unchecked item whose dependencies are
`[x]`, verify it, and check it off — only the orchestrator changes checkboxes.

Scope: fuel column (3 nodes), tyre column (3 nodes), multi-service bay
keystone (1 node) — global, one-shot, built on the existing pit sim.

## How to Use This Plan

1. Pick a session whose **Depends on** items are `[x]`. `[~]` does not count.
2. **Parallel sessions:** same `[PARALLEL GROUP]` tag = disjoint files, safe to
   run together. No tag = one at a time, in order.
3. **Verification after every session:** `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --editor --quit --path .` exits cleanly with zero script errors.
4. `[VISUAL CHECK]` sessions: clean headless run earns `[~]`; the user runs the
   game, looks at/presses the session's Visual check line, and confirms.
   Only then `[~]` → `[x]`.

### Status states

- `[ ]` — Not started, or verification failed and it needs fixing.
- `[~]` — Implemented and headless-clean, awaiting visual confirmation.
  Not finished; satisfies no `Depends on:`.
- `[x]` — Finished and verified (plus user visual confirmation if tagged).

## Dependency & Parallelism Map

```text
Phase 1: Pit sim — bays, multi-bay, service speed
  ├── [Session 1.1] Per-type bay servers + fixed stop slots  (RaceSimulator, SimPitstop, TrackDebugDrawer, diag_pitqueue) [PARALLEL GROUP A]
  │         │
  │         ▼
  ├── [Session 1.2] Multi-service bay, parallel both-service (RaceSimulator, SimPitstop) — Depends on: 1.1
  │         │
  │         ▼
  └── [Session 1.3] Service-time multiplier                  (RaceSimulator, SimPitstop) — Depends on: 1.2

Phase 2: Upgrade plumbing
  ├── [Session 2.1] Attribute types, signals, effect routing (GameEnums, GameEvents, UpgradeManager) [PARALLEL GROUP A] — Depends on: None
  │         │
  │         ├── [Session 2.2] Track.gd wiring               (Track.gd) — Depends on: 1.1, 1.2, 1.3, 2.1  [PARALLEL GROUP B]
  │         └── [Session 2.3] Seven pit tiles in database   (UpgradeDatabase.tres) — Depends on: 2.1   [PARALLEL GROUP B]
  │                   │
  ▼                   ▼
Phase 3: Verification + visible cue
  ├── [Session 3.1] Headless bay harness                    (Tests/diag_pit_bays.gd/.tscn) — Depends on: 1.1, 1.2, 1.3, 2.2, 2.3  [PARALLEL GROUP C]
  └── [Session 4.1] Service progress bars `[VISUAL CHECK]`  (PitServiceBars.gd, Track.gd) — Depends on: 1.1, 1.2, 1.3, 2.2  [PARALLEL GROUP C]
```

## Phase 1 — Pit sim: bays, multi-bay, service speed

### [x] Session 1.1 — Per-type bay servers + fixed stop slots `[PARALLEL GROUP A]`
- **Depends on:** None
- **Files to create:** None
- **Files to modify:**
  - `Scripts/Track/RaceSimulator.gd` (replace the single `_fuel_servicing` / `_tyre_servicing` / `_fuel_service_timer` / `_tyre_service_timer` fields with bay servers; add the public API below)
  - `Scripts/Track/Sim/SimPitstop.gd` (dispatch any parked kart to a free bay of its service type; fixed stop slot per kart)
  - `Scripts/Track/TrackDebugDrawer.gd` (lines 13–26: read the new accessors instead of `_fuel_servicing` / `_fuel_service_timer` / `_tyre_servicing` / `_tyre_service_timer`)
  - `Tests/diag_pitqueue.gd` (line 64: use `simulator.is_pit_service_active(kart, ...)` instead of `get("_fuel_servicing")`)
- **Tasks:**
  1. In `RaceSimulator.gd`, add bay state: `_pit_bay_count: Dictionary = {PIT_SERVICE_FUEL: 1, PIT_SERVICE_TYRES: 1}`, `_pit_service_time_mult: Dictionary = {PIT_SERVICE_FUEL: 1.0, PIT_SERVICE_TYRES: 1.0}`, and `_pit_servers: Array` where each entry is a Dictionary `{"kart": Kart, "services": int, "remaining": Dictionary, "multi": bool}`. Remove the four single-server fields.
  2. Keep `_fuel_queue` and `_tyre_queue` (FIFO per type) and `_pit_order` (lane order) as they are.
  3. Add a fixed stop slot per kart so a stop position never moves while a kart is being serviced: `_pit_slot_of: Dictionary` (Kart → int), assigned on lane entry to the lowest free slot index `0..pit_capacity()-1` and freed when the kart leaves the lane (`_finish_pit_stop` keeps the slot until the kart is in `PIT_EXIT` and has left the lane, or freed on `remove_kart`). `pit_stop_lane(kart)` returns `pit_box_distance - slot * PIT_QUEUE_SPACING` from `_pit_slot_of`.
  4. Dispatch rule in `_try_start_next_pit_service`: a kart may start a service when it is parked at its stop (`is_parked_at_stop(kart)`), is at the head of that type's queue (`_station_available`), and a bay of that type is free — no `_pit_slot(kart) != 0` restriction. So with the default 1 fuel + 1 tyre bay, a fuel kart in slot 0 and a tyre kart in slot 1 are serviced at the same time.
  5. Tick all servers in `_update_pit_stop`; on completion set the matching `pit_services_done` bit, free the server; `_finish_pit_stop` when `_remaining_pit_services(kart) == 0`. Update `_apply_topup_extra`, `_prune_pit_queues`, `try_pit_tap`, and `RaceSimulator.remove_kart` for the server list.
  6. Add the public API on `RaceSimulator` (forwarders to `_pit`): `add_pit_bays(service_bit: int, delta: int)`, `get_pit_bay_count(service_bit: int) -> int`, `is_pit_service_active(kart: Kart, service_bit: int) -> bool`, `get_pit_service_remaining(kart: Kart, service_bit: int) -> float` (−1.0 when inactive), `get_pit_service_progress(kart: Kart, service_bit: int) -> float` (0..1, 0 when inactive). `add_pit_bays` clamps the count to `1..pit_capacity()`.
- **Done criteria:** `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --editor --quit --path .` exits cleanly with zero script errors; `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/smoke_test.tscn` exits cleanly; `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/diag_pitqueue.tscn` exits cleanly and still shows pit stops completing (no karts stuck in PIT_STOP).

### [x] Session 1.2 — Multi-service bay, parallel both-service
- **Depends on:** Session 1.1
- **Files to create:** None
- **Files to modify:**
  - `Scripts/Track/RaceSimulator.gd` (add `_multi_bay_count: int = 0`, `add_multi_bays(delta: int)`, `get_multi_bay_count() -> int`; extend `_pit_servers` with `multi: true` entries)
  - `Scripts/Track/Sim/SimPitstop.gd` (dispatch to a free multi bay; both timers run at once)
- **Tasks:**
  1. `add_multi_bays(delta)` clamps `_multi_bay_count` to `0..1` (design: one keystone bay) and adds/removes one multi server entry.
  2. Dispatch: a both-needing kart at the head of both its type queues and parked at its stop, when a multi bay is free, gets both `PIT_SERVICE_FUEL` and `PIT_SERVICE_TYRES` assigned to the same multi server. `remaining` holds one timer per service; both tick in the same `_update_pit_stop` pass, so dwell is `max(fuel, tyre)` instead of `fuel + tyre`.
  3. A single-service kart may also use a free multi bay when no bay of its type is free (the bay "accepts any service").
  4. `is_pit_service_active`, `get_pit_service_remaining`, `get_pit_service_progress` must work for multi-bay services too (they read the server list, not per-type fields).
- **Done criteria:** `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --editor --quit --path .` exits cleanly with zero script errors; `smoke_test.tscn` exits cleanly. With `_multi_bay_count = 0` (default) behaviour is unchanged. The numeric check for the multi-bay path lands in Session 3.1.

### [x] Session 1.3 — Service-time multiplier
- **Depends on:** Session 1.2
- **Files to create:** None
- **Files to modify:**
  - `Scripts/Track/RaceSimulator.gd` (add `multiply_pit_service_time(service_bit: int, factor: float)`)
  - `Scripts/Track/Sim/SimPitstop.gd` (duration = config base time × multiplier when a service starts)
- **Tasks:**
  1. `multiply_pit_service_time(service_bit, factor)` multiplies `_pit_service_time_mult[service_bit]` by `factor`, clamped to `>= 0.05`.
  2. In `_start_pit_service` (and the multi-bay assignment in 1.2), set the server's `remaining` for that service to `_cfg_fuel_service_time()` / `_cfg_tyre_service_time()` × `_pit_service_time_mult[service_bit]`.
- **Done criteria:** `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --editor --quit --path .` exits cleanly with zero script errors; `smoke_test.tscn` exits cleanly. With multiplier 1.0 (default) dwell is unchanged (fuel 5.0 s, tyres 6.5 s from `ConfigData`); with 0.75 it is 3.75 s / 4.875 s, confirmed in Session 3.1.

## Phase 2 — Upgrade plumbing

### [x] Session 2.1 — Attribute types, signals, effect routing `[PARALLEL GROUP A]`
- **Depends on:** None
- **Files to create:** None
- **Files to modify:**
  - `Scripts/GameEnums.gd` (append to the end of `AttributeType`: `PIT_FUEL_BAYS`, `PIT_TYRE_BAYS`, `PIT_FUEL_SERVICE_TIME`, `PIT_TYRE_SERVICE_TIME`, `PIT_MULTI_BAYS` — append only, existing serialized ints must not shift)
  - `Scripts/GameEvents.gd` (add signals `PitBaysAdded(service_bit: int, delta: int)`, `PitMultiBaysAdded(delta: int)`, `PitServiceTimeMultiplied(service_bit: int, factor: float)`)
  - `Scripts/UpgradeManager.gd` (`ApplyEffect` branches for the five new attribute types)
- **Tasks:**
  1. Append the five enum values at the end of `AttributeType` (after `CAR_GRIP`).
  2. Add the three signals in `GameEvents.gd`.
  3. In `UpgradeManager.ApplyEffect`, add branches: `PIT_FUEL_BAYS` → `GameEvents.PitBaysAdded.emit(RaceSimulator.PIT_SERVICE_FUEL, int(effectValue))`; `PIT_TYRE_BAYS` → same with `PIT_SERVICE_TYRES`; `PIT_MULTI_BAYS` → `GameEvents.PitMultiBaysAdded.emit(int(effectValue))`; `PIT_FUEL_SERVICE_TIME` → `GameEvents.PitServiceTimeMultiplied.emit(RaceSimulator.PIT_SERVICE_FUEL, 1.0 + _effect_fraction(upgradeEffect))`; `PIT_TYRE_SERVICE_TIME` → same with `PIT_SERVICE_TYRES`. `PERCENT_ADD` with value −25 gives factor 0.75 (`_effect_fraction` divides by 100).
  4. Global only: if `targetClassId != &""` on any of these, `push_warning` and ignore (same pattern as existing branches).
- **Done criteria:** `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --editor --quit --path .` exits cleanly with zero script errors; `smoke_test.tscn` exits cleanly.

### [x] Session 2.2 — Track.gd wiring `[PARALLEL GROUP B]`
- **Depends on:** Session 1.1, Session 1.2, Session 1.3, Session 2.1
- **Files to create:** None
- **Files to modify:**
  - `Scripts/Track.gd` (connect the three new signals in `_ready`, add three one-line handlers)
- **Tasks:**
  1. In `_ready` next to the existing `GameEvents` connections (lines 149–157), connect `PitBaysAdded`, `PitMultiBaysAdded`, `PitServiceTimeMultiplied`.
  2. Add handlers: `_on_pit_bays_added(service_bit, delta)` → `simulator.add_pit_bays(service_bit, delta)`; `_on_pit_multi_bays_added(delta)` → `simulator.add_multi_bays(delta)`; `_on_pit_service_time_multiplied(service_bit, factor)` → `simulator.multiply_pit_service_time(service_bit, factor)`. Guard each with `if simulator == null: return`.
- **Done criteria:** `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --editor --quit --path .` exits cleanly with zero script errors; `smoke_test.tscn` exits cleanly.

### [x] Session 2.3 — Seven pit tiles in the upgrade database `[PARALLEL GROUP B]`
- **Depends on:** Session 2.1
- **Files to create:** None
- **Files to modify:**
  - `Resources/UpgradeDatabase.tres` (7 `UpgradeData` entries + 7 `UpgradeEffect` sub-resources)
- **Tasks:**
  1. Add one `UpgradeEffect` sub-resource per tile, all `targetClassId = &""` (global), all `maxLevel = 1`. Starting costs are **hypotheses** (tune in the pit test, per design):
     | saveID | displayName | baseCost | Effect (attributeType / operationType / valuePerLevel) | Prerequisite(s) |
     |---|---|---|---|---|
     | `PitFuelBay2` | Second Fuel Rig | 60 | `PIT_FUEL_BAYS` / `FLAT_ADD` / 1.0 | `BasePayStep` |
     | `PitFuelSpeed` | Fast Fuel Crew | 110 | `PIT_FUEL_SERVICE_TIME` / `PERCENT_ADD` / −25.0 | `PitFuelBay2` |
     | `PitFuelBay3` | Third Fuel Rig | 200 | `PIT_FUEL_BAYS` / `FLAT_ADD` / 1.0 | `PitFuelSpeed` |
     | `PitTyreBay2` | Second Tyre Crew | 60 | `PIT_TYRE_BAYS` / `FLAT_ADD` / 1.0 | `BasePayStep` |
     | `PitTyreSpeed` | Quick Tyre Change | 110 | `PIT_TYRE_SERVICE_TIME` / `PERCENT_ADD` / −25.0 | `PitTyreBay2` |
     | `PitTyreBay3` | Third Tyre Crew | 200 | `PIT_TYRE_BAYS` / `FLAT_ADD` / 1.0 | `PitTyreSpeed` |
     | `PitMultiBay` | Multi-Service Bay | 350 | `PIT_MULTI_BAYS` / `FLAT_ADD` / 1.0 | `PitFuelSpeed` AND `PitTyreSpeed` |
  2. Use the numeric `attributeType` values from the appended enum order (6 = `PIT_FUEL_BAYS`, 7 = `PIT_TYRE_BAYS`, 8 = `PIT_FUEL_SERVICE_TIME`, 9 = `PIT_TYRE_SERVICE_TIME`, 10 = `PIT_MULTI_BAYS`); `operationType` 0 = `FLAT_ADD`, 1 = `PERCENT_ADD`.
  3. Set `prerequisites` as `Array[ExtResource("2_32kba")]([SubResource(...)])`-style references to the prerequisite entries (`PitMultiBay` lists both `PitFuelSpeed` and `PitTyreSpeed`); reuse an existing icon `ExtResource` already in the file (e.g. the gauge icon) and give each a one-line `description`; set a placeholder `editorPosition` near the Global group (the computed tree layout does not use it).
- **Done criteria:** `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --editor --quit --path .` exits cleanly with zero script errors; `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/tree_layout_test.tscn` exits cleanly and positions all 7 new nodes with no errors.

## Phase 3 — Verification + visible cue

### [x] Session 3.1 — Headless bay harness `[PARALLEL GROUP C]`
- **Depends on:** Session 1.1, Session 1.2, Session 1.3, Session 2.2, Session 2.3
- **Files to create:**
  - `Tests/diag_pit_bays.gd`
  - `Tests/diag_pit_bays.tscn`
- **Files to modify:** None
- **Tasks:**
  1. Follow the `Tests/diag_pitqueue.gd` pattern: watchdog timer (150 s) that quits, instantiate `res://Scenes/main.tscn`, hide the menu, get `track.simulator`, `set_mistakes_enabled(false)`, spawn 4 karts via `_queue_pit_spawn`, force fuel and tyres low so visits need both.
  2. Run three configs and print one summary line each: (a) default 1 fuel + 1 tyre bay, (b) `add_pit_bays(FUEL, 1)` + `add_pit_bays(TYRES, 1)`, (c) default + `add_multi_bays(1)`. Record mean dwell of both-needing karts, mean queue wait per type, and the share of both-needing visits.
  3. Verify the purchase path: `GameEvents.CheatAddCurrency.emit(...)`, then `GameEvents.UpgradeRequested.emit(upgradeData)` for `PitFuelBay2`, `PitFuelSpeed`, `PitTyreBay2`, `PitTyreSpeed`, `PitMultiBay` (loaded from `UpgradeDatabase.tres`), and assert `get_pit_bay_count` / `get_multi_bay_count` changed as expected and `PitMultiBay` is refused before both speed nodes are owned.
  4. Verify the speed multiplier: after `PitFuelSpeed` + `PitTyreSpeed`, a both-needing kart's single-bay dwell is 3.75 + 4.875 s and the multi-bay dwell is 4.875 s (from ConfigData 5.0 / 6.5 s).
  5. Print a short summary and quit; exit cleanly on the watchdog too.
- **Done criteria:** `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/diag_pit_bays.tscn` exits cleanly with: default both-needing dwell ≈ 11.5 s (5.0 + 6.5); multi-bay dwell ≈ 6.5 s (max); 2 + 2 bays lower per-type queue wait vs 1 + 1 under 4 both-needing karts; purchase path sets fuel bays 2, tyre bays 2, multi bays 1; `PitMultiBay` blocked until both speed nodes are owned; multiplier values as in task 4.

### [~] Session 4.1 — Service progress bars `[VISUAL CHECK]` `[PARALLEL GROUP C]`
- **Depends on:** Session 1.1, Session 1.2, Session 1.3, Session 2.2
- **Files to create:**
  - `Scripts/PitServiceBars.gd`
- **Files to modify:**
  - `Scripts/Track.gd` (create and add the node in `_ready`, next to `pit_tap_ring` at line 125)
- **Tasks:**
  1. `class_name PitServiceBars extends Node2D` with `setup(simulator: RaceSimulator)`; follow `PitTapRing.gd` for world-space drawing and `_draw`/`queue_redraw` usage.
  2. Each frame, for every kart in `simulator.karts`, draw one small bar above the kart for each active service (`is_pit_service_active` / `get_pit_service_progress` for fuel and tyres). A both-needing kart on the multi bay shows two stacked bars filling together; a kart on a normal bay shows one.
  3. No bars on the track — only while a kart is being serviced in the pit (per design: gauges hidden on track).
- **Done criteria:** Headless run passes. Tagged `[VISUAL CHECK]` — orchestrator marks `[~]`, not `[x]`.
- **Visual check (user, in the editor):** cheat-buy the pit branch to the Multi-Service Bay, watch a both-needing kart at the pit: two bars fill together and its stop is visibly shorter (~6.5 s vs ~11.5 s); with two bays of a type, two karts are serviced at once, each with its own bar; no bars appear on karts driving on track.

## Open questions (confirm before building, not invented in tasks)

- **Lane slot stability:** the design calls a bay an abstract server, not a lane place, but karts park at spaced stop positions (`PIT_QUEUE_SPACING` 34.0). Session 1.1 gives each kart a fixed stop slot while it is in the lane so a stop position never moves under a kart being serviced. Confirm this physical reading (two bays = two karts parked at slots 0 and 1).
- **Bay count vs lane capacity:** `pit_capacity()` = `floor(pit_box_distance / PIT_QUEUE_SPACING) + 1` (e.g. 5 on a 140 m pit lane). Three bays per type plus the multi bay can exceed lane slots on short pit lanes; confirm whether the third bay is worth it there or whether `pit_box_distance` / `PIT_QUEUE_SPACING` should be tuned.
- **Tile costs** in Session 2.3 (60 / 110 / 200 / 350) are starting hypotheses, not decided numbers — tune in the pit test.
- **Tracker staleness:** `TODO.md` lines 102–103 still list "Automatic pit visits" and "Separate pit stations" as open, but the code in `SimPitstop.gd` / `RaceSimulator.gd` already implements them. Confirm they are done before building on them.

## Future improvements (not sessions)

- Repair and cleaning service types — candidates in `PitstopDesign.md`, not designed; each becomes a new column in the same branch, keystone gate becomes "depth in any two columns".
- Per-bay multi-service property (player picks which bay is the multi-service one) — revisit only if the single keystone bay is too small an effect to notice.
- Keystone payback measurement: share of both-needing visits from Session 3.1 feeds the "is the keystone worth its price" check in `PitstopDesign.md`; if both-visits are rare, cut it or convert it to queue smoothing.
- Repair/cleaning, pit-lane takings tuning and the per-bay UI are outside this plan.
