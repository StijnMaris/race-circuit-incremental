# RaceSimulator Split — Execution Plan

Goal: split `Scripts/Track/RaceSimulator.gd` (~2,400 lines, 102 functions) into a few
focused helper scripts so agents (and people) open only the part they need. Today the
whole file was read 63 times across 32 sessions (~110k tokens), most of them re-reads.

**Pure refactor: no behaviour change.** Same numbers before and after.

## Design (decided 2026-12-19)

- `RaceSimulator` stays the owner of all state (karts, slices, pit queues, flags,
  tuning fields) and keeps the fixed-step loop: `_process`, `_step_guide`,
  `_step_body`, `_resolve_bumps`, plus the public API (`set_circuit`, `add_kart`, ...).
- Logic moves into helper scripts under `Scripts/Track/Sim/`. Each helper is a
  `RefCounted` with a `sim: RaceSimulator` back-reference, created once in
  `RaceSimulator` (e.g. `var _pit := SimPitstop.new(self)`), and reads/writes state
  through `sim`. No new nodes, no scene changes.
- **Every existing function name stays on `RaceSimulator`** as a one-line forwarding
  function (e.g. `func _body_gap_ahead(a, b): return _overtaking.body_gap_ahead(a, b)`).
  Reason: `Track.gd`, `Kart.gd`, `CinematicCamera.gd`, `TrackDebugDrawer.gd` and the
  `Tests/` harnesses call into it directly and through string lookups
  (`.call("_step_guide")`, `.get("...")` — ~100 uses). A string lookup to a moved name
  fails only at runtime, never in the headless parse check.
- Fields (`var`/`const`/`@export`) do NOT move: they are read by name via `.get()`.

Target files:

| New file | Moves out of RaceSimulator (current sections) |
|---|---|
| `Scripts/Track/Sim/SimGeometry.gd` | slice indexing, kart boxes/overlap/half-extents, `_world_pos_at`, racing-line point helpers |
| `Scripts/Track/Sim/SimPitstop.gd` | pit geometry + ramps, pit entry/exit laterals, wear, stations/queues, `_cfg_*` pit readers |
| `Scripts/Track/Sim/SimMistakes.gd` | mistake helpers, boost risk, `_trigger_mistake` |
| `Scripts/Track/Sim/SimOvertaking.gd` | `_update_overtaking` brain and its pass helpers (gaps, side choice, lane bounds) |

Expected result: `RaceSimulator.gd` ~800–1,000 lines (loop + guide/body/bumps +
desired speed/effective stats + forwarders).

## Working-tree caution

`Scripts/Track/RaceSimulator.gd` has uncommitted changes (2026-12-19). Before Session
1.1, the user commits or finishes that work. Every session: re-read the ranges you
edit, move code byte-for-byte (tabs, names, comments), never "fix" anything while
moving it — note suspected bugs in the report instead.

## Verification (every session)

1. `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --editor --quit 2>&1 | Select-Object -Last 50` — clean (registers the new `class_name` helpers).
2. `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/smoke_test.tscn 2>&1 | Select-Object -Last 50` — no script errors.
3. Baseline diags from Session 1.1 (mistakes off), numbers within the run-to-run spread recorded there.

## Tasks

### [x] Session 1.1 — Baseline and name inventory
- **Depends on:** None
- **Files to create/modify:**
  - `Baselines/RaceSimulatorSplitBaselines.md`
- **Tasks:**
  1. List every RaceSimulator function/field used from outside the file: direct calls and string lookups (`.call("...")`, `.get("...")`, `.set("...")`) in `Scripts/` and `Tests/`. Write the list into the baselines file — this is the "must keep" name list.
  2. Run `Tests/diag_pass_stuck.tscn` and `Tests/diag_follow.tscn` twice each (mistakes off, output capped with `Select-Object -Last 50`) and record the summary numbers and the spread between the two runs.
  3. Run `Tests/smoke_test.tscn` and record that it is clean.
- **Done criteria:** baselines file has the name list and two runs per diag; no code changed.

### [x] Session 2.1 — Extract SimGeometry
- **Depends on:** Session 1.1
- **Files to create/modify:**
  - `Scripts/Track/Sim/SimGeometry.gd` (new)
  - `Scripts/Track/RaceSimulator.gd`
- **Tasks:**
  1. Create `SimGeometry` (`class_name SimGeometry`, `extends RefCounted`, `var sim: RaceSimulator`, `_init(owner)`).
  2. Move the slice-indexing, kart-box and world-position helpers into it unchanged apart from `self.` → `sim.` for state.
  3. Leave a forwarding function in RaceSimulator for every moved name.
- **Done criteria:** verification steps 1–3 pass; every name on the Session 1.1 list still exists on RaceSimulator.

### [x] Session 2.2 — Extract SimPitstop
- **Depends on:** Session 2.1
- **Files to create/modify:**
  - `Scripts/Track/Sim/SimPitstop.gd` (new)
  - `Scripts/Track/RaceSimulator.gd`
- **Tasks:**
  1. Move pit geometry/ramps, pit entry/exit laterals, wear, station/queue logic and the pit `_cfg_*` readers into `SimPitstop`.
  2. Pit queue arrays and pit state stay as fields on RaceSimulator.
  3. Forwarders for every moved name.
- **Done criteria:** verification passes; `Tests/shot_pitlane.tscn` runs without script errors. Note: the open TODO bug "karts stop at end of pit entry instead of in the pit box" must behave exactly as before — do not fix it here.

### [x] Session 2.3 — Extract SimMistakes
- **Depends on:** Session 2.2
- **Files to create/modify:**
  - `Scripts/Track/Sim/SimMistakes.gd` (new)
  - `Scripts/Track/RaceSimulator.gd`
- **Tasks:**
  1. Move mistake helpers, boost speed ratio / risk / boost mistake roll, and `_trigger_mistake` into `SimMistakes`.
  2. Forwarders for every moved name.
- **Done criteria:** verification passes; `Tests/diag_spin.tscn` runs without script errors.

### [x] Session 2.4 — Extract SimOvertaking
- **Depends on:** Session 2.3
- **Files to create/modify:**
  - `Scripts/Track/Sim/SimOvertaking.gd` (new)
  - `Scripts/Track/RaceSimulator.gd`
- **Tasks:**
  1. Move `_update_overtaking` and its pass helpers (leader search, side choice, gaps, clearance, side-clear check, lane bounds/lane v) into `SimOvertaking`.
  2. Forwarders for every moved name.
- **Done criteria:** verification passes; `diag_pass_stuck` numbers within the Session 1.1 spread.

### [x] Session 3.1 — Final check and docs
- **Depends on:** Session 2.4
- **Files to create/modify:**
  - `Baselines/RaceSimulatorSplitBaselines.md`
  - `AGENTS.md`
- **Tasks:**
  1. Re-run all Session 1.1 measurements; record after-numbers next to the before-numbers.
  2. In `AGENTS.md`: add one Architecture line naming the four `Scripts/Track/Sim/` helpers and what lives in each, and update the "Big scripts" token rule with RaceSimulator's new line count.
- **Done criteria:** after-numbers within spread; RaceSimulator.gd line count recorded; headless scan + smoke clean.
