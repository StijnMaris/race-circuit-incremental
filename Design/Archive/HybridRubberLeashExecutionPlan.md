Superseded by the three-path cruise design (see `../ThreePathCruiseDesign.md`, decisions 2026-12-07): its continuous rubber-band racing line was replaced by 3 fixed cruise paths. Kept as the decision record for the road not taken; not live guidance.

# Hybrid Rubber-Leash Build & Execution Plan

This document breaks down the implementation of **[HybridRubberLeashDesign.md](HybridRubberLeashDesign.md)** and **[GameVision.md](../GameVision.md)** into **15 bite-sized sessions** (each ~1–2 files, 15–30 minutes of work).

Any future agent session can pick up the next unchecked item, complete it, verify it with a headless Godot run, and check it off.

---

## How to Use This Plan

1. **Pick a session** whose **Depends on** items are already checked `[x]` (a `[~]` session waiting for visual confirmation does not count — see **Status states** below).
2. **Parallel sessions:** Sessions marked with the same **`[PARALLEL GROUP]`** touch completely separate files and have no conflicts — they can be executed at the same time in parallel subagents or separate worktrees.
3. **Reuse & Archive rule:**
   - Reuse spline/curve math from `Scripts/Steering/WaypointPathGenerator.gd` and `Archive/Scripts/Steering/SteeringTrack.gd` where helpful.
   - Keep the existing Mugello `Path2D` curve and background (`Scenes/track.tscn`) first so karts are visibly racing right away; procedural track generation comes in Phase 5 after the racing feel is working.
   - Bridge existing economy/upgrades (`IncreaseCarAmount`, `IncreaseCarBaseSpeed`, `IncreaseCarSpeedMultipier`, `LapComplete`) first; archive old `Car.gd` once `Kart.gd` + `RaceSimulator.gd` replace it.
4. **Verification after every session:**
   Run headless in PowerShell to catch any parse or type errors:
   ```powershell
   & "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --editor --quit
   ```
   Use tabs-only indentation in all `.gd` files.
   If the session is tagged `[VISUAL CHECK]`, a clean headless run only earns `[~]` (see below). The user then runs the game in the editor, looks at / presses whatever the session's **Visual check** line names, and confirms it. Only then does the orchestrator change `[~]` to `[x]`, and only then do dependent sessions unlock.

### Status states (checkboxes)

- `[ ]` — Not started, or implemented but verification failed and it needs fixing.
- `[~]` — Implemented and headless-clean, but **waiting for visual confirmation. Not finished:** it does not satisfy `Depends on` for any other session.
- `[x]` — Finished and verified: headless-clean, plus — for sessions tagged `[VISUAL CHECK]` — confirmed by the user in the running game.

Only the orchestrator changes these, and a `[VISUAL CHECK]` session is never ticked straight from `[ ]` to `[x]` on a headless run alone.

---

## Dependency & Parallelism Map

```text
Phase 1: Foundation (All 3 run in parallel!)
  ├── [Session 1.1] Enums & Race Signals (GameEnums.gd, GameEvents.gd)
  ├── [Session 1.2] TrackSlice Data Class (Scripts/Track/TrackSlice.gd)
  └── [Session 1.3] VehicleClassData & Starter Classes (Scripts/Kart/VehicleClassData.gd + .tres)
            │
            ▼
Phase 2: Track Preparation & Kart Entity (Parallelizable in 2 tracks)
  ├── Track A (Circuit math):
  │     ├── [Session 2.1] CircuitBuilder: Curve Resampling, Edges & Curvature
  │     └── [Session 2.2] CircuitBuilder: 2-Pass Speed Profile, Racing Line & Pit Lane
  └── Track B (Kart entity):
        └── [Session 2.3] Kart Node & Data State (Scripts/Kart/Kart.gd + Scenes/Kart.tscn)
            │
            ▼
Phase 3: Core Hybrid Rubber-Leash Simulation (Sequential on Kart/RaceSimulator, Debug overlay in parallel)
  ├── [Session 3.1] RaceSimulator (60 Hz Sub-Step) + Basic 1D Guide + 2D Body Movement
  ├── [Session 3.2] Wire RaceSimulator into Track.gd, Pit Entry Merge & Bridge Existing Upgrades
  └── [Session 3.3] Track Debug Overlay (F1 toggle: edges, racing line, speed heat, leashes) [PARALLEL with 4.1, after 3.2]
            │
            ▼
Phase 4: Overtaking, Bumping & Spectacle Engine
  ├── [Session 4.1] Neighbor Sorting + 4-Phase Overtaking Brain (FOLLOW -> SETUP -> COMMIT -> REJOIN)
  ├── [Session 4.2] 2D Wheel-to-Wheel Avoidance, Hard Bumping & Off-Track Runoff Recovery (sequential: depends on 4.1 and edits the same RaceSimulator.gd)
  ├── [Session 4.3] Spectacle Engine: Corner-Entry Risk Roll, 5 Mistake Types & Capped Chain-Reaction Spins
  └── [Session 4.4] Visual Feedback (Slip-Angle Drift Smoke, Runoff Dirt) + Archive Legacy Car.gd
            │
            ▼
Phase 5: Procedural Circuit Generator (Can be built in parallel anytime after Phase 2!)
  ├── [Session 5.1] CircuitGenerator: Corner-Complex Building Blocks & Validation [PARALLEL anytime after 2.2]
  └── [Session 5.2] Procedural Track Polygon/Line Rendering & Layout Switcher
```

---

## Phase 1 — Foundation Data & Signals
> **Parallelism:** **Sessions 1.1, 1.2, and 1.3 can all run in parallel (`[PARALLEL GROUP A]`).** They touch completely separate files.

### [x] Session 1.1 — Race Enums & Decoupled Event Signals `[PARALLEL GROUP A]`
- **Depends on:** None
- **Files to modify:**
  - `Scripts/GameEnums.gd`
  - `Scripts/GameEvents.gd`
- **Tasks:**
  1. In `Scripts/GameEnums.gd`, add the new enums required by the design:
     - `CornerZone { STRAIGHT, ENTRY, APEX, EXIT }`
     - `GuideState { PIT_EXIT, CRUISE, FOLLOW, PASS_SETUP, PASS_COMMIT, REJOIN_LINE, MISTAKE, SPIN_RECOVERY }`
     - `SurfaceType { ASPHALT, KERB, RUNOFF }`
     - `MistakeType { NONE, DEEP_ENTRY, LOCKED_BRAKES, OVERSTEER_DRIFT, RUNNING_WIDE, SPINOUT }`
  2. In `Scripts/GameEvents.gd`, keep all existing upgrade/economy signals intact and add the decoupled race signals from Section 7.2 of the design:
     - `VehicleMergedFromPit(vehicle: Node2D)`
     - `LapCompleted(vehicle: Node2D)`
     - `OvertakeCompleted(passing_vehicle: Node2D, passed_vehicle: Node2D)`
     - `MistakeOccurred(vehicle: Node2D, mistake_type: GameEnums.MistakeType, corner_zone: GameEnums.CornerZone)`
     - `VehicleWentOffTrack(vehicle: Node2D)`
     - `VehicleBumped(vehicle_a: Node2D, vehicle_b: Node2D)`
     - `VehicleSpun(vehicle: Node2D, is_chain_reaction: bool)`
     - `VehicleRecovered(vehicle: Node2D)`
- **Done criteria:** Headless run exits cleanly with zero script errors.

---

### [x] Session 1.2 — `TrackSlice` Data Class `[PARALLEL GROUP A]`
- **Depends on:** None
- **Files to create:**
  - `Scripts/Track/TrackSlice.gd`
- **Tasks:**
  1. Create `class_name TrackSlice extends RefCounted`.
  2. Add typed properties matching Section 2.2 of `HybridRubberLeashDesign.md`:
     - `index: int = 0`
     - `u: float = 0.0` (distance from start/finish along centerline)
     - `center_pos: Vector2 = Vector2.ZERO`
     - `forward: Vector2 = Vector2.RIGHT`
     - `normal: Vector2 = Vector2.DOWN` (`-normal` = left/inside, `+normal` = right/outside)
     - `width_left: float = 32.0`
     - `width_right: float = 32.0`
     - `edge_left_pos: Vector2 = Vector2.ZERO`
     - `edge_right_pos: Vector2 = Vector2.ZERO`
     - `curvature: float = 0.0` (signed bend sharpness)
     - `racing_line_v: float = 0.0` (preferred lateral offset)
     - `usable_min_v: float = -26.0` / `usable_max_v: float = 26.0` (inner-bend compression bounds)
     - `target_speed: float = 300.0`
     - `corner_zone: int = 0` (`GameEnums.CornerZone`)
     - `corner_severity: float = 0.0`
     - `elevation_layer: int = 0` (`0` = ground, `1` = bridge)
  3. Add helper method `get_world_pos(v: float) -> Vector2` returning `center_pos + normal * v`.
- **Done criteria:** `Scripts/Track/TrackSlice.gd` parses cleanly in a headless run.

---

### [x] Session 1.3 — `VehicleClassData` Resource & Starter Presets `[PARALLEL GROUP A]`
- **Depends on:** None
- **Files to create:**
  - `Scripts/Kart/VehicleClassData.gd`
  - `Resources/Vehicles/RentalKart.tres`
  - `Resources/Vehicles/SportKart.tres`
  - `Resources/Vehicles/GTCar.tres`
  - `Resources/Vehicles/FormulaCar.tres`
- **Tasks:**
  1. Create `class_name VehicleClassData extends Resource` with `@export` properties from Section 3.1:
     - `class_id: StringName`
     - `display_name: String`
     - `top_speed: float = 220.0`
     - `acceleration: float = 140.0`
     - `braking: float = 220.0`
     - `grip: float = 8.0` (controls both cornering speed multiplier and how fast 2D `velocity` aligns with `heading`)
     - `turn_rate: float = 6.5` (radians/sec nose rotation cap)
     - `body_radius: float = 8.0`
     - `tint_color: Color = Color.WHITE`
  2. Create 3–4 `.tres` presets in `Resources/Vehicles/` with distinct profiles (e.g., Rental Kart = slower all-rounder; GT Car = high `top_speed`, heavier braking distance; Formula Car = high `grip`, high `braking`, high `top_speed`) so multi-class overtakes happen naturally.
- **Done criteria:** Resources load without error in a headless check.

---

## Phase 2 — Circuit Preparation & Kart Entity
> **Parallelism:**
> - **Track A (`Session 2.1` → `Session 2.2`)** builds `CircuitBuilder.gd`.
> - **Track B (`Session 2.3`)** builds `Kart.gd` and `Kart.tscn`.
> - **Track A and Track B can run in parallel (`[PARALLEL GROUP B]`).**

### [x] Session 2.1 — `CircuitBuilder` Part 1: Resampling, Normals, Edges & Curvature `[PARALLEL GROUP B - Track A]`
- **Depends on:** Session 1.2 (`TrackSlice.gd`)
- **Files to create:**
  - `Scripts/Track/CircuitBuilder.gd`
- **Tasks:**
  1. Create `class_name CircuitBuilder extends RefCounted`.
  2. Implement `static func build_from_curve(curve: Curve2D, slice_spacing: float = 10.0, default_width_left: float = 30.0, default_width_right: float = 30.0, xform: Transform2D = Transform2D.IDENTITY) -> Dictionary`:
     - Resample the closed loop at uniform `slice_spacing` intervals (`u = 0` to `lap_length`).
     - Apply `xform` so the existing `Path2D` transform in `Scenes/track.tscn` maps accurately to world coordinates.
     - Compute `forward` (normalized tangent between adjacent points) and `normal` (`Vector2(-forward.y, forward.x)`).
     - Compute `edge_left_pos = center_pos - normal * width_left` and `edge_right_pos = center_pos + normal * width_right`.
     - Compute signed `curvature` at each slice from the signed angle change between incoming and outgoing segment directions divided by `slice_spacing` (recouping the angle math from `Car.CalculateCornerSpeedLimit`).
     - Return a dictionary or light container holding `slices: Array[TrackSlice]` and `lap_length: float`.
- **Done criteria:** Headless run passes.

---

### [x] Session 2.2 — `CircuitBuilder` Part 2: 2-Pass Speed Profile, Racing Line & Pit Lane `[PARALLEL GROUP B - Track A]`
- **Depends on:** Session 1.1, Session 2.1
- **Files to modify:**
  - `Scripts/Track/CircuitBuilder.gd`
- **Tasks:**
  1. **Corner Zones & Inner-Bend Compression (Section 2.4):**
	 - Classify each slice's `corner_zone` (`STRAIGHT`, `ENTRY`, `APEX`, `EXIT`) and `corner_severity` from `abs(curvature)`.
	 - Clamp `usable_min_v` / `usable_max_v` on the inside of tight bends so perpendicular normals don't pinch karts together.
     - Compute `racing_line_v` (swing outside before `ENTRY`, clip inside at `APEX`, swing outside at `EXIT`) and smooth `racing_line_v` with a moving-average pass over the closed loop.
  2. **Two-Pass Speed Profile (Section 2.5):**
     - Pass 1 (Raw curvature): `raw_speed = sqrt(reference_grip / max(abs(curvature), 0.0005))` clamped to a max reference speed.
     - Pass 2 (Backward braking pass): Walk backward around the loop (wrapping around index `0`) so each slice lowers its `target_speed` early enough to brake into upcoming slow slices (`v_prev = sqrt(v_next^2 + 2 * ref_braking * slice_spacing)`).
     - Pass 3 (Forward acceleration pass): Smooth exit speeds walking forward.
  3. **Pit Merge Configuration (Section 2.3):**
     - Store `pit_lane_v = default_width_right + 24.0` and `pit_merge_u = min(lap_length * 0.12, 180.0)` in the returned circuit data.
- **Done criteria:** Headless run passes.

---

### [x] Session 2.3 — `Kart` Scene & State Container `[PARALLEL GROUP B - Track B]`
- **Depends on:** Session 1.1, Session 1.3
- **Files to create:**
  - `Scripts/Kart/Kart.gd`
  - `Scenes/Kart.tscn`
- **Tasks:**
  1. Create `class_name Kart extends Node2D` in `Scripts/Kart/Kart.gd`:
     - **Stats & Traits (Section 3.1):** `vehicle_class: VehicleClassData`, plus runtime stats (`top_speed`, `acceleration`, `braking`, `grip`, `turn_rate`), global upgrade multipliers, and per-driver randomized traits (`corner_confidence: float`, `aggression: float`, `consistency: float`, `defensive_tendency: float`) rolled in `roll_driver_traits()`.
     - **1D Guide State (Section 3.2):** `u: float`, `v: float`, `target_v: float`, `guide_speed: float`, `state: GameEnums.GuideState`, `pass_target: Kart = null`, `chosen_pass_side: float = 0.0`, `elevation_layer: int = 0`.
     - **2D Body State (Section 3.3):** `velocity: Vector2`, `heading: float`, `slip_angle: float`, `body_u: float`, `body_v: float`, `current_slice_index: int`, `surface: GameEnums.SurfaceType`, `laps_completed: int = 0`.
     - **Timers:** `bump_grip_timer: float = 0.0`, `mistake_timer: float = 0.0`, `mistake_cooldown: float = 0.0`, `spin_incident_id: int = -1`.
  2. Create `Scenes/Kart.tscn` with root `Node2D` (`Kart.gd`) and a child `Sprite2D` using `res://Content/Temp/f1_pixel.png` (modulated by `vehicle_class.tint_color`).
- **Done criteria:** `Scenes/Kart.tscn` and `Scripts/Kart/Kart.gd` load cleanly in a headless run.

---

## Phase 3 — Core Hybrid Rubber-Leash Simulation (1D Brain + 2D Body)

### [x] Session 3.1 — `RaceSimulator`: Fixed 60 Hz Sub-Step, Elastic Leash & 2D Drift Body
- **Depends on:** Session 2.2, Session 2.3
- **Files to create:**
  - `Scripts/Track/RaceSimulator.gd`
- **Tasks:**
  1. Create `class_name RaceSimulator extends Node2D` with fixed timestep accumulator:
     - `const FIXED_DT: float = 1.0 / 60.0`
     - `@export var time_scale: float = 1.0` (`1x`, `2x`, `4x` support via multiple `FIXED_DT` steps per `_process`).
     - Keep the active karts in a typed `Array[Kart]` (for example `karts`) and provide a clearly named registration method such as `add_kart(kart: Kart) -> void`, so `Track.gd` in Session 3.2 can spawn/register karts without having to edit this file later.
  2. Implement slice lookup helpers on the prepared `Array[TrackSlice]`:
     - `get_slice_at_u(u: float) -> TrackSlice` (fast O(1) index lookup `int(posmod(u, lap_length) / slice_spacing)`).
  3. Implement **Step 1: Basic 1D Guide update (Section 4.1 & 4.2):**
     - Compute `guide_world_pos` from `(kart.u, kart.v)`.
     - **Elastic leash:** Measure 2D distance `kart.position.distance_to(guide_world_pos)`. Target lookahead is `clampf(kart.velocity.length() * 0.35, 35.0, 85.0)`. If distance exceeds `max_leash_length` (`95.0 px`), throttle down or pause `guide_speed` so the 2D body always catches up.
     - Advance `kart.u` by `kart.guide_speed * FIXED_DT`, wrapping at `lap_length` and emitting `GameEvents.LapCompleted.emit(kart)` when crossing `lap_length`.
	 - Move `kart.v` smoothly toward `kart.target_v` (defaulting to lookahead slice's `racing_line_v`).
  4. Implement **Step 2: 2D Vehicle Body update (Section 5.1 & 5.2):**
	 - Steer `kart.heading` toward `guide_world_pos` capped by `kart.turn_rate * FIXED_DT`.
	 - Compute `desired_vel = Vector2.from_angle(kart.heading) * desired_speed`.
	 - Blend longitudinal speed using `acceleration` / `braking` and lateral direction using `effective_grip * FIXED_DT`.
	 - Update `kart.position += kart.velocity * FIXED_DT`, `kart.rotation = kart.heading`, and `kart.slip_angle = wrapf(kart.velocity.angle() - kart.heading, -PI, PI)`.
- **Done criteria:** Headless run passes.

---

### [x] Session 3.2 — Wire `RaceSimulator` into `Track.gd`, Pit-Exit Spawn & Bridge Existing Upgrades `[VISUAL CHECK]`
- **Depends on:** Session 3.1
- **Files to modify:**
  - `Scripts/Track.gd`
  - `Scenes/track.tscn` (if needed)
- **Tasks:**
  1. In `Scripts/Track.gd`:
	 - Build the circuit slices from `trackPath2D.curve` (with `trackPath2D.transform`) using `CircuitBuilder.build_from_curve(...)`.
	 - Instantiate `RaceSimulator` as a child node and pass it the prepared circuit data. Read `RaceSimulator.gd` first and use the kart registration method it defines (Session 3.1) to spawn/register karts; do not edit `RaceSimulator.gd` from this session — report back if the needed API is missing.
	 - Implement **Pit-Lane Entry Merge (Section 2.3):** When spawning a new kart (at start or via `GameEvents.IncreaseCarAmount`), place it at `u = 0, v = pit_lane_v` in `GuideState.PIT_EXIT` (or on grid at start), advance it to `pit_merge_u`, blend `target_v` onto the track, and emit `GameEvents.VehicleMergedFromPit`.
	 - When `OnIncreaseCarAmount` spawns karts, cycle or roll across the starter `VehicleClassData` presets (`RentalKart`, `SportKart`, `GTCar`, `FormulaCar`) so multi-class speed/grip differences exist immediately.
  2. **Remove the old `Car` path from `Track.gd` completely (required, not optional):**
	 - Spawn instances of `Scenes/Kart.tscn`, not `Car`. Delete/replace the old car-spawning code: `cars: Array[Car]`, `SpawnCar(...) -> Car`, `Car.new()`, the `PathFollow2D`/route-based car movement, and `car.LapCompleted.connect(...)`.
	 - Remove the old racing-line toggle on `F1`: delete the `KEY_F1` branch and `SwitchLineMode()` (it respawns old cars), plus waypoint-only helpers that only served the old cars (`useWaypointLine`, `waypointLine`, `CreateCarRoute*`, `UpdateDebugLine`/`debugLine`) if they become unused.
	 - End state: searching `Track.gd` finds no reference to the old `Car` class (for example `Array[Car]`, `Car.new()`, `-> Car`). Signal names such as `IncreaseCarAmount` do not count as `Car` class references. Session 4.4 re-checks this before archiving `Car.gd`.
  3. Bridge existing signals so nothing in the current game breaks:
	 - Connect `GameEvents.LapCompleted` in `Track.gd` to emit `LapComplete.emit(kart.laps_completed)` so `Economy.OnTrackLapComplete` and `main.gd` continue awarding money per lap.
	 - Connect `GameEvents.IncreaseCarBaseSpeed`, `GameEvents.IncreaseCarSpeedMultipier`, and the click-boost button (`OnTextureButtonPressed`) to update active karts in `RaceSimulator`.
- **Done criteria:** Headless run passes and `Track.gd` no longer references the old `Car` class. Because this session is tagged `[VISUAL CHECK]`, the orchestrator then marks it `[~]`, not `[x]`.
- **Visual check (user, in the editor):** Run the main scene — karts spawn, follow the racing line around the Mugello curve with 2D drift, merge in from the pit lane, and money goes up each lap.

---

### [x] Session 3.3 — Track & Leash Debug Overlay (`F1` Toggle) `[PARALLEL with Session 4.1]` `[VISUAL CHECK]`
- **Depends on:** Session 3.2
- **Files to create / modify:**
  - `Scripts/Track/TrackDebugDrawer.gd`
  - `Scripts/Track.gd`
  - `Scripts/main.gd` (one line only: the `CheatMoneyKey` constant — see Task 2)
- **Tasks:**
  1. Create `class_name TrackDebugDrawer extends Node2D` that uses `_draw()` when visible:
	 - Draw inner and outer track edges (`edge_left_pos`, `edge_right_pos`).
	 - Draw the computed `racing_line_v` curve color-coded by slice `target_speed` (green = fast straight, yellow = medium, red = heavy braking apex).
	 - For each active `Kart`, draw a thin line from `kart.position` (2D Body) to its `guide_world_pos` (1D Brain) so you can visually watch the rubber leash and overtaking lanes in action.
  2. **Keys — do all three together in this session** (so no key ever does two jobs):
	 - `KEY_F1` toggles `TrackDebugDrawer.visible`. The old `F1` racing-line toggle (`SwitchLineMode`) should already have been removed in Session 3.2; if it is still present, remove that `F1` handler here — never leave both handlers on `F1`.
	 - `KEY_F2` cycles simulation speed (`1x` → `2x` → `4x`) via `RaceSimulator.time_scale`.
	 - Move the money cheat off `F2`: in `Scripts/main.gd`, change `CheatMoneyKey` from `KEY_F2` to `KEY_F4`. Keep the cheat flowing through `GameEvents.CheatAddCurrency` and do not edit `Economy.gd`. Before changing it, search the active code for `KEY_*` usages; if `F4` is somehow taken by then, report it instead of guessing another key.
- **Done criteria:** Headless run passes. Because this session is tagged `[VISUAL CHECK]`, the orchestrator then marks it `[~]`, not `[x]`.
- **Visual check (user, in the editor):** Press `F1` — corridor/racing-line/leash overlay toggles. Press `F2` — simulation cycles `1x/2x/4x` and does **not** add money. Press `F4` — money goes up (the cheat still works).

---

## Phase 4 — Overtaking, Wheel Bumping & Spectacle Engine

### [x] Session 4.1 — Neighbor Sorting & 4-Phase Overtaking Brain `[VISUAL CHECK]`
- **Depends on:** Session 3.2
- **Files to modify:**
  - `Scripts/Track/RaceSimulator.gd`
- **Tasks:**
  1. **Sort by `u` once per tick (Section 4):**
	 - At the start of each fixed 60 Hz step, sort active karts by `u` and provide a helper `get_nearby_karts(kart: Kart, window: int = 4) -> Array[Kart]` that wraps around index `0` and filters by `elevation_layer`.
  2. **Implement 4-Phase Overtaking (Section 4.3):**
	 - Detect slower leader ahead within interaction distance (`u` gap `< 70 px` + closing-speed margin) whose lateral `v` overlaps within `1.2` kart widths.
	 - **`FOLLOW`:** Match leader speed smoothly while evaluating lanes.
	 - **`PASS_SETUP`:** Score left (`inside`/`outside`) vs right lane around leader based on:
	   1. Available asphalt room within `[usable_min_v, usable_max_v]`.
	   2. Upcoming corner direction (prefer inside before `ENTRY` braking zones, enhanced by driver `aggression`).
	   3. Free space (no third kart blocking that lane).
	   Set `target_v` to chosen lane.
	 - **`PASS_COMMIT`:** Once overlapping longitudinally along `u`, lock `chosen_pass_side` so the passer never flip-flops mid-pass. Hold side-by-side lanes through the corner.
	 - **`REJOIN_LINE`:** Once cleanly ahead (`u` gap `> 1.5` kart lengths), emit `GameEvents.OvertakeCompleted.emit(kart, passed_kart)`, clear `pass_target`, and blend `target_v` back to `racing_line_v`.
  3. **Leader Defense & Multi-Class Yielding:**
	 - Same-class leader shifts `target_v` modestly toward the inside line proportional to `defensive_tendency` before the follower reaches `PASS_COMMIT`.
	 - Slower class being lapped holds a predictable line.
- **Done criteria:** Headless run passes. Because this session is tagged `[VISUAL CHECK]`, the orchestrator then marks it `[~]`, not `[x]`.
- **Visual check (user, in the editor):** Watch a race — faster karts and higher-tier classes cleanly set up inside/outside passes, hold side-by-side through turns, and complete overtakes without jitter or flip-flopping lanes.

---

### [x] Session 4.2 — 2D Wheel-to-Wheel Avoidance, Hard Bumping & Local Corridor Runoff Check `[VISUAL CHECK]`
- **Depends on:** Session 4.1
- **Files to modify:**
  - `Scripts/Track/RaceSimulator.gd`
- **Tasks:**
  1. **Wheel-to-Wheel Avoidance & Hard Bumping (Section 5.3):**
	 - Against the 3–5 sorted `u` neighbors on the same `elevation_layer`:
	 - **Soft avoidance (`distance < 26 px`):** Add a gentle steering angle bias away from the neighbor so side-by-side karts leave racing room.
	 - **Hard wheel-bump (`distance < 15 px`):** Push `position` apart so sprites never overlap, apply a 2D velocity impulse along the contact normal (`velocity += bump_normal * bump_force`), set `bump_grip_timer = 0.25` (reducing `effective_grip` momentarily), and emit `GameEvents.VehicleBumped.emit(kart_a, kart_b)`.
  2. **Local Corridor & Off-Track Check (Section 5.4):**
	 - Project `kart.position` onto the nearest slice within `±5` slices of the Guide's current slice index (never searches globally, so nearby track sections never confuse it).
     - Compute `body_v = (kart.position - slice.center_pos).dot(slice.normal)`.
     - Set `kart.surface`:
       - Inside `[-width_left + 4, +width_right - 4]`: `ASPHALT`.
       - Within `4 px` of either edge: `KERB`.
       - Beyond `-width_left` or `+width_right` (when not in `PIT_EXIT`): `RUNOFF`. Multiply `effective_grip` by `0.55`, cap speed by `-35%`, and emit `GameEvents.VehicleWentOffTrack.emit(kart)` on transition.
- **Done criteria:** Headless run passes. Because this session is tagged `[VISUAL CHECK]`, the orchestrator then marks it `[~]`, not `[x]`.
- **Visual check (user, in the editor):** Watch a race — karts never overlap sprites, rub wheels in tight corners, and recover smoothly when pushed onto `KERB` or `RUNOFF`.

---

### [x] Session 4.3 — Spectacle Engine: Corner-Entry Risk Roll, 5 Mistake Types & Capped Pileups `[VISUAL CHECK]`
- **Depends on:** Session 4.2
- **Files to modify:**
  - `Scripts/Track/RaceSimulator.gd`
- **Tasks:**
  1. **Corner-Entry Risk Roll (Section 6.1):**
	 - When a kart's Guide enters a corner `ENTRY` slice (and `mistake_cooldown <= 0.0`), roll a mistake chance based on `slice.corner_severity`, `(1.0 - kart.consistency)`, and extra pressure if in `FOLLOW` or `PASS_COMMIT`.
  2. **Implement the 5 Mistake Types driven by 2D momentum (Section 6.1 table):**
	 - `DEEP_ENTRY`: Delay braking speed drop by `0.3s` so the 2D body enters too hot, drifts wide past the apex, and opens the inside line for an undercut pass.
	 - `LOCKED_BRAKES`: Drop `turn_rate` and `effective_grip` by `60%` for `0.35s` at turn-in.
	 - `OVERSTEER_DRIFT`: Drop lateral `effective_grip` by `45%` from `APEX` to `EXIT` while keeping speed up (`slip_angle` spikes to `25°–40°`).
	 - `RUNNING_WIDE`: Push `target_v` beyond the outer edge on exit + drop `effective_grip` so momentum carries the kart into `RUNOFF`.
	 - `SPINOUT`: Lock steering for `1.2s` in `GuideState.SPIN_RECOVERY`, apply heavy velocity drag, spin `heading` by `360°+`, and pause the Guide on the leash until the spin finishes.
	 - Emit `GameEvents.MistakeOccurred` / `GameEvents.VehicleSpun` / `GameEvents.VehicleRecovered`.
  3. **Spun-Out Vehicles & Capped Chain-Reaction Pileups (Section 6.2):**
	 - Oncoming Guides within `90 px` behind a `SPIN_RECOVERY` kart immediately trigger `PASS_SETUP` away from the wreck's `body_v`.
     - If an oncoming kart still clips the spun kart (`distance < 15 px`), roll `secondary_spin_chance` (`25%`), capped at **max 3 vehicles per incident** (`spin_incident_id` counter) so pileups are exciting but never block the track permanently.
- **Done criteria:** Headless run passes. Because this session is tagged `[VISUAL CHECK]`, the orchestrator then marks it `[~]`, not `[x]`.
- **Visual check (user, in the editor):** Watch a race for a while — occasional late-braking deep entries, wide slides into the grass, and dramatic 1–3 car spinouts that oncoming traffic swerves around (and the track never stays blocked).

---

### [x] Session 4.4 — Visual Polish (Drift Smoke & Runoff Dirt) + Archive Legacy `Car.gd` `[VISUAL CHECK]`
- **Depends on:** Session 4.3
- **Files to modify / move:**
  - `Scripts/Kart/Kart.gd`
  - `Scenes/Kart.tscn`
  - `Scripts/Track.gd` (only to remove leftover old-`Car` references if the check in Task 2 finds any)
  - Move `Scripts/Steering/Car.gd` (and `Car.gd.uid`) → `Archive/Scripts/Steering/`
- **Tasks:**
  1. In `Kart.gd` / `Kart.tscn`, add lightweight visual feedback driven by `slip_angle` and `surface`:
     - Show tire smoke / skid trail (`CPUParticles2D` or trailing `Line2D`) when `abs(slip_angle) > deg_to_rad(14.0)` or during `LOCKED_BRAKES` / `SPIN_RECOVERY`.
     - Show grass/dirt puffs when `surface == GameEnums.SurfaceType.RUNOFF`.
  2. **Make sure no active references to the old `Car` class remain, then archive it:** Search all active (non-`Archive/`) `.gd` and `.tscn` files for old-`Car` class usages (for example `Array[Car]`, `Car.new()`, `-> Car`, `car.LapCompleted`). Session 3.2 should already have removed them from `Track.gd` — this is the safety re-check. If any remain in `Track.gd`, remove only those leftover references here (this session is allowed to edit `Track.gd` for that). If references remain in any other file, or removing them would change `Kart`/`RaceSimulator` behaviour, stop and report blocked instead of guessing. Only after the search comes back clean, move `Scripts/Steering/Car.gd` to `Archive/Scripts/Steering/Car.gd`. (Keep `WaypointPathGenerator.gd` if used by `CircuitGenerator`, or archive it once `CircuitGenerator` recoups its Catmull-Rom math.)
- **Done criteria:** Headless run passes with zero missing-script warnings, and no active file references the old `Car` class. Because this session is tagged `[VISUAL CHECK]`, the orchestrator then marks it `[~]`, not `[x]`.
- **Visual check (user, in the editor):** Drift smoke / skid trails appear in hard corners and mistakes, grass/dirt puffs appear on `RUNOFF`, and nothing looks broken after `Car.gd` is archived.

---

## Phase 5 — Copyright-Safe Procedural Circuit Generator
> **Parallelism:** **`Session 5.1` only depends on `Session 2.2` (`CircuitBuilder.gd`)** and can be built in parallel with Phase 3 or Phase 4!

### [x] Session 5.1 — `CircuitGenerator`: Corner-Complex Building Blocks & Validation `[PARALLEL anytime after Session 2.2]`
- **Depends on:** Session 2.2
- **Files to create:**
  - `Scripts/Track/CircuitGenerator.gd`
- **Tasks:**
  1. Create `class_name CircuitGenerator extends RefCounted` implementing Section 2.1 & 2.6:
     - Define modular **Corner Complex** generators (relative local control points + width rules):
       1. `FAST_ESSES` (flowing left-right-left S-curves)
       2. `STRAIGHT_CHICANE` (long full-throttle straight into heavy-braking left-right flick)
       3. `HAIRPIN_COMPLEX` (heavy braking 180° hairpin into long acceleration zone)
       4. `DOUBLE_APEX_CAROUSEL` (long sweeping curve that tightens/opens)
       5. `SWEEPER_BEND` (medium-speed linking turn)
     - Arrange 4–7 complexes around a closed loop inside the viewport bounds (`1152x648` with margins), connect them smoothly using closed Catmull-Rom spline interpolation (recouped from `WaypointPathGenerator.SampleCatmullRom` and `SteeringTrack.CreateClosedCurve`), and pass the resulting `Curve2D` + per-slice width rules to `CircuitBuilder`.
  2. **Automated Circuit Validation (Section 2.6):**
     - Check generated slices for self-overlapping corridors on the same `elevation_layer` or bends tighter than usable width, and relax control points or regenerate if invalid.
- **Done criteria:** `CircuitGenerator.generate_circuit(seed_val)` returns a valid, smooth closed-loop circuit ready for `RaceSimulator`.

---

### [x] Session 5.2 — Procedural Track Renderer & Layout Switcher `[VISUAL CHECK]`
- **Depends on:** Session 3.2, Session 5.1
- **Files to create / modify:**
  - `Scripts/Track/ProceduralTrackRenderer.gd`
  - `Scripts/Track.gd`
- **Tasks:**
  1. Create `class_name ProceduralTrackRenderer extends Node2D` that renders any prepared circuit directly from `Array[TrackSlice]`:
     - Draw runoff background, outer/inner kerbs, asphalt ribbon (using `edge_left_pos` and `edge_right_pos`), start/finish checker line at `u = 0`, and the pit-exit lane alongside `[0, pit_merge_u]`.
  2. In `Scripts/Track.gd`:
     - Add an `@export var use_procedural_circuit: bool = false` toggle and a keybind (`KEY_F3`) to generate a fresh procedural circuit on the fly, rebuild slices via `CircuitBuilder`, redraw via `ProceduralTrackRenderer`, and reset/re-merge active karts onto the new circuit.
- **Done criteria:** Headless run passes. Because this session is tagged `[VISUAL CHECK]`, the orchestrator then marks it `[~]`, not `[x]`.
- **Visual check (user, in the editor):** Press `F3` (or enable `use_procedural_circuit`) — a brand-new corner-complex circuit is generated and rendered (asphalt/kerbs/pit-lane), and all karts immediately race, overtake, and drift on the new layout.

---

## Phase 6 — Tuning Pass (added after Session 4.3 playtest)

> **Origin:** Sessions 3.2–5.2 playtests + debug-overlay screenshots. Karts weave because the racing line snakes (noisy curvature → flipping corner zones → ±2-slice smoothing too weak), and the Mugello top-left hairpin (u≈469, pos≈(120,163)) measures a 14px minimum radius where debug edges fold. These sessions are **not** required to finish the original 15-session plan; they fix feel.

### [x] Session 6.1 — Smooth the Line: Curvature + Racing-Line Smoothing
- **Depends on:** Session 4.3 (can run any time; do after 4.4 so visuals exist to judge against)
- **Files to modify:**
  - `Scripts/Track/CircuitBuilder.gd`
  - `Scripts/Track.gd` (Mugello widths only)
- **Tasks:**
  1. Add a wrapped moving-average smoothing pass over slice `curvature` (window ±4 slices) **before** corner-zone classification; store the smoothed value back into `slice.curvature` and derive `corner_severity` from it. The speed profile then also runs on smoothed curvature (fewer target-speed wobbles).
  2. Round the resampled centerline with one wrapped moving-average pass (window ±1, i.e. 3 points) over `center_pos` **before** computing forward/normal/edges, so a single-slice cusp (Mugello: 14px radius at u≈469) widens to a sane radius while straights (linear points) are unchanged. Recompute edges from smoothed centers. (Alternative considered: hand-editing the `track.tscn` control points at that hairpin — builder smoothing is preferred, it also tames procedural kinks.)
  3. Widen racing-line smoothing: moving average window ±8 slices, 3 passes, re-clamping to usable bounds after each pass; scale ENTRY/EXIT raw offsets by `corner_severity`-derived factor so minor bends barely move the line.
  4. Clamp `racing_line_v` magnitude additionally by local bend radius: `max_offset = min(usable_bound_on_that_side, maxf(6.0, radius * 0.45))` so the guide point can't whip around inside tight bends.
  5. In `Track.gd._build_mugello_circuit`, narrow the Mugello corridor from 30/30 to 22/22 so debug edges sit on the painted asphalt (~44px road) instead of out on the grass. (Pit lane offset derives from `width_right`, so it follows automatically.)
- **Done criteria:** Headless run passes; numeric check shows max per-slice `|Δracing_line_v|` and min bend radius both improved vs the pre-tuning baseline (record before/after numbers in the session report); F1 overlay racing line no longer snakes on straights.

---

### [x] Session 6.2 — Procedural Robustness: Gentler Profiles, Spike Validation, Ribbon Joints
- **Depends on:** Session 5.2
- **Files to modify:**
  - `Scripts/Track/CircuitGenerator.gd`
  - `Scripts/Track/ProceduralTrackRenderer.gd`
- **Tasks:**
  1. Gentler corner-complex profiles: `HAIRPIN_COMPLEX` dip 0.55 → ~0.72, `STRAIGHT_CHICANE` dip 0.80 → ~0.86, `DOUBLE_APEX_CAROUSEL` 0.80 → ~0.85; reduce harmonic wobble amplitudes (a1/a2 ≤ 0.06 → ≤ 0.03).
  2. Validation (`_validate`, Section 2.6): also reject circuits whose built slices contain `abs(curvature) > 0.035` (radius < ~28px — spline overshoot spikes) anywhere, and raise the non-adjacent self-proximity threshold from 36px to 52px. The existing retry loop (8 attempts) then selects smoother seeds.
  3. Renderer joints: after drawing each thick-line ribbon segment (runoff and asphalt), also `draw_circle` at the segment's ribbon-center point with radius = half the ribbon width, so joints on curves fill in instead of leaving scalloped "teeth".
- **Done criteria:** Headless passes; runtime check over ~20 seeds shows all generated circuits valid with no curvature spikes and no polygon/line errors in the renderer; F3 layouts still vary (non-ellipse base-loop redesign deliberately deferred).

---

### [x] Session 6.3 — Visibility & Input Fixes: Pit-Merge Sightline, Procedural Boost
- **Depends on:** Session 6.1 (independent in principle; sequenced one-by-one after 6.2)
- **Files to modify:**
  - `Scripts/Track.gd` (menu visibility is read from the sibling `UpgradesMenu` control; no `UpgradesMenu.gd` change needed)
- **Tasks:**
  1. **Delay pit spawns until the upgrades menu is closed** (chosen over auto-closing the menu, which would interrupt multi-buy shopping): `Track.gd` keeps a pending-spawn count; `OnIncreaseCarAmount` increments it instead of spawning immediately **while the menu is visible** (resolve the `UpgradesMenu` control as a sibling under the main scene root; if absent — track scene standalone — spawn immediately as today). A timer/`_process` check spawns one queued kart per ~0.7s once the menu is hidden. **Caution (noted by user, revisit properly later):** if the player keeps the menu open a long time, the bought kart silently doesn't appear yet — confusing. Long-term fix TBD (e.g. a "kart waiting in pits" indicator, or a max delay after which it spawns anyway); for now the delay is the lesser evil and the player closing the menu is the natural trigger.
  2. Rapid purchases while the menu is closed still funnel through the same pending queue (one spawn per ~0.7s), so karts never stack on the same pit spot.
  3. Restore click-boost in procedural mode: instead of `visible = false` on the background `TextureButton`, keep it visible with `modulate.a = 0` and its texture hidden via `texture_normal = null` swap (store/restore), so it still receives clicks while the procedural renderer shows through. Restore on Mugello switch.
- **Done criteria:** Headless passes; buying car-amount closes the menu and the merge is watchable; clicking the track boosts in both Mugello and procedural modes.

---

### [x] Session 6.4 — Handling Feel Tune (post-smoothing slip/smoke balance) `[VISUAL CHECK]`
- **Depends on:** Session 6.1 (measure only after the line is smooth, otherwise tuning chases the weave)
- **Files to modify:**
  - `Scripts/Track/RaceSimulator.gd` (grip/turn factors only)
  - `Scripts/Kart/Kart.gd` (smoke emission threshold/amount only)
- **Tasks:**
  1. Baseline first: sample `slip_angle` percentiles (median/p95/max) over a full lap with 4 karts on Mugello, pre-tune numbers recorded in the session report.
  2. Reduce slide excess with **one** knob set, chosen from the baseline: body lateral alignment rate (grip×dt factor in `_step_body`, currently raw `effective_grip`) and/or per-class `turn_rate` caps via `VehicleClassData` presets. Target: p95 slip roughly halved, no change to top speeds or the speed profile.
  3. Smoke: raise emission threshold from 14° toward ~18° and reduce amount/alpha so smoke reads as occasional tire smoke in real slides, not a constant trail (remember: smoke currently also fires for all MISTAKE/SPIN states, keep that).
- **Done criteria:** Headless passes; after-numbers show the slip reduction; user confirms by eye in the editor (this session is tagged `[VISUAL CHECK]` — orchestrator marks `[~]`, never straight to `[x]`).

---

### [x] Session 6.5 — Rename Single-Letter Variables (`u` → `distance_along_track`, audit pass)
- **Depends on:** Session 6.4 (do this **last** in Phase 6 — it touches nearly every track/kart file, so settle all tuning first)
- **Origin:** User review after Session 6.1 — single-letter names (`u`, `v`) are an oversight carried over from the design doc's math notation. Code should read in plain words.
- **Files to modify:** `Scripts/Track/TrackSlice.gd`, `Scripts/Track/CircuitBuilder.gd`, `Scripts/Track/CircuitGenerator.gd`, `Scripts/Track/RaceSimulator.gd`, `Scripts/Track/TrackDebugDrawer.gd`, `Scripts/Track/ProceduralTrackRenderer.gd`, `Scripts/Kart/Kart.gd`, `Scripts/Track.gd` (every file the audit flags).
- **Tasks:**
  1. **Audit first (orchestrator + user sign-off before renaming):** grep `Scripts/` (excluding `Archive/`) for single-letter identifiers — declarations, parameters, and loop variables. Known findings from the initial pass:
     - `u` — `TrackSlice.u`, `Kart.u`, `CircuitBuilder` local, params of `get_slice_at_u()` / `_slice_index_at_u`
     - `v` — `Kart.v`, `get_world_pos(v)` param; plus `_v`/`_u` suffix forms: `Kart.body_u`/`body_v`, `pit_lane_v`, `pit_outer_v`, `pit_merge_u` (field, renderer var, and the `CircuitBuilder` return-dict key), constants `LANE_SCORE_SLICE_OFFSET_U`, `CORNER_SCORE_SLICE_OFFSET_U`, `PIT_MERGE_MAX_U`
     - `t` — normalized speed (`TrackDebugDrawer`), sector-local progress (`CircuitGenerator._complex_profile(t)` + local)
     - `a`/`b`/`d` — bump-pair loop in `RaceSimulator._resolve_bumps`
     - `s`, `k` — small locals in `Track.gd`
     - `i`/`j` — loop counters throughout (propose renaming to `slice_index`/`kart_index`/etc. where scope is more than a couple of lines; keep only in tiny loops if the user prefers)
  2. **Rename map (proposed, confirm at audit):** `u` → `distance_along_track`; `v` → `lateral_offset`; `body_u`/`body_v` → `body_distance_along_track`/`body_lateral_offset`; `pit_lane_v` → `pit_lane_offset`; `pit_merge_u` → `pit_merge_distance` (including the dictionary key — update all readers in `RaceSimulator.set_circuit` and `Track.gd` together); `get_slice_at_u` → `get_slice_at_distance`; `_slice_index_at_u` → `_slice_index_at_distance`; `_u_gap_ahead` → `_distance_gap_ahead`; `t` (drawer) → `normalized_speed`; `t` (generator) → `sector_progress`; bump loop `a`/`b`/`d` → `kart_a`/`kart_b`/`distance_between`; `*_OFFSET_U` constants → `*_OFFSET_DISTANCE`. Update comments that reference `(u, v)` notation.
  3. Re-grep: no single-letter identifiers remain in `Scripts/Track/`, `Scripts/Kart/`, `Scripts/Track.gd` except any loop counters the user explicitly kept. Design docs keep their historical `(u, v)` notation (docs are not code).
- **Done criteria:** Headless run passes; runtime smokes (race start, overtaking, F3 procedural switch, lap→money) all pass post-rename; grep proof attached.

---

### [x] Session 6.6 — Descriptive-Names Pass (abbreviations + test harness leftovers)
- **Depends on:** Session 6.5 (same kind of pass, wider net)
- **Origin:** User review after 6.5 — beyond single letters, short abbreviations (`ks`, `idx`, `sim`, `gen`, `dt`, …) should also read as plain words. Test harnesses in `Tests/` are in scope too (kept permanently, so keep them readable).
- **Audit findings (initial pass):**
  - `Scripts/Track/RaceSimulator.gd`: `idx` (slice index local), `pos` (guide position local), `lat` (lateral velocity), `rel` (relative position), `fwd_dir`/`fwd_speed`, `dt` (step params)
  - `Scripts/Track/CircuitBuilder.gd`: `xform` (transform param), `raw` (racing-line smoothing accumulator)
  - `Scripts/Track/ProceduralTrackRenderer.gd`: checker loops `col`/`row`, counts `cols`/`rows`
  - `Scripts/Kart/Kart.gd`: `img` (particle puff image)
  - `Scripts/Track.gd`: `gen` (generated circuit dict), loop `idx`
  - `Tests/smoke_test.gd`: `e`, `s`, `gen`, `sl`, `ps`, `sim`, `money0`, `pos0`
  - `Tests/slip_baseline.gd`: `ps`, `sim`, `ks`, `k`, `n`
  - Keep (idiomatic/plain words): loop counters `i`/`j` (user-approved), `rng` (standard Godot idiom), `gap`, `cap`
- **Rename map:** `idx`→`slice_index`/`kart_index` (context), `pos`→`guide_position`, `lat`→`lateral_velocity`, `rel`→`relative_position`, `fwd_dir`→`forward_direction`, `fwd_speed`→`forward_speed`, `dt`→`delta_time`, `xform`→`world_transform`, `raw`→`raw_offset_sum`, `img`→`puff_image`, `gen`→`generated_circuit`, `col`/`row`→`column_index`/`row_index`, `cols`/`rows`→`column_count`/`row_count`, tests: `e`→`key_event`, `s`→`seed_index`, `sl`→`slice`, `ps`→`main_scene`, `sim`→`simulator`, `ks`→`karts`, `k`→`kart`, `n`→`sample_count`, `money0`→`money_before_cheat`, `pos0`→`position_before`.
- **Done criteria:** Headless passes; both `Tests/` harnesses pass unchanged in behavior; grep proof that none of the old names remain as identifiers in `Scripts/` + `Tests/`.


