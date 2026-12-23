# Venue (Capacity Hosting) Build & Execution Plan

Breaks down the capacity-hosting axis of
[VenueDesign.md](VenueDesign.md), [UpgradeCatalogueDesign.md](UpgradeCatalogueDesign.md)
and [GameVision.md](GameVision.md) into 5 sessions (each ~1–2 files). Any future
session can pick up the next unchecked item whose dependencies are `[x]`, verify
it, and check it off — only the orchestrator changes checkboxes.

Scope: **capacity hosting only** — raising how many karts the circuit can hold.
Spectacle tiers, corner stands, and attendance/gate receipts are future
improvements, not sessions here.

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
Phase 1: Config + upgrade plumbing
  ├── [Session 1.1] Config: base field cap                 (ConfigData.gd) [PARALLEL GROUP A]
  └── [Session 2.1] Attribute type, signal, effect routing  (GameEnums, GameEvents, UpgradeManager) [PARALLEL GROUP A]
            │
            ▼
Phase 2: Capacity state + data
  ├── [Session 1.2] Track capacity gating + handlers        (Track.gd) — Depends on: 1.1, 2.1 [PARALLEL GROUP B]
  └── [Session 2.2] Three capacity tiles in database        (UpgradeDatabase.tres) — Depends on: 2.1 [PARALLEL GROUP B]
            │
            ▼
Phase 3: Verification
  └── [Session 3.1] Capacity harness `[VISUAL CHECK]`       (Tests/diag_capacity.gd, .tscn) — Depends on: 1.2, 2.2
```

## Phase 1 — Config + upgrade plumbing

### [x] Session 1.1 — Config: base field cap `[PARALLEL GROUP A]`
- **Depends on:** None
- **Files to create:** None
- **Files to modify:**
  - `Resources/ConfigData.gd` (add base field cap export)
- **Tasks:**
  1. Add `@export var field_cap_base: int = 8` (default matches the existing test field cap). No `.tres` change is needed; the default applies.
- **Done criteria:** `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --editor --quit --path .` exits cleanly with zero script errors.

### [x] Session 2.1 — Attribute type, signal, effect routing `[PARALLEL GROUP A]`
- **Depends on:** None
- **Files to create:** None
- **Files to modify:**
  - `Scripts/GameEnums.gd` (append `FIELD_CAPACITY` to `AttributeType`)
  - `Scripts/GameEvents.gd` (add `IncreaseFieldCapacity(amount: int)`)
  - `Scripts/UpgradeManager.gd` (`ApplyEffect` branch for `FIELD_CAPACITY`)
- **Tasks:**
  1. Append `FIELD_CAPACITY` at the end of `AttributeType` (after `PIT_MULTI_BAYS`) so existing serialized ints do not shift.
  2. Add `signal IncreaseFieldCapacity(amount: int)` to `GameEvents.gd`.
  3. In `UpgradeManager.ApplyEffect`, add a branch: `FIELD_CAPACITY` → if `targetClassId != &""`, `push_warning` and ignore; otherwise `GameEvents.IncreaseFieldCapacity.emit(int(effectValue))`.
- **Done criteria:** `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --editor --quit --path .` exits cleanly with zero script errors; `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/smoke_test.tscn` exits cleanly.

## Phase 2 — Capacity state + data

### [x] Session 1.2 — Track capacity gating + handlers `[PARALLEL GROUP B]`
- **Depends on:** Session 1.1, Session 2.1
- **Files to create:** None
- **Files to modify:**
  - `Scripts/Track.gd` (capacity state, gating, handler, getters)
- **Tasks:**
  1. Add `var _field_capacity: int = 8`.
  2. In `_ready`, before `_spawn_kart(true)` (line ~162), set `_field_capacity = int(configData.field_cap_base)`.
  3. In `_ready`, next to the existing `GameEvents` connections (lines ~149–160), connect `GameEvents.IncreaseFieldCapacity` to `OnIncreaseFieldCapacity`.
  4. In `_try_spawn_pending`, return early when `simulator.karts.size() >= _field_capacity` (before popping the pending queue).
  5. Add `OnIncreaseFieldCapacity(amount: int)`: `_field_capacity += amount`, then `_try_spawn_pending()`.
  6. Add getters `get_field_capacity() -> int` and `get_pending_spawn_count() -> int` (returns `_pending_pit_spawn_classes.size()`).
- **Done criteria:** `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --editor --quit --path .` exits cleanly with zero script errors; `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/smoke_test.tscn` exits cleanly.

### [x] Session 2.2 — Three capacity tiles in the upgrade database `[PARALLEL GROUP B]`
- **Depends on:** Session 2.1
- **Files to create:** None
- **Files to modify:**
  - `Resources/UpgradeDatabase.tres` (3 `UpgradeData` entries + 3 `UpgradeEffect` sub-resources)
- **Tasks:**
  1. Add three global, one-shot capacity tiles, all `targetClassId = &""`, `maxLevel = 1`, following the existing sub-resource pattern:
     | saveID | displayName | baseCost | Effect (attributeType 11 / FLAT_ADD / valuePerLevel) | Prerequisite(s) |
     |---|---|---|---|---|
     | `VenueCapacity12` | 12-Kart Hosting | 120 | `FIELD_CAPACITY` / `FLAT_ADD` / 4.0 | `BasePayStep` |
     | `VenueCapacity16` | 16-Kart Hosting | 300 | `FIELD_CAPACITY` / `FLAT_ADD` / 4.0 | `VenueCapacity12` |
     | `VenueCapacity20` | 20-Kart Hosting | 750 | `FIELD_CAPACITY` / `FLAT_ADD` / 4.0 | `VenueCapacity16` |
  2. Use `attributeType = 11` (the appended `FIELD_CAPACITY` value) and `operationType = 0` (`FLAT_ADD`).
  3. Set `prerequisites` as `Array[ExtResource("2_32kba")]([SubResource(...)])` references to the prerequisite entries; reuse an existing icon `ExtResource` already in the file (e.g. the car icon) and give each a one-line `description`; set a placeholder `editorPosition` near the Global group.
- **Done criteria:** `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --editor --quit --path .` exits cleanly with zero script errors; `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/tree_layout_test.tscn` exits cleanly and positions all 3 new nodes with no errors.

## Phase 3 — Verification

### [~] Session 3.1 — Capacity harness `[VISUAL CHECK]`
- **Depends on:** Session 1.2, Session 2.2
- **Files to create:**
  - `Tests/diag_capacity.gd`
  - `Tests/diag_capacity.tscn`
- **Files to modify:** None
- **Tasks:**
  1. Follow the `Tests/diag_pitqueue.gd` pattern: 120 s watchdog timer that quits, instantiate `res://Scenes/main.tscn`, hide the upgrades menu, get `track` and `track.simulator`, call `simulator.set_mistakes_enabled(false)`.
  2. Record the base cap: assert `track.get_field_capacity() == 8`.
  3. Cheat-add currency, then `GameEvents.UpgradeRequested.emit(upgradeData)` for `VenueCapacity12` loaded from `UpgradeDatabase.tres`; assert the cap becomes 12. Repeat for `VenueCapacity16` (cap 16) and `VenueCapacity20` (cap 20).
  4. Assert the gated path: with cap 8, call `GameEvents.IncreaseCarAmount.emit(10)`; wait until spawns settle; assert `simulator.karts.size() == 8` and `track.get_pending_spawn_count() > 0`. After buying `VenueCapacity12`, wait again; assert `simulator.karts.size() == 12` and pending count is 0.
  5. Print one short summary line (cap before/after, kart count, pending count) and quit; exit cleanly on the watchdog too.
- **Done criteria:** `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/diag_capacity.tscn` exits cleanly with: base cap 8; purchased caps 12, 16, 20; gated run stops at 8 karts with pending spawns; after the 12-cap purchase the field reaches 12 with no pending spawns.
- **Visual check (user, in the editor):** run the game, buy a capacity tier, and watch the field grow to the new cap; with the cap reached, further kart buys wait in the pit queue until capacity is raised.

## Open questions (confirm before building, not invented in tasks)

- **Scope:** capacity is proposed as per-circuit in first tests (a moved-to circuit starts at the base cap). Confirm before Session 1.2.
- **Entry trigger:** capacity is proposed to enter only after repeated cap hits and after Stage 1/2 baselines. Confirm before Session 2.2.
- **Tile costs** in Session 2.2 (120 / 300 / 750) are starting hypotheses, not decided numbers — tune in play.
- **Capacity vs pit ops:** more karts imply more pit demand; whether capacity should interact with pit bays is deferred until pit baselines exist.
- **UI cue:** whether "capacity reached" is a visible indicator or only an observed queue is deferred to the UI pass.
- **Attendance/gate receipts** remains deferred behind D1 corners, crowd visuals, and an attendance curve; recorded here so it is not re-proposed as a first slice.

## Future improvements (not sessions)

- Spectacle tiers (lights, PA, incident markers, crowd density, marshal coverage) as the second venue axis.
- Corner stands that retag part of the pass band as corner-stand purse.
- Attendance/gate receipts as capped facility income.
- Converting one spectacle tier to repeatable levels as the late-game non-income sink.
- Global venue reputation if per-circuit capacity feels punishing on a circuit move.