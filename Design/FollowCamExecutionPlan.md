# Follow Cam Build & Execution Plan

Breaks down [FollowCamDesign.md](FollowCamDesign.md) and [GameVision.md](GameVision.md) into 8 sessions (each ~1-2 files). Any future session can pick up the next unchecked item whose dependencies are `[x]`, verify it, and check it off — only the orchestrator changes checkboxes.

## How to Use This Plan

1. Pick a session whose **Depends on** items are `[x]`. `[~]` does not count.
2. **Parallel sessions:** same `[PARALLEL GROUP]` tag = disjoint files, safe to run together. No tag = one at a time, in order.
3. **Verification after every session:** `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --editor --quit` (plus a runtime scene run when `class_name`/APIs are new).
4. `[VISUAL CHECK]` sessions: clean headless run earns `[~]`; the user runs the game, looks at/presses the session's Visual check line, and confirms. Only then `[~]` -> `[x]`.

### Status states

- `[ ]` — Not started, or verification failed and it needs fixing.
- `[~]` — Implemented and headless-clean, awaiting visual confirmation. Not finished; satisfies no `Depends on:`.
- `[x]` — Finished and verified (plus user visual confirmation if tagged).

## Dependency & Parallelism Map

```text
Phase 1 — Foundations
  ├── [1.1] Config tuning fields (Resources/ConfigData.gd)
  ├── [1.2] CinematicCamera core (Scripts/CinematicCamera.gd) — Depends on: 1.1
  └── [1.3] World root + reparent (Scripts/Track.gd) — Depends on: 1.2

Phase 2 — Entry & feedback (parallel)
  ├── [2.1] Hotkey wiring (Scripts/Track.gd) — Depends on: 1.3   [PARALLEL GROUP A]
  └── [2.2] HUD hint chip (Scripts/MainViewUi.gd) — Depends on: 1.3   [PARALLEL GROUP A]

Phase 3 — Click picking
  └── [3.1] Press-guard picking (Scripts/Track.gd) — Depends on: 2.1

  └── [3.2] Follow on authored tracks (Track.gd + MainViewUi.gd) — Depends on: 3.1   (added 2026-12-19)

Phase 4 — Verification
  └── [4.1] Test harness + visual check (Tests/cinematic_check.gd/.tscn) — Depends on: 3.1, 3.2   [VISUAL CHECK]
```

## Phase 1 — Foundations

### [x] Session 1.1 — Config tuning fields
- **Depends on:** None
- **Files to modify:**
  - `Resources/ConfigData.gd` (add cinematic tuning fields)
- **Tasks:**
  1. Add `@export var cinematic_zoom: float = 2.0`.
  2. Add `@export var cinematic_enter_time: float = 0.2`.
  3. Add `@export var cinematic_exit_time: float = 0.3`.
  4. Add `@export var cinematic_smoothing_time: float = 0.15`.
  5. Add `@export var cinematic_lookahead_factor: float = 0.25`.
  6. Add `@export var cinematic_lookahead_max: float = 150.0`.
  7. Add `@export var cinematic_pick_radius: float = 30.0`.
  8. Add `@export var cinematic_dead_zone: float = 0.0`.
  9. Keep defaults only; do not edit `ConfigData.tres` (defaults apply).
- **Done criteria:** headless editor scan exits cleanly with zero script errors; the new fields appear on the resource.

### [x] Session 1.2 — CinematicCamera core (world transform + smoothing)
- **Depends on:** Session 1.1
- **Files to create:**
  - `Scripts/CinematicCamera.gd`
- **Tasks:**
  1. `class_name CinematicCamera extends Node2D`.
  2. Declare `signal mode_changed(active: bool, focus: Kart)`.
  3. Fields: `world_root: Node2D`, `track: Control`, `config: ConfigData`, `_active`, `_target: Kart`, `_pos: Vector2`, `_zoom: float = 1.0`, `_zoom_target: float = 1.0`, `_suspended: bool`, `_enter_time_ms: int`, `_ring: Line2D`.
  4. `func setup(wr, tr, cfg)` stores refs, creates `_ring` as child of `world_root`, hides it.
  5. `func enter(kart)`: set `_target`, `_active = true`, record enter time, emit `mode_changed(true, kart)`. If already active, just retarget.
  6. `func exit()`: if not active return; compute dwell, print one line; set `_active = false`, `_target = null`, emit `mode_changed(false, null)`.
  7. `func focus(karts: Array)`: if empty exit; else set `_target` to first (midpoint logic reserved for later director); enter if needed.
  8. `func cycle(step: int)`: if not active return; pick next kart in `track.simulator.karts` after current; enter it.
  9. `func is_active() -> bool`.
  10. `_process(delta)`: handle suspended (upgrades menu visible) by freezing `_pos`/`_zoom`; if target invalid or removed from `simulator.karts`, call `exit()`; update `_zoom` toward target with `move_toward` using enter/exit time; update `_pos` with exponential smoothing (time constant `cinematic_smoothing_time`, scaled by `track.simulator.time_scale` when active) plus lookahead `clamp(velocity.length() * time_scale * factor, 0, max)`; when inactive, lerp `_pos` to screen centre; apply transform to `world_root` (`scale = zoom`, `position = centre - _pos * zoom`, or identity when fully inactive at zoom 1); update ring position/visibility/color.
  11. Edge cases inside `_process`: keep following on spin/off-track/pit; exit only if target freed or removed.
  12. Use only integer zoom; read all tuning from `config` with null guards.
- **Done criteria:** headless editor scan exits cleanly; the script parses with the new `Kart`/`ConfigData` types.

### [x] Session 1.3 — World root + reparent in Track
- **Depends on:** Session 1.2
- **Files to modify:**
  - `Scripts/Track.gd` (add `world_root` and `cinematic_camera` vars; restructure `_ready`)
- **Tasks:**
  1. Add `var world_root: Node2D` and `var cinematic_camera: CinematicCamera`.
  2. In `_ready`, after resolving `track_path` and `_track_background`, create `world_root = Node2D.new()`, `world_root.name = "WorldRoot"`, `add_child(world_root)`.
  3. Reparent `track_path` into `world_root` with `track_path.reparent(world_root, true)` (keep global transform) when `track_path != null`.
  4. Create `procedural_renderer`, `simulator`, `debug_drawer` as children of `world_root` instead of `Track`.
  5. Create `cinematic_camera = CinematicCamera.new()`, `add_child(cinematic_camera)` (child of Track, not world root), then `cinematic_camera.setup(world_root, self, configData)`.
  6. Keep all other `_ready` logic and signal wiring unchanged.
  7. Gate F3 rebuild during cinematic mode: if `cinematic_camera.is_active()`, call `cinematic_camera.exit()` first.
- **Done criteria:** headless scan + runtime `Tests/smoke_test.tscn` (or a quick run) shows karts on track, no script errors; F3 still rebuilds; world root is identity when inactive (karts positions unchanged vs. before).

## Phase 2 — Entry & feedback

### [x] Session 2.1 — Hotkey wiring (C / Tab / Esc) `[PARALLEL GROUP A]`
- **Depends on:** Session 1.3
- **Files to modify:**
  - `Scripts/Track.gd` (`_unhandled_input`)
- **Tasks:**
  1. Add `KEY_C`: if `_procedural_active` and `simulator.karts.size() > 0`, toggle: if camera active `exit()` else `enter(simulator.karts[0])`.
  2. Add `KEY_TAB`: if camera active, `cycle(1)`.
  3. Add `KEY_ESCAPE`: if camera active and not `_upgrades_menu_visible()` and settings menu not visible, `exit()`.
  4. Ignore `KEY_C`/cycle when a menu is visible.
  5. On F3, exit cinematic first (already in 1.3).
  6. Keep all existing keys unchanged.
- **Done criteria:** headless scan clean; manual run: C enters follow, Tab cycles, Esc returns to fixed view.

### [x] Session 2.2 — HUD hint chip `[PARALLEL GROUP A]`
- **Depends on:** Session 1.3
- **Files to modify:**
  - `Scripts/MainViewUi.gd`
- **Tasks:**
  1. In `_ready`, after finding `track_node`, get `cinematic_camera = track_node.get("cinematic_camera")`; if not null, connect `mode_changed` to `_on_cinematic_mode_changed`.
  2. Store `_default_hint_text` from `HintLabel.text` on ready.
  3. Implement `_on_cinematic_mode_changed(active, focus)`: if active, set `HintLabel.text = "Following: %s · Esc to exit" % [str(focus.get("vehicle_class").get("class_id"))]`; else restore `_default_hint_text`.
  4. Null-guard all lookups.
- **Done criteria:** headless scan clean; manual run shows hint text changes and restores.

## Phase 3 — Click picking

### [x] Session 3.1 — Press-guard picking
- **Depends on:** Session 2.1
- **Files to modify:**
  - `Scripts/Track.gd` (add `_input`)
- **Tasks:**
  1. Implement `func _input(event)`:
     - Return early if not `_procedural_active`, or upgrades/settings menu visible.
     - If `get_viewport().gui_get_hovered_control() != null`, return (let UI handle).
     - Cast `event` to `InputEventMouseButton`; require left button and `pressed`.
     - Convert mouse to world: `var world_pos := world_root.get_local_mouse_position()`.
     - Find nearest kart within `configData.cinematic_pick_radius`; tie-break by distance then by index in `simulator.karts`.
     - If a kart is hit: if camera not active, `enter(kart)` else retarget (`focus([kart])` or `enter`); call `get_viewport().set_input_as_handled()`.
     - If no kart hit and camera active: `exit()`; `set_input_as_handled()`.
     - Otherwise do nothing (boost button handles the press).
  2. Ensure `_input` does not break boost: a click on empty track still reaches the button and spools boost only if not in follow mode.
  3. Null-guard `world_root`, `simulator`, `configData`.
- **Done criteria:** headless scan clean; manual run: clicking a kart enters/retargets without boosting; clicking empty exits without boosting; boost still works after exit.

### [x] Session 3.2 — Follow on authored tracks (Mugello) — added 2026-12-19
- **Depends on:** Session 3.1
- **Why:** design revised 2026-12-19 — the user tests follow on Mugello, so follow must work on authored (photo) tracks, not only procedural ones.
- **Files to modify:**
  - `Scripts/Track.gd`
  - `Scripts/MainViewUi.gd`
- **Tasks:**
  1. Track: add `var world_track_image: TextureRect`, created in `_ready` as the FIRST child of `world_root` (drawn under the path, renderer and karts), covering the same rect as `_track_background`, same texture and stretch, `mouse_filter = IGNORE`.
  2. Authored circuits: `world_track_image` shows the current track texture; the `TextureButton` stays visible with `modulate` alpha 0 (input only, like procedural mode) and keeps `texture_normal` set. Procedural circuits: `world_track_image` hidden. `_apply_track` updates the texture.
  3. Remove the `_procedural_active` gates from `_input` picking and the `C` key.
  4. `_apply_track` (and anything else that builds an authored circuit): if the camera is active call `exit()`, then always `reset_to_identity()` before building (the build reads `track_path.global_transform`).
  5. MainViewUi: hide `UpgradesButton` (garage pit picture) while following; restore it on exit.
- **Done criteria:** headless scan clean; `Tests/smoke_test.tscn` passes; follow works on Mugello in `Tests/cinematic_check.tscn`.

## Phase 4 — Verification

### [x] Session 4.1 — Test harness + visual check `[VISUAL CHECK]`
- **User visual check (2026-12-19, Mugello):** click, Tab, hold-to-boost, Esc/click-empty exit, ring and hint confirmed. Garage-while-following not checked: the garage picture is hidden while following, which the user accepts. Spin/crash while followed not seen yet (no mistakes happened); still open. Smooth photo filtering is OK for now.
- **Depends on:** Session 3.1, Session 3.2 (reset from `[~]` on 2026-12-19: must be re-verified on Mugello)
- **Files to create:**
  - `Tests/cinematic_check.gd`
  - `Tests/cinematic_check.tscn`
- **Tasks:**
  1. Create harness with a 120 s watchdog quit (project rule).
  2. Boot `main.tscn`, dismiss `MainMenu` via `StartGame()`.
  3. Switch to procedural circuit (F3) so cinematic is allowed.
  4. Assert `world_root` transform is identity while inactive.
  5. Call `track._input()` with a synthetic press on a kart position; assert camera active and `_boost_held == false`.
  6. Call `track._input()` on empty position while active; assert camera inactive.
  7. Call `track._unhandled_input()` with C/Tab/Esc; assert enter/cycle/exit.
  8. Assert `MainViewUI` global rects unchanged across enter/exit.
  9. Run 10 s at 4x with ~40 karts (emit `IncreaseCarAmount` a few times) with no script errors.
  10. Print `CINEMATIC ALL DONE` and quit.
- **Done criteria:** headless run prints `CINEMATIC ALL DONE` with zero script errors.
- **Visual check (user, in the editor):** run the game on Mugello (no F3 needed), click a kart; the track photo zooms with the karts and the garage pit picture hides while following; camera eases to 2x follow, selection ring on the right kart, HUD stays put, hint text changes; click another kart retargets; click empty or Esc returns to the exact old view; spin/crash while followed stays valid; upgrades menu open suspends follow and Esc closes the menu first; boost works after exit; no kerb shimmer.

## Future improvements (not sessions)

- Auto-director (Option C): use existing event signals to focus karts for ~3 s; only if manual follow is boring while events are fun.
- Migrate to `Camera2D` + `CanvasLayer` if the world-root transform limits us (limits, shake, smoothing).
- Dead-zone tuning pass (start 0 px; add ~80-100 px if jittery).
- Boost availability while following (disabled in v1; revisit if missed).
- Pair-follow (midpoint of a passing pair) for later director mode.
- Persist cinematic preference between sessions (not in v1).

## Hand-off note

**Plan:** `Design/FollowCamExecutionPlan.md` · **Sessions:** 8 · **Next step (separate):** user approval, then the orchestrator workflow runs it.