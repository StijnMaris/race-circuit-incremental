# Upgrade Catalogue — Build & Execution Plan

Breaks down [UpgradeCatalogueDesign.md](../UpgradeCatalogueDesign.md) and
[GameVision.md](../GameVision.md) into **8 sessions** (each ~1–2 files).
Any future session can pick up the next unchecked item whose dependencies
are `[x]`, verify it, and check it off — only the orchestrator changes
checkboxes.

**Scope of this plan: the Stage 1 first slice only.** The design's full
catalogue also lists Stage 2 (Pass-Bonus-Value step) and Stage 3
(tank/tyre/rig/crew tiles), but those are *not* sessions here: Stage 2
needs the clean-pass-pay system from `CoreLoopDesign.md` (today
`OvertakeCompleted` is emitted but Economy pays per lap only), and
Stage 3 needs the fuel/tyre servicing systems, which do not exist yet
(the only "pit" behaviour today is the `PIT_EXIT` spawn merge in
`RaceSimulator.gd`). Both entries are listed under Future improvements
behind their measured triggers, for a later plan of their own.

Plain-words reminders (full glossary in the design doc): **payback** =
how many racing minutes a tile needs to earn its own cost back in extra
money. **Scope / target class** = who a bought part applies to; this plan
adds a per-effect `targetClassId` (empty = every kart, the old global
behaviour; `&"RentalKart"` / `&"SportKart"` = only that kart type).
**Frozen** = a tile row removed from the upgrade database's list, so it
is never offered for sale; the row's data stays in the file and in git
history, so un-freezing is putting it back in the list.

Verified against the real code while planning (2026-12-10, working tree —
`git status` showed many uncommitted files, including `Scripts/Track.gd`,
`Scripts/UpgradesMenu.gd` and `Scripts/GameEvents.gd`; sessions must
re-check `git status` / mtimes before editing, per `AGENTS.md`):

- Today `Resources/UpgradeDatabase.tres` holds the 10 placeholder rows;
  `UpgradeManager.ApplyEffect` (`Scripts/UpgradeManager.gd:52-66`) has
  **no `CAR_ACCELERATION` branch** (the Acceleration tile buys nothing),
  costs are flat `baseCost` every level (`Purchase`, lines 42–50), and
  the only attribute types are the 4 in `Scripts/GameEnums.gd:3-8`.
- `Kart.gd:22-31` already has `speed_multiplier`,
  `acceleration_multiplier`, `braking_multiplier`, `grip_multiplier`,
  `turn_rate_multiplier` (all default 1.0, never set by any upgrade),
  and `RaceSimulator._eff_top_speed/_eff_accel/_eff_braking/_eff_grip`
  (`Scripts/Track/RaceSimulator.gd:1471-1491`) already reads them.
  So per-class pace parts need **no Kart or RaceSimulator changes** —
  only somewhere to store the bought multiplier per class and set these
  fields. `apply_vehicle_class()` (`Kart.gd:144-156`) copies base stats
  but does not reset the multipliers.
- `Track._spawn_kart(from_pit)` (`Scripts/Track.gd:187-215`) auto-cycles
  the class by `simulator.karts.size() % vehicle_classes.size()` over all
  4 loaded classes (Rental, Sport, GT, Formula). Pit spawns are queued
  as a plain count (`_pending_pit_spawns`, line 40) and held while the
  upgrades menu is open (`_try_spawn_pending`, lines 148–153).
- `AttributeManager.gd` is a broken stub (no-op `OnUpgradePurchased`,
  `UpdateCarSpeed` reads a non-existent `OperationType`). **No session
  in this plan uses or wires it** — pace goes through `GameEvents`, the
  same way global speed does today.
- Legacy `GameEvents.IncreaseCarAmount(amount)` is also emitted by
  `Tests/smoke_test.gd:112,158` and `Tests/slip_baseline.gd:31`. It must
  keep working unchanged (empty class = old auto-cycle), so those
  harnesses need no edits for the queue change.
- The income path for a repriced Base-Pay step already works end to end:
  `INCOME_PER_LAP` effect → `GameEvents.IncomePerLapChanged`
  → `Economy.OnIncomePerLapChanged`. No Economy changes.

## How to Use This Plan

1. Pick a session whose **Depends on** items are `[x]`. `[~]` does not count.
2. **Parallel sessions:** same `[PARALLEL GROUP]` tag = disjoint files, safe to
   run together. No tag = one at a time, in order.
3. **Verification after every session** (from `AGENTS.md`; a parse-only scan
   alone has missed runtime API bugs here, so every session also runs the
   runtime smoke):
   - Parse scan:
     `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --editor --quit`
   - Runtime smoke run:
     `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/smoke_test.tscn`
     (must print `SMOKE ALL DONE`; the harness has a 120 s watchdog —
     keep it, every headless harness must quit on a watchdog timer)
   - Tabs-only indentation in every `.gd` file touched (no spaces, no BOM/CR).
   - Runtime exercise chain for the new API: Session 2.2 extends the smoke
     harness to emit the new signals, so Track-side errors surface there;
     `UpgradeManager`'s new branches get their first runtime exercise when
     the user buys the new tiles in Session 3.1's visual check.
4. `[VISUAL CHECK]` sessions: clean headless run earns `[~]`; the user runs the
   game, looks at/presses the session's Visual check line, and confirms.
   Only then `[~]` → `[x]`.
5. Sessions gated on an open question (Q1–Q3 below) must not start until
   the user has answered it at plan approval. Proposed answers are spelled
   out so that, once approved, the session can run without re-reading the code.

### Status states

- `[ ]` — Not started, or verification failed and it needs fixing.
- `[~]` — Implemented and headless-clean, awaiting visual confirmation.
  Not finished; satisfies no `Depends on:`.
- `[x]` — Finished and verified (plus user visual confirmation if tagged).

### Out of scope (design Non-goals — no session may add these)

No pass-pay system or popup; no fuel/tyre wear, servicing, or pit stations;
no per-kart upgrade pages/UI and no driver screens; no new global speed bonus
for the new tiles (pace is per-class from the first slice); no repeatable
income tiles and no sponsor/grandstand income multipliers; no service-speed
or service-box tiles; no track-surface or meta/prestige tiles; no removal of
the GT/Formula class resources or of `VEHICLE_CLASS_PATHS` (they simply become
unreachable through purchases); no wiring of `AttributeManager`; no save-data
changes (upgrade levels are runtime-only today); no menu regrouping (that is
the later UI pass — Session 2.3 changes effect *text* only); no hand-editing
generated `.uid` files.

## Open questions (answer before the gated session runs)

### Q1 — How many tiles are visible in the first slice? (blocks Session 3.1)

The design says **"5 tiles visible in the first slice"** (lines 54–55, 141),
but its own slice list enumerates more: 2 next-kart choices (Buy next Rental,
Buy next Sport) + 4 per-class pace tiles (Power/Corner × Rental/Sport) +
1 repriced Base-Pay step = **7**. ("5" appears to count the next-kart choice
as one item, and the Base-Pay step is worded as provisional.)

**Proposed answer:** the enumerated list wins — **7 visible tiles** in
Session 3.1 (the 2 next-kart tiles, the 4 pace tiles, 1 Base-Pay step),
all one-shot, all available from the start with no prerequisites (a locked
tile cannot be compared in a first-buy/payback test). If strict 5 was
intended, the design's own fallback applies: cut the Rental pace tiles
first (Session 3.1 then ships Buy-next ×2 + Sport Power/Corner + Base-Pay).
Either way, no code changes — only which rows Session 3.1 writes.

### Q2 — Convert a Rental to Sport in the slice? (blocks Session 3.1 if yes)

The full-catalogue table (line 44) lists "Convert a Rental to Sport" under
Stage 1, but the first-slice list (items 1–3) never mentions it, and no rule
is decided for *which* Rental converts (first spawned? oldest? player-picked
kart — there is no per-kart picking UI).

**Proposed answer:** defer it to Future improvements. The mechanic is small
later (`Kart.apply_vehicle_class` already exists, plus re-applying the
per-class pace multipliers from Session 2.2), but it needs the which-kart
rule decided first. If the user wants it in the slice, it becomes an 8th
tile plus a Track session (new signal, handler picks the first Rental in
`simulator.karts`, no-Rental case = buy does nothing/refused) — say so at
approval and Session 3.1's row list grows by one.

### Q3 — Is the repriced Base-Pay step visible during the slice? (blocks Session 3.1)

Slice item 3 says one repriced Base-Pay step "**may** stay visible … only as
a placeholder so money keeps moving", while Decisions park it "until …
per-lap vs per-minute base pay is settled" (inherited open question).

**Proposed answer:** include it in Session 3.1 as a one-shot placeholder
(+1 income per lap, deliberately the slowest payback in the shop), and
re-decide its existence/price when the base-pay measure is settled. It
costs no code (the `INCOME_PER_LAP` path already works). If the user
prefers it parked now, Session 3.1 simply omits that one row (6 tiles).

## Dependency & Parallelism Map

```text
Phase 1: Foundations (data + events + routing; no visible change yet)
  ├── [Session 1.1] Effect data model            [PARALLEL GROUP A]
  │     (GameEnums.gd, UpgradeEffect.gd)
  ├── [Session 1.2] Class-targeted event signals [PARALLEL GROUP A]
  │     (GameEvents.gd)
  │           │
  │           ▼
  ├── [Session 1.3] UpgradeManager routing       [PARALLEL GROUP B]
  │     (UpgradeManager.gd) — Depends on: 1.1, 1.2
  └── [Session 2.1] Next-kart class choice       [PARALLEL GROUP B]
        (Track.gd) — Depends on: 1.2
              │
              ▼
Phase 2: Track wiring + menu text
  ├── [Session 2.2] Per-class pace on karts      [PARALLEL GROUP C]
  │     (Track.gd, Tests/smoke_test.gd) — Depends on: 2.1, 1.2
  │     (sequential after 2.1: both edit Track.gd)
  └── [Session 2.3] Menu effect text             [PARALLEL GROUP C]
        (UpgradesMenu.gd) — Depends on: 1.1
              │
              ▼
Phase 3: The slice itself
  ├── [Session 3.1] Upgrade database rows + freeze old tiles  [VISUAL CHECK]
  │     (UpgradeDatabase.tres) — Depends on: 1.3, 2.1, 2.2, 2.3 · gated Q1–Q3
  └── [Session 3.2] Slice playtest + price tuning             [VISUAL CHECK]
        (UpgradeDatabase.tres, Baselines/UpgradeCatalogueBaselines.md)
        — Depends on: 3.1
```

## Phase 1 — Foundations

### [x] Session 1.1 — Effect data model: braking/grip types + target class `[PARALLEL GROUP A]`
- **Depends on:** None
- **Files to create:** None
- **Files to modify:**
  - `Scripts/GameEnums.gd` (append two values to `AttributeType` only)
  - `Resources/UpgradeEffect.gd` (add one exported field only)
- **Tasks:**
  1. In the `AttributeType` enum (lines 3–8), append `CAR_BRAKING` and
     `CAR_GRIP` **after** `INCOME_PER_LAP`. Append-only matters:
     `UpgradeDatabase.tres` serializes enum ints (e.g. Income Amount has
     `attributeType = 3`), so existing values must not renumber.
  2. In `UpgradeEffect.gd` add
     `@export var targetClassId: StringName = &""` (camelCase to match the
     file's existing fields), with a one-line comment: empty = applies to
     every kart (legacy/global); otherwise only karts whose
     `VehicleClassData.class_id` matches (e.g. `&"RentalKart"`,
     `&"SportKart"` — see `Resources/Vehicles/*.tres`).
- **Done criteria:** `--headless --editor --quit` exits cleanly with zero
  script errors; smoke run prints `SMOKE ALL DONE` (no behaviour change:
  every existing row loads with the default empty `targetClassId`).

### [x] Session 1.2 — Class-targeted event signals `[PARALLEL GROUP A]`
- **Depends on:** None
- **Files to create:** None
- **Files to modify:**
  - `Scripts/GameEvents.gd` (add five signals under `# Car` only)
- **Tasks:**
  1. Add exactly these signals (amount-first, mirroring the existing
     `IncreaseCarAmount(amount)` / `IncreaseCarBaseSpeed(amount)` style;
     for the pace signals `amount` is a **fraction**: `0.10` means +10%):
     - `signal IncreaseCarAmountForClass(amount: int, classId: StringName)`
     - `signal IncreaseClassSpeedMultiplier(amount: float, classId: StringName)`
     - `signal IncreaseClassAccelerationMultiplier(amount: float, classId: StringName)`
     - `signal IncreaseClassBrakingMultiplier(amount: float, classId: StringName)`
     - `signal IncreaseClassGripMultiplier(amount: float, classId: StringName)`
  2. Do not rename or alter any existing signal (including the misspelled
     `IncreaseCarSpeedMultipier` — it stays, untouched).
- **Done criteria:** Headless scan exits cleanly with zero script errors;
  smoke run prints `SMOKE ALL DONE` (unused signals are fine — the file
  already has `@warning_ignore("unused_signal")`).

### [x] Session 1.3 — UpgradeManager routing for targeted effects `[PARALLEL GROUP B]`
- **Depends on:** Sessions 1.1, 1.2
- **Files to create:** None
- **Files to modify:**
  - `Scripts/UpgradeManager.gd` (`ApplyEffect` + one helper only; `Purchase`
    cost handling unchanged — every slice tile is `maxLevel = 1`, so flat
    `baseCost` is correct for now; cost growth is a Future improvement)
- **Tasks:**
  1. Add a helper `func _effect_fraction(upgradeEffect: UpgradeEffect) -> float`
     returning the fraction form of a percent-style effect:
     `PERCENT_ADD` → `valuePerLevel / 100.0`; `MULTIPLIER` → `valuePerLevel`
     (mirrors the existing conversion at lines 59–63, where Track applies
     it as `× (1 + amount)`); `FLAT_ADD` → `0.0`.
  2. `CAR_AMOUNT`: if `targetClassId == &""` keep the legacy
     `IncreaseCarAmount.emit(int(effectValue))`; otherwise emit
     `GameEvents.IncreaseCarAmountForClass.emit(int(effectValue), upgradeEffect.targetClassId)`.
  3. `CAR_SPEED`: if untargeted, keep the existing block (lines 55–63)
     byte-for-byte in behaviour. If targeted: `FLAT_ADD` →
     `push_warning(...)` naming the upgrade/effect and emit nothing
     (a targeted flat speed bonus is not a supported combo — never fail
     silently); `PERCENT_ADD`/`MULTIPLIER` → emit
     `IncreaseClassSpeedMultiplier(_effect_fraction(...), targetClassId)`.
  4. `CAR_ACCELERATION` (the currently dead branch): if targeted and
     percent-style, emit `IncreaseClassAccelerationMultiplier(...)` the
     same way — this is the wiring the design requires for the Power tile.
     If untargeted, `push_warning(...)` instead of today's silent no-op.
  5. New `CAR_BRAKING` / `CAR_GRIP` branches: targeted percent-style emits
     `IncreaseClassBrakingMultiplier` / `IncreaseClassGripMultiplier`;
     untargeted or targeted-flat → `push_warning(...)`, no emit.
  6. `INCOME_PER_LAP` branch unchanged.
- **Done criteria:** Headless scan and smoke run clean (`SMOKE ALL DONE`);
  old global tiles still buy and behave as before in the smoke's menu-open
  segment. Note: the new branches have no runtime caller until Session 3.1
  writes tiles that use them — their runtime exercise is Session 3.1's
  visual check, so this session is verified by scan + unchanged legacy path.

## Phase 2 — Track wiring + menu text

### [x] Session 2.1 — Next-kart choice: class-aware pit spawn queue `[PARALLEL GROUP B]`
- **Depends on:** Session 1.2 (the signal only — this session is file-disjoint
  from Session 1.3 and does not depend on `UpgradeManager` code)
- **Files to create:** None
- **Files to modify:**
  - `Scripts/Track.gd` (spawn queue + `_spawn_kart` + one new handler only)
- **Tasks:**
  1. Replace `var _pending_pit_spawns: int = 0` (line 40) with
     `var _pending_pit_spawn_classes: Array[StringName] = []`
     (empty `&""` entries mean "legacy auto-cycle class").
  2. `_queue_pit_spawn()` → `_queue_pit_spawn(classId: StringName = &"")`:
     append `classId`, then `_try_spawn_pending()`. `_try_spawn_pending()`:
     pop the **front** entry (`pop_front()`, buy order preserved) and call
     `_spawn_kart(true, classId)`. Cooldown (`PIT_SPAWN_INTERVAL`) and
     upgrades-menu-open hold behaviour unchanged.
  3. `_spawn_kart(from_pit: bool)` → `_spawn_kart(from_pit: bool, classId: StringName = &"")`.
     Preset selection: if `classId != &""`, use a new helper
     `_preset_for_class(classId) -> VehicleClassData` (loop
     `vehicle_classes`, match `preset.class_id == classId`, return `null`
     if none); otherwise keep today's cycle expression
     (`vehicle_classes[simulator.karts.size() % vehicle_classes.size()]`).
     If the helper returns `null`, fall back to that same cycle expression.
     Everything else in `_spawn_kart` (pit placement, double
     `apply_vehicle_class`/`_apply_global_speed_to` re-apply, boost
     assignment) unchanged.
  4. Connect the new signal in `_ready()` next to line 96 and add
     `func OnIncreaseCarAmountForClass(amount: int, classId: StringName)`
     looping `_queue_pit_spawn(classId)`. Change legacy
     `OnIncreaseCarAmount` (lines 377–379) to loop `_queue_pit_spawn(&"")`
     — its signal, and the calls from `Tests/smoke_test.gd` /
     `Tests/slip_baseline.gd`, keep working with the old auto-cycle classes.
  5. The initial `_ready` spawn (`_spawn_kart(false)`, line 101) stays
     as-is (default `&""` → first cycle entry, RentalKart).
- **Done criteria:** Headless scan + smoke clean. Smoke must still print
  the existing pit-spawn lines unchanged: `pit_spawn_while_menu_open
  karts=1` (boot kart only, menu open), `pit_spawn_after_menu_close
  karts=3`. No visual check — no tile buys a classed kart until Session 3.1.

### [x] Session 2.2 — Per-class pace multipliers applied to karts `[PARALLEL GROUP C]`
- **Depends on:** Sessions 2.1, 1.2 — sequential after 2.1 **because both
  edit `Scripts/Track.gd`** (explicitly not parallel with it)
- **Files to create:** None
- **Files to modify:**
  - `Scripts/Track.gd` (per-class multiplier store + four handlers +
    one apply helper + one call site in `_spawn_kart`)
  - `Tests/smoke_test.gd` (append catalogue checks only; keep the 120 s watchdog)
- **Tasks:**
  1. Add four stores next to `_base_speed_bonus`/`_global_speed_multiplier`
     (lines 45–46): `_class_speed_multipliers`, `_class_acceleration_multipliers`,
     `_class_braking_multipliers`, `_class_grip_multipliers`, each
     `Dictionary` mapping `StringName` classId → `float` (default 1.0).
  2. Add `_apply_class_pace_to(kart: Kart)`: return early if kart or
     `kart.vehicle_class` is null; read `kart.vehicle_class.class_id` and set
     `kart.speed_multiplier`, `kart.acceleration_multiplier`,
     `kart.braking_multiplier`, `kart.grip_multiplier` from the stores
     (`float(store.get(classId, 1.0))`). These fields already exist
     (`Kart.gd:23-31`) and `RaceSimulator._eff_*` already reads them —
     do not touch `Kart.gd` or `RaceSimulator.gd`.
  3. Add handlers `OnIncreaseClassSpeedMultiplier(amount: float, classId: StringName)`
     and the acceleration/braking/grip equivalents, connected in `_ready()`
     beside lines 97–98. Each: multiply the stored value by `(1.0 + amount)`,
     then `_apply_class_pace_to(kart)` for every kart in `simulator.karts`
     whose `vehicle_class.class_id == classId` (null-guard `vehicle_class`).
  4. Call `_apply_class_pace_to(kart)` in `_spawn_kart` after the final
     `apply_vehicle_class` / `_apply_global_speed_to` re-apply block
     (just before the `kart.boost_multiplier` assignment, line 214), so a
     pit-spawned kart inherits parts bought for its class. Do not modify
     `_apply_global_speed_to` or the legacy global handlers — the old
     global tiles are frozen in Session 3.1 and those fields stay harmless.
  5. Extend `Tests/smoke_test.gd` after the `pit_spawn_after_menu_close`
     print and before the F3 switch block: record kart count per
     `class_id`; emit `GameEvents.IncreaseCarAmountForClass.emit(1, &"SportKart")`
     with the menu closed, wait ~1.6 s, print
     `SMOKE catalogue sport_spawn_delta=<n>`; then emit the four pace
     signals for `&"SportKart"` with amount `0.10` and print
     `SMOKE catalogue pace sport_speed_mult=<x> sport_accel_mult=<x> rental_speed_mult=<x>`
     (first Sport kart vs a Rental kart, `snappedf(..., 0.01)`).
- **Done criteria:** Headless scan + smoke clean, with
  `sport_spawn_delta=1`, sport multipliers `1.1`, rental speed multiplier
  `1.0`, and all pre-existing SMOKE lines unchanged. This is the runtime
  exercise for the new signals on the Track side.

### [x] Session 2.3 — Menu effect text for new attribute types `[PARALLEL GROUP C]`
- **Depends on:** Session 1.1 (uses `targetClassId`; file-disjoint from 2.2)
- **Files to create:** None
- **Files to modify:**
  - `Scripts/UpgradesMenu.gd` (`_format_effects` only, lines 487–510)
- **Tasks:**
  1. In the `attributeType` match, add `CAR_BRAKING` → `"Braking"` and
     `CAR_GRIP` → `"Grip"` (today both would fall through to the default
     `"Speed"` label — wrong text for the Corner tiles).
  2. When `effect.targetClassId != &""`, prefix the attribute name with the
     class label `String(effect.targetClassId).replace("Kart", "")`
     (`&"RentalKart"` → `Rental`, `&"SportKart"` → `Sport`), e.g.
     `Rental Braking +10% per level`, `Sport car` for a targeted
     `CAR_AMOUNT` effect. Untargeted text unchanged.
  3. No other menu changes: no regrouping, no new buttons (UI pass territory).
- **Done criteria:** Headless scan + smoke clean (the smoke opens the menu
  at lines 107–111; its money-label line must still print correctly).
  Text correctness is seen in Session 3.1's visual check.

## Phase 3 — The slice itself

### [x] Session 3.1 — Upgrade database: 7 slice tiles, old 10 frozen `[VISUAL CHECK]`
- **Depends on:** Sessions 1.3, 2.1, 2.2, 2.3 · **Gated on Q1–Q3** — do not
  start until the user has answered them at plan approval (proposed answers:
  7 tiles, Convert deferred, Base-Pay placeholder included)
- **Files to create:** None
- **Files to modify:**
  - `Resources/UpgradeDatabase.tres` (the `upgrades` array and its rows only)
- **Tasks:**
  1. Remove the 10 old rows from the `upgrades` array (Speed, Acceleration,
     Max Speed, Turbo, Overdrive, Boost, Extra Car, Income Amount,
     Prize Money, Sponsorship). That freezes them: `UpgradeManager._ready`
     only levels rows in the array and `UpgradesMenu.SpawnTree` only draws
     rows in the array. Leave all other files (including
     `Resources/Vehicles/*.tres` and `VEHICLE_CLASS_PATHS`) untouched.
  2. Add these 7 rows. All `maxLevel = 1`, all `prerequisites` empty (every
     tile available from the start, so first-buy choice is real), positions
     spread on the existing ~333 px grid. Costs/effect sizes below are
     **starting hypotheses from the design's bands, repriced in Session 3.2**
     — they live only in this file, never in code:
     - `saveID = &"BuyNextRental"`, name "Buy Rental Kart",
       effect `CAR_AMOUNT` FLAT_ADD 1, `targetClassId = &"RentalKart"`,
       `baseCost = 5` (today's Extra Car cost, the anchor), pos (400, 500)
     - `saveID = &"BuyNextSport"`, name "Buy Sport Kart",
       effect `CAR_AMOUNT` FLAT_ADD 1, `targetClassId = &"SportKart"`,
       `baseCost = 50` (10× Rental, inside the design's 8–15× band), pos (400, 833)
     - `saveID = &"RentalPower"`, working name "Rental Power Kit",
       effects `CAR_SPEED` PERCENT_ADD 10 + `CAR_ACCELERATION` PERCENT_ADD 10,
       both `targetClassId = &"RentalKart"`, `baseCost = 25`, pos (733, 500)
     - `saveID = &"RentalCorner"`, working name "Rental Corner Kit",
       effects `CAR_BRAKING` PERCENT_ADD 10 + `CAR_GRIP` PERCENT_ADD 10,
       both `targetClassId = &"RentalKart"`, `baseCost = 25`, pos (733, 833)
     - `saveID = &"SportPower"`, name "Slingshot Gearbox" (design's example),
       effects `CAR_SPEED` + `CAR_ACCELERATION` PERCENT_ADD 10,
       both `targetClassId = &"SportKart"`, `baseCost = 75`, pos (1066, 500)
     - `saveID = &"SportCorner"`, name "Carbon Brake Pads" (design's example),
       effects `CAR_BRAKING` + `CAR_GRIP` PERCENT_ADD 10,
       both `targetClassId = &"SportKart"`, `baseCost = 75`, pos (1066, 833)
     - `saveID = &"BasePayStep"`, working name "Better Base Pay",
       effect `INCOME_PER_LAP` FLAT_ADD 1, `baseCost = 120` (deliberately
       the slowest payback in the shop — above every pace tile), pos (400, 1166)
  3. Sanity checklist before finishing: every new effect is a supported
     combo from Session 1.3 (targeted `CAR_AMOUNT` flat 1, targeted pace
     `PERCENT_ADD`, or `INCOME_PER_LAP`); no targeted `FLAT_ADD` pace
     effects; no row references a removed row as prerequisite.
- **Done criteria:** Headless scan + smoke clean (`SMOKE ALL DONE`, existing
  SMOKE lines unchanged — the smoke's catalogue checks from Session 2.2 must
  still pass against the new database). Tagged `[VISUAL CHECK]` —
  orchestrator marks `[~]`, not `[x]`.
- **Visual check (user, in the editor):** Run the game (F5). Press **F4**
  (the money cheat) a few times so you can afford tiles, then open the
  upgrades menu. Right looks like: exactly the 7 tiles above are visible
  and buyable, correctly labelled (e.g. "Sport Braking +10% per level"),
  and none of the old 10 tiles appears. Buy **Buy Sport Kart**, close the
  menu — a blue Sport kart merges in from the pit lane within about a
  second. Buy **Sport Power**, watch at 4× (F2 cycles speed): the Sport
  visibly catches/pulls out harder within seconds. Buy **Rental Corner**:
  Rental braking/dive visibly changes. Buy **Better Base Pay**: the next
  completed lap pays 2 money instead of 1 on the HUD. Every tile shows
  MAXED after one buy and cannot be rebought. Wrong = any bought tile
  shows no visible change within seconds at 1×/4× — stop and report which
  tile (a silent dead tile must never ship).

### [x] Session 3.2 — Slice playtest: measure payback, then reprice `[VISUAL CHECK]`
- **Depends on:** Session 3.1
- **Files to create:**
  - `Baselines/UpgradeCatalogueBaselines.md`
- **Files to modify:**
  - `Resources/UpgradeDatabase.tres` (`baseCost` / `valuePerLevel` only)
- **Tasks:**
  1. Playtest window A (all-Rental): in F5, buy only Rental tiles; run
     ~5 sim-minutes (4× via F2 is fine). Window B (mixed): buy a Sport kart
     plus at least one Sport pace tile; run ~5 sim-minutes. Per window
     record in the Baselines file: passes counted while watching (the paid
     moments — count the clean overtakes you see), money earned per
     sim-minute from HUD deltas (note any F4 cheat money separately — it
     must not count as earned), the first tile bought in the session and
     the stated track reason ("the Sport will make passes", "brakes so it
     can dive"), and whether each pace tile's effect was noticed
     unprompted at 1×/4×. Label this honestly as a single-session read,
     not statistics. Note the transfer caveat from the design: today's
     authored circuit is a measuring stand-in, prices set here are a
     legacy baseline to re-judge when generated corner-complex circuits land.
  2. Compute payback per tile (`cost ÷ measured extra income-per-minute`
     for that tile, same field/window where measurable) and reprice in the
     `.tres` to the design's bands: pace parts ~3–6 min payback; Sport kart
     ~4–6 min and ~8–15× the first Rental's cost; Base-Pay step clearly
     **slower** than the pace band. Guardrails: if one tile takes every
     first buy, reprice it (or its neighbours) before anything else; if a
     pace effect is invisible at 4×, raise its `PERCENT_ADD` (10 → 15) or
     drop the tile — never leave a silent tile. Keep all tiles one-shot
     and supported combos only.
  3. Write `Baselines/UpgradeCatalogueBaselines.md`: the two windows'
     counts (passes/min, income/min, first buy), before/after prices per
     tile, the chosen prices and why, and what would move each number.
- **Done criteria:** Headless scan + smoke clean after repricing; the
  Baselines file contains the before/after numbers above. Tagged
  `[VISUAL CHECK]` — orchestrator marks `[~]`, not `[x]`.
- **Visual check (user, in the editor):** Replay the mixed-field window at
  the repriced values. Right looks like: Sport catches the Rental and
  passes are readable at 4×; bought pace parts are noticeable without
  prompting; no single tile feels like the automatic first buy; the
  Base-Pay step is something you buy sometimes, for a reason, not first
  every time. Wrong = passes don't rise vs all-Rental, or one tile still
  dominates — record that instead of tuning further.

## Future improvements (not sessions)

- **Convert a Rental to Sport tile** — deferred pending Q2's which-kart
  rule; then a small Track session (`apply_vehicle_class` + Session 2.2's
  pace re-apply) and one database row.
- **Stage 2 catalogue entry: Pass-Bonus-Value step** (second and last
  capped income step, one-shot, slowest payback) — gated on the Stage 2
  clean-pass-pay system existing (separate CoreLoop plan; the popup/
  spotlight at the pass is a feel cue there, not a tile) and on the
  per-lap vs per-minute base-pay decision (Q3).
- **Stage 3 tiles: Tank size ×2 classes, Tyre durability ×2 classes,
  +1 fuel rig / +1 tyre crew (global)** — gated twice over: the
  fuel/tyre servicing systems must exist (separate CoreLoop Stage 3
  plan), and measured pit + queue time must exceed ~10–15% of earning
  time. Rig/crew *count* before service *speed*; efficiency,
  worn-grip retention, service-speed and service-box tiles only if
  endurance/count alone can't fix the observed bottleneck.
- **Repeatable-step cost growth** (next level ≥ ~2× previous) — only if a
  repeatable tile is ever proposed; needs a cost field on `UpgradeData`,
  `UpgradeManager.Purchase` using it, and menu/button cost displays
  reading the *next-level* cost instead of flat `baseCost`. All slice
  tiles are one-shot, so flat cost is correct today.
- **Part naming pass** — fun names and per-class flavour text for the
  Rental tiles (Sport's example names are already in Session 3.1), after
  the slice proves the tiles are visible; decide then whether Power ever
  splits into named sub-parts.
- **Per-kart upgrade slots** (max 3: Pace/Fuel/Tyres, one active part per
  slot) — revisit only after Stages 1–3 baselines exist; UI belongs to
  the UI pass, not this plan.
- **Menu grouping** (fix-it tiles surfaced against visible bottlenecks vs
  plain-power always available) — design with the UI pass (TODO); the
  catalogue only guarantees both groups will exist.
- **Legacy cleanup** — removing the now-unused global speed/income signals
  and handlers and the `AttributeManager` stub, in one explicit session
  touching `GameEvents.gd`/`Track.gd`/`UpgradeManager.gd` together, only
  once the old tiles are confirmed gone for good.
- **Driver/staff, track surface/layout, and meta tiles** — deferred
  behind their existing triggers in `CoreLoopDesign.md`; not catalogue
  sessions until those systems exist. Prune an item from this list when
  its session ticks `[x]` in a later plan.
