# Core Loop Stage 2 — Clean-Pass Pay Build & Execution Plan

Breaks down [CoreLoopDesign.md](../CoreLoopDesign.md) (Stage 2: clean-pass pay) and
[GameVision.md](../GameVision.md) into **14 sessions** (each ~1–2 files): the 7
original Stage-2 sessions plus 7 continuation sessions added 2026-12-22 after the
C0 decision that base pay is per distance. Any future session can pick up the next
unchecked item whose dependencies are `[x]`, verify it, and check it off — only the
orchestrator changes checkboxes.

**Scope of this plan: Stage 2 only.** Stage 3 (fuel/tyre servicing, pit stations)
is a separate, later plan behind its own measured trigger and is not a session here.
This plan adds the clean-pass bonus payment, the anti-farm rule (max paid passes
per kart per lap), and the pit-reordering guardrail, plus a measurement harness and
baselines. It does **not** add servicing, pit stations, or new UI popups — the money
moment is the HUD money label ticking up on `CurrencyChanged` (feel popups stay in
the deferred feel-additions list).

**Continuation 2026-12-22 (C0 decision):** C0 decided base pay is per distance:
each completed lap pays `base rate × circuit lap length`, handed over at the lap
line (`CoreLoopDesign.md`, Decisions). Sessions 1.1–3.2 built pass pay on the old
flat 1-per-lap base and then found that `Resources/ConfigData.tres` is not read at
runtime (`Baselines/PassPayBaselines.md`, "Blocker"). Phase 4 below adds
per-distance base pay, wires Economy to `ConfigData.tres`, re-measures the income
split and tunes the pass bonus on that base. User-confirmed choices for Phase 4:
(1) base pay is built in this plan; (2) fractional base pay is kept in a balance
and paid out in whole money at the lap line; (3) "Better Base Pay" adds to the
per-distance rate (every income tier adds one base-rate unit, so tier 2 doubles
the rate). Session 3.2 was confirmed by the user on 2026-12-23 (see "Rule change 2026-12-23"); Phase 4
replaces its tuning numbers with ones measured on the per-distance base.

Plain-words reminders: a **clean pass** is a finished overtake that completes the
full pass state machine (FOLLOW → PASS_SETUP → PASS_COMMIT → REJOIN_LINE); the
simulator already emits `GameEvents.OvertakeCompleted(passing, passed)` at that
moment. **Base pay** is the per-lap income (`currentIncomePerLap`, today 1) paid
by `Economy.OnTrackLapComplete`. **Pass bonus** is the extra money paid on top of
base when a clean pass pays. **Anti-farm** here = at most `max_paid_passes_per_kart_per_lap`
paid passes per passing kart per lap (default 1), so one fast kart cannot farm the
same slow kart repeatedly in one lap. **Pit-reordering guardrail** = a pass that
only happened because a kart spawned/merged from the pit lane (its
`laps_completed == 0`) does not pay.

Verified against the real code while planning (2026-12-17):
- `Economy.gd` pays per lap only: `OnTrackLapComplete(_laps_just_completed)` adds
  `currentIncomePerLap` and emits `CurrencyChanged`. It connects
  `TrySpendCurrency`, `IncomePerLapChanged`, `CheatAddCurrency` in `_ready`.
- `GameEvents.OvertakeCompleted(passing_vehicle, passed_vehicle)` exists
  (line 34) and is emitted in `RaceSimulator.gd` at the PASS_COMMIT completion
  (line 711). `GameEvents.LapCompleted(vehicle)` exists (line 33) and is emitted
  per kart lap in `RaceSimulator.gd` (line 523).
- `Kart.laps_completed` (int, default 0) exists in `Scripts/Kart/Kart.gd:61` and
  increments in `RaceSimulator.gd:522`.
- `ConfigData.gd` holds tuning exports (`boost_*`); `Track.gd` reads
  `configData` (exported), wired in `track.tscn` as an **inline sub_resource**
  (`SubResource("Resource_ucvjy")`), not as `ConfigData.tres`. `ConfigData.tres`
  exists but is unused by any scene today. `Economy` has no `configData` today —
  this plan adds one and wires it the same inline way in `Economy.tscn`.
- `Economy` is a scene instance (`Scenes/Economy.tscn`), so its `configData`
  sub_resource is editable there; this plan keeps the new tuning defaults in
  `ConfigData.gd` (and mirrors them in `ConfigData.tres`) and overrides them in
  the inline sub_resource only when a tune is needed.
- `Tests/catalogue_playtest.gd` and `Tests/smoke_test.gd` are the existing
  harnesses; the new pass-pay harness mirrors `catalogue_playtest.tscn`'s shape.

## How to Use This Plan

1. Pick a session whose **Depends on** items are `[x]`. `[~]` does not count.
2. **Parallel sessions:** same `[PARALLEL GROUP]` tag = disjoint files, safe to run
   together. No tag = one at a time, in order.
3. **Verification after every session** (from `AGENTS.md`):
   - Parse scan: `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --editor --quit`
   - Runtime smoke: `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/smoke_test.tscn`
     (must print `SMOKE ALL DONE`; harness has a 120 s watchdog — keep it).
   - Tabs-only indentation in every `.gd` touched (no spaces, no BOM/CR).
4. `[VISUAL CHECK]` sessions: clean headless run earns `[~]`; the user runs the
   game, looks at/presses the session's Visual check line, and confirms. Only then
   `[~]` → `[x]`.
5. `pass_pay_enabled` is a runtime toggle on `Economy` for measurement (off vs on);
   it is not a tuning value and stays out of `ConfigData`.

### Status states

- `[ ]` — Not started, or verification failed and it needs fixing.
- `[~]` — Implemented and headless-clean, awaiting visual confirmation.
  Not finished; satisfies no `Depends on:`.
- `[x]` — Finished and verified (plus user visual confirmation if tagged).

## Dependency & Parallelism Map

```text
Phase 1: Foundations (config + event + economy logic)
  ├── [Session 1.1] ConfigData pass-pay exports         [PARALLEL GROUP A]
  │     (ConfigData.gd, ConfigData.tres)
  ├── [Session 1.2] GameEvents PassBonusPaid signal      [PARALLEL GROUP A]
  │     (GameEvents.gd)
  │           │
  │           ▼
  └── [Session 1.3] Economy pass-pay logic              [PARALLEL GROUP B]
        (Economy.gd) — Depends on: 1.1, 1.2

Phase 2: Wiring + measurement
  ├── [Session 2.1] Add inline ConfigData sub_resource to Economy.tscn [PARALLEL GROUP C]
  │     (main.tscn) — Depends on: 1.3
  └── [Session 2.2] Pass-pay playtest harness           [PARALLEL GROUP C]
        (pass_pay_playtest.gd + .tscn) — Depends on: 1.3, 2.1
              │
              ▼
Phase 3: Measurement + tuning
  ├── [Session 3.1] Run harness, record baselines      [VISUAL CHECK]
  │     (Baselines/PassPayBaselines.md) — Depends on: 2.2
  └── [Session 3.2] Tune pass_bonus_amount to band     [VISUAL CHECK]
        (ConfigData.tres) — Depends on: 3.1

Phase 4: C0 per-distance base pay + re-measure (added 2026-12-22)
  ├── [Session 4.1] ConfigData base-pay exports        [PARALLEL GROUP D]
  │     (ConfigData.gd, ConfigData.tres)
  ├── [Session 4.2] Wire Economy.tscn to ConfigData.tres [PARALLEL GROUP D]
  │     (Scenes/Economy.tscn)
  └── [Session 4.3] Lap-length event                    [PARALLEL GROUP D]
        (GameEvents.gd, Track.gd)
              │
              ▼
  └── [Session 4.4] Economy per-distance base pay      — Depends on: 4.1, 4.2, 4.3
        (Economy.gd, UpgradesMenu.gd)
              │
              ▼
  └── [Session 4.5] Harness: base-pay + pair checks     — Depends on: 4.4
        (Tests/pass_pay_playtest.gd)
              │
              ▼
  ├── [Session 4.6] Run harness, record C0 baselines    — Depends on: 4.5
  │     (Baselines/PassPayBaselines.md)
  └── [Session 4.7] Re-tune pass bonus on new base      — Depends on: 4.6
        (ConfigData.tres, Baselines/PassPayBaselines.md)
```

## Phase 1 — Foundations

### [x] Session 1.1 — ConfigData pass-pay tuning exports `[PARALLEL GROUP A]`
- **Depends on:** None
- **Files to create:** None
- **Files to modify:**
  - `Resources/ConfigData.gd` (add three exports only)
  - `Resources/ConfigData.tres` (set the new defaults)
- **Tasks:**
  1. Add to `ConfigData.gd`:
     - `@export var pass_bonus_amount: int = 2` (money paid per paid clean pass;
       starting value 2, so a pass pays 2× a base lap at the default
       `currentIncomePerLap = 1`).
     - `@export var max_paid_passes_per_kart_per_lap: int = 1` (anti-farm cap).
  2. Leave `pass_pay_enabled` out of `ConfigData` — it is a runtime toggle on
     `Economy`, not tuning.
  3. Mirror the same defaults in `ConfigData.tres` (optional — class defaults apply
     if omitted, but writing them keeps the file self-documenting and matches the
     project's "tuning in ConfigData.tres" convention).
- **Done criteria:** Headless scan exits cleanly with zero script errors; smoke
  run prints `SMOKE ALL DONE` (no behaviour change yet — Economy does not read
  these until Session 1.3).

### [x] Session 1.2 — GameEvents PassBonusPaid signal `[PARALLEL GROUP A]`
- **Depends on:** None
- **Files to create:** None
- **Files to modify:**
  - `Scripts/GameEvents.gd` (add one signal under `# Race` only)
- **Tasks:**
  1. Add `signal PassBonusPaid(passing_vehicle: Node2D, passed_vehicle: Node2D, amount: int)`
     next to `OvertakeCompleted`, so measurement harnesses and future feel UI can
     listen without re-deriving payment.
  2. Do not rename or alter any existing signal (including the misspelled
     `IncreaseCarSpeedMultipier`).
- **Done criteria:** Headless scan exits cleanly with zero script errors; smoke
  run prints `SMOKE ALL DONE` (unused signal is fine — the file already has
  `@warning_ignore("unused_signal")`).

### [x] Session 1.3 — Economy pass-pay logic `[PARALLEL GROUP B]`
- **Depends on:** Sessions 1.1, 1.2
- **Files to create:** None
- **Files to modify:**
  - `Scripts/Economy.gd` (add exports, connections, handler, anti-farm state)
- **Tasks:**
  1. Add exports: `@export var configData: ConfigData` and
     `@export var pass_pay_enabled: bool = true`.
  2. Add state: `var _paid_passes_this_lap: Dictionary = {}` (passing kart →
     int count).
  3. In `_ready()`, connect `GameEvents.OvertakeCompleted` → `OnOvertakeCompleted`
     and `GameEvents.LapCompleted` → `OnKartLapCompleted`, alongside the existing
     connections.
  4. Implement `func OnOvertakeCompleted(passing_vehicle: Node2D, passed_vehicle: Node2D) -> void`:
     - Return early if `pass_pay_enabled` is false.
     - Null/validity-guard both vehicles; return early if either is null or
       `not is_instance_valid`.
     - **Pit-reordering guardrail:** read each vehicle's `laps_completed`
       (via `get("laps_completed")`, default 0). If either is `0`, return without
       paying (pass involved a kart that has not finished a full lap — i.e. a
       freshly spawned/merged kart).
     - **Anti-farm:** `var max_paid := configData.max_paid_passes_per_kart_per_lap`
       if `configData != null` else `1`. If `_paid_passes_this_lap.get(passing_vehicle, 0) >= max_paid`,
       return without paying.
     - `var bonus := configData.pass_bonus_amount if configData != null else 2`.
     - Call `AddMoney(bonus)`, then
       `_paid_passes_this_lap[passing_vehicle] = int(_paid_passes_this_lap.get(passing_vehicle, 0)) + 1`,
       then `GameEvents.PassBonusPaid.emit(passing_vehicle, passed_vehicle, bonus)`.
  5. Implement `func OnKartLapCompleted(vehicle: Node2D) -> void`:
     - `_paid_passes_this_lap.erase(vehicle)` (resets the per-kart cap each lap).
     - Clean up invalid keys: iterate a copy of the dictionary's keys and erase
       any `not is_instance_valid(key)`.
  6. Keep `OnTrackLapComplete`, `OnCheatAddCurrency`, `AddMoney`,
     `OnIncomePerLapChanged`, `OnTrySpendCurrency` unchanged.
- **Done criteria:** Headless scan + smoke run clean (`SMOKE ALL DONE`). Smoke's
  existing money/lap lines unchanged. No new errors from the new connections
  (OvertakeCompleted may or may not fire during smoke; either is fine).

## Phase 2 — Wiring + measurement

### [x] Session 2.1 — Add inline ConfigData sub_resource to Economy.tscn `[PARALLEL GROUP C]`
- **Depends on:** Session 1.3
- **Files to create:** None
- **Files to modify:**
  - `Scenes/Economy.tscn` (add one sub_resource + one property on the node)
- **Tasks:**
  1. Add an ext_resource entry for `Resources/ConfigData.gd` (script) if not
     already declared, mirroring `track.tscn` lines 4/10–12.
  2. Add a sub_resource of type `Resource` with `script = ExtResource(...)` for
     `ConfigData` (mirroring `track.tscn`'s `SubResource("Resource_ucvjy")`).
  3. On the `Economy` node, set `configData = SubResource("...")`.
  4. Do not change any other node or connection.
- **Done criteria:** Headless scan + smoke run clean (`SMOKE ALL DONE`); the
  Economy node loads `configData` (verify by `economy.get("configData") != null`
  in the harness).

### [x] Session 2.2 — Pass-pay playtest harness `[PARALLEL GROUP C]`
- **Depends on:** Sessions 1.3, 2.1
- **Files to create:**
  - `Tests/pass_pay_playtest.gd`
  - `Tests/pass_pay_playtest.tscn`
- **Files to modify:** None
- **Tasks:**
  1. Create `Tests/pass_pay_playtest.tscn` mirroring `catalogue_playtest.tscn`
     (a single `Node` with the script attached).
  2. Create `Tests/pass_pay_playtest.gd` mirroring `catalogue_playtest.gd`'s boot
     (load `main.tscn`, `StartGame`, 4× speed, watchdog) but measuring pass pay:
     - Connect `GameEvents.OvertakeCompleted` → count total passes.
     - Connect `GameEvents.PassBonusPaid` → count paid passes, sum paid money.
     - Find `track`, `economy`, `simulator`.
     - Setup phase: wait 3 s, emit `IncreaseCarAmountForClass(2, &"RentalKart")`,
       wait 2.5 s, emit `IncreaseCarAmountForClass(1, &"SportKart")`, wait 2 s,
       so the field is mixed (~3 Rentals + 1 Sport).
     - Phase OFF (60 real s at 4×): set `economy.pass_pay_enabled = false`;
       record money before, count passes/paid; after 60 s print
       `PASSPAY phase=OFF ... passes= paid=0 money_delta= income_per_min=`.
     - Toggle `economy.pass_pay_enabled = true`.
     - Phase ON (60 real s at 4×): record money before, count passes/paid; after
       60 s print `PASSPAY phase=ON ... passes= paid= money_delta= paid_per_min=
       popup_rate_per_sec= (paid / 60) base_vs_bonus=...`.
     - Anti-farm check: track the max paid passes observed for any single kart in
       one lap; print `PASSPAY antifarm max_paid_per_kart_per_lap_observed=`.
     - Print `PASSPAY ALL DONE` and quit. Watchdog 320 s.
  3. Keep the watchdog quit on timeout. Print one line per phase plus the
     anti-farm line.
- **Done criteria:** Headless run exits and prints `PASSPAY ALL DONE` with no
  script errors; phase OFF shows `paid=0`; phase ON shows `paid>0` when passes
  occur. (If no passes occur in a run, that is a measurement result, not a
  failure — note it in the baselines.)

## Phase 3 — Measurement + tuning

### [x] Session 3.1 — Run harness, record baselines `[VISUAL CHECK]`
- **Depends on:** Session 2.2
- **Files to create:**
  - `Baselines/PassPayBaselines.md`
- **Files to modify:** None
- **Tasks:**
  1. Run `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/pass_pay_playtest.tscn`
     and capture the `PASSPAY` lines.
  2. Write `Baselines/PassPayBaselines.md` with: date, starting
     `pass_bonus_amount`, the OFF vs ON income/min, passes/min, paid passes/min,
     popup rate (paid/sec at 4×; 1× is 1/4 of that), the income split
     (base vs pass bonus) in the ON phase, the observed max paid passes per
     kart per lap, and a one-paragraph read (did pass pay make the player watch
     the pass? did bonuses dominate?).
  3. Note the 1× popup-rate derivation and the transfer caveat (ellipse is a
     measuring stand-in).
- **Done criteria:** Headless run clean; baselines file contains the numbers
  above. Tagged `[VISUAL CHECK]` — orchestrator marks `[~]`, not `[x]`.
- **Visual check (user, in the editor):** Run the game (F5). Press F4 a few
  times, then F2 to 4×. Watch a mixed field (buy one Sport Kart via the upgrades
  menu). Right looks like: when a Sport cleanly passes a Rental, the HUD
  "Earnings" number ticks up by 2 on top of the per-lap base, and the pass
  bonus stays a minority of total income (no spam of paid moments faster than
  about one per second at 4×). Wrong = paid moments spam faster than ~1/s, or
  the bonus dominates income, or a pass on a freshly spawned/merging kart pays
  — record which and stop.

### [x] Session 3.2 — Tune pass_bonus_amount to the band `[VISUAL CHECK]`
- **Depends on:** Session 3.1
- **Files to create:** None
- **Files to modify:**
  - `Resources/ConfigData.tres` (`pass_bonus_amount` only)
- **Tasks:**
  1. Using Session 3.1's baselines, set `pass_bonus_amount` so the pass-bonus
     share of income lands in the design's ~10–25% band (ceiling ~40–50%):
     - If the share is above the ceiling, lower `pass_bonus_amount` (e.g. 2 → 1).
     - If pass money is invisible (share near 0% or players don't notice), raise
       it (e.g. 2 → 3) and re-run Session 3.1's harness to re-record.
  2. Keep `max_paid_passes_per_kart_per_lap = 1` unless the baselines show
     legitimate repeat passes being blocked — then raise to 2 and note why.
  3. Re-run the harness after changing the value and append the new numbers to
     `Baselines/PassPayBaselines.md` (before/after).
- **Done criteria:** Headless scan + harness run clean; baselines file contains
  before/after numbers. Tagged `[VISUAL CHECK]` — orchestrator marks `[~]`,
  not `[x]`.
- **Visual check (user, in the editor):** Replay the mixed field at the tuned
  value. Right looks like: pass money is noticeable but not dominant; no single
  fast kart farms one slow kart more than once per lap; the HUD money moment
  reads as "a pass just paid" rather than noise. Wrong = one tile/kart dominates
  or bonuses still exceed the ceiling — record instead of tuning further.

## Phase 4 — C0 per-distance base pay + re-measure (added 2026-12-22)

These sessions implement the C0 decision (`CoreLoopDesign.md` Decisions: each
completed lap pays `base rate × circuit lap length`, handed over at the lap line),
fix the ConfigData wiring blocker recorded in `Baselines/PassPayBaselines.md`, and
re-measure/tune pass pay on the per-distance base. User-confirmed choices:
fractional base pay is kept in a balance and paid in whole money at the lap line;
"Better Base Pay" adds to the rate (one income tier adds one `base_pay_rate_per_px`
unit, so tier 2 doubles the rate). `currentIncomePerLap` / `IncomePerLapChanged`
keep their existing names as the legacy wire (integer tier, starts at 1).

### [x] Session 4.1 — ConfigData base-pay tuning exports `[PARALLEL GROUP D]`
- **Depends on:** None
- **Files to create:** None
- **Files to modify:**
  - `Resources/ConfigData.gd` (add one export)
  - `Resources/ConfigData.tres` (mirror the new default; keep the existing pass-pay values)
- **Tasks:**
  1. Add to `ConfigData.gd`: `@export var base_pay_rate_per_px: float = 0.00029`
     (money per pixel of lap distance at income tier 1; starting value is a
     placeholder sized so the 3,449.88 px Mugello lap pays about 1.00 money per
     lap, the old placeholder rate).
  2. Mirror `base_pay_rate_per_px = 0.00029` in `ConfigData.tres` next to
     `pass_bonus_amount` and `max_paid_passes_per_kart_per_lap`; do not change
     those two existing values.
  3. Keep `pass_pay_enabled` out of `ConfigData` (runtime toggle on `Economy`).
- **Done criteria:** `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --editor --quit`
  exits cleanly with zero script errors; smoke run prints `SMOKE ALL DONE`
  (no behaviour change yet — Economy does not read the new export until 4.4).

### [x] Session 4.2 — Wire Economy.tscn to ConfigData.tres `[PARALLEL GROUP D]`
- **Depends on:** None
- **Files to create:** None
- **Files to modify:**
  - `Scenes/Economy.tscn` (point `configData` at the `.tres`; remove the inline sub-resource)
- **Tasks:**
  1. In `Scenes/Economy.tscn`, replace the inline `ConfigData` sub-resource
     (`Resource_cfgdata`) with an external resource entry:
     `[ext_resource type="Resource" uid="uid://w703af4mfobl" path="res://Resources/ConfigData.tres" id="..."]`
     (mirroring `Scenes/UpgradesMenu.tscn`'s `UpgradeDatabase.tres` entry).
  2. Set `configData = ExtResource(...)` on the `Economy` node; remove the now
     unused `ConfigData.gd` script `ext_resource` and sub-resource from this scene.
  3. Do not change any other node or connection.
- **Done criteria:** `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --editor --quit`
  exits cleanly with zero script errors; smoke run prints `SMOKE ALL DONE`;
  `economy.get("configData").resource_path` is `res://Resources/ConfigData.tres`
  (checked by the Session 4.5 harness).

### [x] Session 4.3 — Lap-length event `[PARALLEL GROUP D]`
- **Depends on:** None
- **Files to create:** None
- **Files to modify:**
  - `Scripts/GameEvents.gd` (add one signal under `# Race`)
  - `Scripts/Track.gd` (emit it whenever a circuit is applied)
- **Tasks:**
  1. Add to `GameEvents.gd`:
     `signal CircuitLapLengthChanged(lap_length: float)` next to `LapCompleted`;
     do not rename or alter any existing signal.
  2. In `Track.gd` `_apply_circuit(circuit, procedural)`, immediately after
     `simulator.set_circuit(circuit)`, emit
     `GameEvents.CircuitLapLengthChanged.emit(simulator.lap_length)`.
     This covers the initial circuit in `_ready` and every F3 / procedural
     switch because both go through `_apply_circuit`.
- **Done criteria:** `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --editor --quit`
  exits cleanly with zero script errors; smoke run prints `SMOKE ALL DONE` with
  no script errors; smoke's F3 line still reports `lap_changed=true`.

### [x] Session 4.4 — Economy per-distance base pay
- **Depends on:** Sessions 4.1, 4.2, 4.3
- **Files to create:** None
- **Files to modify:**
  - `Scripts/Economy.gd` (replace flat per-lap pay with distance pay)
  - `Scripts/UpgradesMenu.gd` (update the `INCOME_PER_LAP` label text only)
- **Tasks:**
  1. In `Economy.gd`: rename `currentIncomePerLap` to `income_tier: int = 1`
     (keep `OnIncomePerLapChanged(new_income_tier: int)` and clamp with
     `maxi(1, new_income_tier)`); add `var _circuit_lap_length: float = 0.0`
     and `var _base_pay_balance: float = 0.0`.
  2. In `_ready()`, connect `GameEvents.CircuitLapLengthChanged` to
     `OnCircuitLapLengthChanged`; add:
     `func OnCircuitLapLengthChanged(lap_length: float) -> void: _circuit_lap_length = maxf(0.0, lap_length)`.
  3. Add `func _base_pay_rate() -> float`: returns
     `(configData.base_pay_rate_per_px if configData != null else 0.00029) * float(income_tier)`.
  4. Replace `OnTrackLapComplete(_laps_just_completed: int)` body:
     - return if `_laps_just_completed <= 0` or `_circuit_lap_length <= 0.0`;
     - `var earned: float = _base_pay_rate() * _circuit_lap_length * float(_laps_just_completed) + _base_pay_balance`;
     - `var paid: int = int(floor(earned))`;
     - `_base_pay_balance = earned - float(paid)`;
     - `if paid > 0: AddMoney(paid)` (so `CurrencyChanged` fires only when money changes).
  5. Keep `OnOvertakeCompleted`, `OnKartLapCompleted`, `OnCheatAddCurrency`,
     `AddMoney`, `OnTrySpendCurrency`, `pass_pay_enabled` and the guardrails
     (passed kart `laps_completed == 0` or `pit_merge_timer > 0` on either kart,
     anti-farm cap) behaviour unchanged. Remove the temporary per-event `PASSPAY`
     `print(...)` debug lines from `Economy.gd` (`_ready` and `OnOvertakeCompleted`);
     the harness prints its own `PASSPAY` summary lines.
  6. In `UpgradesMenu._format_effects`, change the `INCOME_PER_LAP` label from
     `"Income per lap"` to `"Base pay rate"` so the effect reads
     `+1 Base pay rate per level`.
- **Done criteria:** `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --editor --quit`
  exits cleanly with zero script errors; smoke run prints `SMOKE ALL DONE` with
  no script errors; no new warnings/errors from the new signal connection.
  Numeric base-pay checks happen in Session 4.5.

### [x] Session 4.5 — Harness: base-pay + pair checks
- **Depends on:** Session 4.4
- **Files to create:** None
- **Files to modify:**
  - `Tests/pass_pay_playtest.gd`
- **Tasks:**
  1. At harness start print the effective tuning and wiring:
     `PASSPAY config_path=<economy.configData.resource_path> base_pay_rate_per_px=<...> income_tier=<economy.income_tier> lap_length=<simulator.lap_length> pass_bonus_amount=<...> max_paid_passes=<...>`.
  2. Track per-phase `laps` from `GameEvents.LapCompleted`; accumulate
     `_expected_base_float += base_pay_rate_per_px * income_tier * lap_length`
     for each completed lap (read the same values from Economy's `configData`
     and `income_tier` and `track.simulator.lap_length`).
  3. Track pass counts by class pair on `GameEvents.OvertakeCompleted`:
     use each vehicle's `vehicle_class.class_id` (fallback `"unknown"`), key
     `"Passing->Passed"`; track paid pass counts by pair on `GameEvents.PassBonusPaid`.
  4. Extend each phase `PASSPAY phase=OFF/ON ...` line with
     `laps=<n> base_expected=<snappedf 0.01> base_observed=<money_delta - paid_money> base_diff=<base_observed - base_expected> pairs=<sorted key:count,...> paid_pairs=<sorted key:count,...>`.
     Keep the existing fields (`sim_seconds`, `passes`, `paid`, `money_delta`,
     `income_per_min`, `paid_per_min`, `popup_rate_per_sec`,
     `popup_rate_per_sec_at_1x`, `base`, `bonus`) and the existing anti-farm line
     and `PASSPAY ALL DONE`; reset all per-phase counters at each phase start.
  5. Keep the 320 s watchdog quit and the mixed-field setup (2 Rentals + 1 Sport
     added to the starting kart) and the 60 real-second windows at 4×.
- **Done criteria:** `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/pass_pay_playtest.tscn`
  exits and prints `PASSPAY ALL DONE` with no script errors; `config_path` is
  `res://Resources/ConfigData.tres`; phase OFF shows `paid=0`; phase ON shows
  `paid>0` when passes occur (if no passes occur, record that as a measurement
  result); `absf(base_diff) <= 2` in both phases (allows lap-boundary and
  floor-rounding tolerance).

### [x] Session 4.6 — Run harness, record C0 baselines
- **Depends on:** Session 4.5
- **Files to create:** None
- **Files to modify:**
  - `Baselines/PassPayBaselines.md` (append a new Phase 4 section; keep all earlier sections unchanged)
- **Tasks:**
  1. Run `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/pass_pay_playtest.tscn`
     and capture the `PASSPAY` lines.
  2. Append a section titled `## Phase 4 baselines (C0 per-distance base pay)` with:
     date, effective `base_pay_rate_per_px`, `income_tier`, `pass_bonus_amount`,
     `max_paid_passes_per_kart_per_lap`, circuit/track and `lap_length`, the
     verbatim OFF and ON lines, passes/min and paid/min, passes and paid passes
     by class pair, popup rate at 4× and derived 1×, income split (base vs pass
     bonus) in the ON phase, anti-farm observed maximum, and base-expected vs
     base-observed with `base_diff`.
  3. Write a one-paragraph read: does the pass bonus land inside the ~10–25%
     band (ceiling ~40–50%) on the per-distance base? Note the circuit-length
     neutrality caveat (harness uses the generated ellipse as a stand-in; rate is
     sized for Mugello) and run-to-run pass-count variance.
- **Done criteria:** Harness exits cleanly and prints `PASSPAY ALL DONE`; the
  baselines file contains every number listed above, appended without removing
  earlier sections.

### [x] Session 4.7 — Re-tune pass bonus on the per-distance base
- **Depends on:** Session 4.6
- **Files to create:** None
- **Files to modify:**
  - `Resources/ConfigData.tres` (`pass_bonus_amount` only; `max_paid_passes_per_kart_per_lap` only if 4.6 shows legitimate repeat passes are blocked — then record why)
  - `Baselines/PassPayBaselines.md` (append before/after numbers)
- **Tasks:**
  1. Using Session 4.6's numbers, set `pass_bonus_amount` so the ON pass-bonus
     share of income lands in the ~10–25% band and stays below the ~40–50%
     ceiling: lower it if above the ceiling, raise it if the share is near 0%
     and pass money is invisible. Re-run the harness for each candidate value;
     if pass-count variance swings the share, record every run rather than
     picking one.
  2. Because `Economy.tscn` now points at `ConfigData.tres` (Session 4.2), the
     harness must print the new `pass_bonus_amount` and pay that amount; confirm
     this in the run output. Do not tune `base_pay_rate_per_px` here — its
     0.00029 value is a placeholder for the later class-band/balance pass; if the
     pass bonus alone cannot move the share into the band, record that plainly
     as an open question rather than tuning the base rate.
  3. Keep `max_paid_passes_per_kart_per_lap = 1` unless 4.6 shows legitimate
     repeat passes being blocked.
  4. Append a `### Phase 4 tuning` subsection to `Baselines/PassPayBaselines.md`
     with each run's `pass_bonus_amount`, ON passes/paid, base, bonus, bonus
     share, and the chosen value with a short rationale.
- **Done criteria:** `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --editor --quit`
  exits cleanly with zero script errors; harness run prints `PASSPAY ALL DONE`
  with no script errors and prints the new `pass_bonus_amount`; baselines file
  contains before/after numbers and the chosen value. Session 3.2 stays `[~]`
  until the user confirms its visual check; its old numbers are superseded by
  this section.

**Phase 4 notes / open questions (not blocking):**
- `base_pay_rate_per_px = 0.00029` is a placeholder (Mugello ≈ 1 money/lap).
  Tuning it against the class earning band is the later balance pass (L1).
- `Resources/ConfigData.tres` now drives Economy; `Scenes/track.tscn` still uses
  an inline `ConfigData` sub-resource for boost/pit tuning (same wiring gap,
  separate change, listed under Future improvements).
- The old income-chain rows (`Income Amount`, `Prize Money`, `Sponsorship`)
  still exist in `Resources/UpgradeDatabase.tres` and use the same
  `INCOME_PER_LAP` tier wire; they are frozen by the catalogue decision and are
  not edited here.

## Future improvements (not sessions)

- **Pass popup at the pass location** (floating "+$N" at the corner) — feel
  addition; deferred to the feel-additions list in `CoreLoopDesign.md`. The HUD
  money label is the visible moment in this stage.
- **Stage 2 catalogue entry: Pass-Bonus-Value step** (second capped income step,
  one-shot, slowest payback) — gated on this stage shipping and on the per-lap
  vs per-minute base-pay decision (open question in `CoreLoopDesign.md`). Then a
  small session: one database row + wiring already exists (`INCOME_PER_LAP` path).
- **Stricter pit-reordering guardrail** — if first-lap skipping proves too
  coarse (kills legitimate first-lap passes) or too loose (pit-merge passes still
  pay), replace the `laps_completed == 0` check with a per-kart
  `spawned_from_pit` flag cleared on first lap completion. That is a follow-up
  session touching `Kart.gd` + `RaceSimulator.gd` + `Economy.gd`.
- **Base-pay rate and class-band tuning** — C0 decided the measure (per distance,
  `rate × lap length`); the `base_pay_rate_per_px` starting value is a
  placeholder. Tuning it against the class earning band and the pass-bonus share
  belongs to the later balance pass (L1), not this plan.
- **Wire `Scenes/track.tscn` to `ConfigData.tres`** — Track's boost and pit
  tuning still uses an inline `ConfigData` sub-resource, so `.tres` edits do not
  reach it; same single-source fix as Session 4.2, separate change.
- **A mistake paying nothing / undercut pass paying** — already the default
  (only `OvertakeCompleted` pays, and only on a finished clean pass); no change
  needed. If a pass is aborted mid-way, no payment (the emit only fires at
  completion). Confirm in baselines.
- **Legacy cleanup** of the old global speed/income signals — separate plan.
## Rule change 2026-12-23 (after the Session 3.2 visual check)

The visual check first failed: most overtakes paid nothing, which looked random
to the player. This section replaces the anti-farm and first-lap rules above.

- Every on-track overtake pays `pass_bonus_amount`, lowered from 2 to 1. The
  per-lap cap (`max_paid_passes_per_kart_per_lap`) and the first-lap rule are removed.
- `SimOvertaking._detect_completed_passes` now detects overtakes from track
  position, so passes outside PASS_COMMIT count too. Karts in a pit state are not
  tracked, and the pit merge cooldown still blocks pay.
- `PassPayPopup` shows the paid amount above the passing kart and the HUD
  earnings label flashes.
- The user confirmed the result in the game on 2026-12-23.
- Open: passes are above the ~10-25% income band. Base pay was left unchanged
  for the balance pass (L1). Numbers: `Baselines/PassPayBaselines.md`.
