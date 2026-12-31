# Car Parts Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the 28 one-time kits with 70 car parts (5 per car, 3 named tiers each) that make a maxed car about as fast as the next car.

**Architecture:** Parts are ordinary `UpgradeData` entries in `Resources/UpgradeDatabase.tres` with `maxLevel = 3`, so buying, saving, cards and level marks already work. `Track.gd` gets two new per-class stats (tyre life, fuel range) and ranks cars on a full track with their parts included. A small static class, `CarParts`, turns old kits into parts when a save loads.

**Tech Stack:** Godot 4.8, GDScript, headless test scenes in `Tests/`.

**Spec:** `Design/CarPartsDesign.md` (part names, tier names, all numbers)

## Global Constraints

- Follow `AGENTS.md`: tabs, typed GDScript, no comments unless a silent trap, tuning notes go in `Design/TuningNotes.md`.
- `saveID` = kit prefix + the part name in PascalCase, letters and digits only: `MX5Gearbox`, `JunkLawnmowerEngine`, `Hypercar` + `BrakeByWire`. Prefixes: `Junk Rental Sport MX5 S2000 GT4 Formula4 Super GT3 LMP2 Hypercar Formula2 MP4 Formula1`.
- Retired ids (`<prefix>Power`, `<prefix>Corner`) are never used again.
- New enum values go at the **end** of `GameEnums.AttributeType`; the `.tres` stores the numbers. `UpgradeManager.ApplyEffect` and `UpgradesMenu._format_effects` treat everything `>= LAP_PAY` as income, so the new values must be handled before those checks.
- Every test scene has a watchdog timer, and new ones finish in about a minute.
- Godot: `& "C:\Godot\Godot_v4.8-stable_win64.exe" --headless --path . res://Tests/<name>.tscn 2>&1 | Select-Object -Last 50`. Run independent test scenes at the same time, at most 4 at once.
- After adding a `class_name`, run `--headless --editor --quit` once before the tests.
- Work on a branch, not `master`. Commit after each task only if the user has said commits are fine.

## Review Focus

- An old save with kits loads: matching parts at tier 1, nothing else lost, no "unknown upgrade" warning. (Task 3)
- A new car is bought while the track is full of maxed older cars: it waits, and the garage says what to do. (Tasks 2, 5)
- A part is bought for a waiting car: it comes in without another purchase. (Task 2)
- A car joins the track after its parts were bought, or after a load: it has all six stats, including tyre life and fuel range. (Task 1)
- Long part and tier names fit the card and the panel. (Task 5)

---

### Task 1: Tyre life and fuel range per car type

**Files:**
- Modify: `Scripts/GameEnums.gd`, `Scripts/GameEvents.gd`, `Scripts/UpgradeManager.gd`, `Scripts/Track.gd`, `Scripts/Kart/Kart.gd`, `Scripts/Track/Sim/SimPitstop.gd` (`_deplete_wear`)
- Test: create `Tests/car_parts_test.gd` and `.tscn`, set up like `Tests/full_track_test.gd` (same boot, `_check`, watchdog; prints `PARTS DONE failures=N`)

**Interfaces:**
- Produces: `GameEnums.AttributeType.CAR_TYRE_LIFE`, `CAR_FUEL_RANGE`; signals `IncreaseClassTyreLife(amount: float, classId: StringName)`, `IncreaseClassFuelRange(amount: float, classId: StringName)`; `Kart.tyre_life_multiplier: float = 1.0`, `Kart.fuel_range_multiplier: float = 1.0`; `Track._add_class_bonus(multipliers: Dictionary, amount: float, class_id: StringName) -> void`

- [x] **Step 1: Write the failing tests**
  - `_test_tiers_add_up`: emit `IncreaseClassSpeedMultiplier(0.08, &"MX5")` 3 times, spawn an MX-5, `speed_multiplier` is `1.24` (within 0.0001; today it is 1.2597).
  - `_test_wear`: two Junk Karts, one with `tyre_life_multiplier = 1.3` and `fuel_range_multiplier = 1.3`, same `tyre_care`, `guide_speed` and slice. After one `_deplete_wear`, the plain kart's tyre loss and fuel loss are each `1.3` times the other's.
  - `_test_late_car`: emit both new signals with `0.1` for `&"GT3"`, then spawn a GT3: both multipliers are `1.1`. An LMP2 stays at `1.0`.
- [x] **Step 2: Run `car_parts_test`.** Expected: fails on the missing signals.
- [x] **Step 3: Implement.** `_add_class_bonus` does `multipliers[class_id] = get(class_id, 1.0) + amount`, applies pace to every car of that class, then calls `_try_spawn_pending()`. The four existing class handlers and the two new ones become one-liners that call it. `_apply_class_pace_to` also sets the two new kart fields. In `_deplete_wear`, multiply `fuel_span` by `fuel_range_multiplier` and divide `tyre_wear` by `tyre_life_multiplier`. In `ApplyEffect`, both new types need a target class and a percent, with the same warnings as `CAR_GRIP`.
- [x] **Step 4: Run `car_parts_test`, `driver_upgrades_test`, `smoke_test` at the same time.** Expected: 0 failures.
- [x] **Step 5: Commit** "Add tyre life and fuel range per car type"

### Task 2: Rank cars on a full track with their parts

**Files:**
- Modify: `Scripts/Kart/VehicleClassData.gd`, all 14 `Resources/Vehicles/*.tres`, `Scripts/Track.gd` (`_class_earning`, `_retire_slower_kart`)
- Test: `Tests/car_parts_test.gd`

**Interfaces:**
- Consumes: the class multiplier dictionaries and `_add_class_bonus` from Task 1
- Produces: `VehicleClassData.parts_pace_share: float = 0.0`; `VehicleClassData.earning(stat_bonus: float = 0.0) -> float`, returning `paid_px_per_sec * (1.0 + parts_pace_share * stat_bonus) * pay_multiplier`; `Track._class_stat_bonus(class_id: StringName) -> float`, the average of the speed, acceleration, braking and grip multipliers minus 1

- [x] **Step 1: Write the failing tests** (club track, 8 places, all four stats raised together)
  - `_test_maxed_car_keeps_place`: 8 MX-5s with `+0.24`: `would_race(&"S2000")` is false and `would_race(&"GT4")` is true.
  - `_test_part_brings_waiting_car_in`: buy 1 S2000, it waits. Emit `+0.05` on all four stats for `&"S2000"`, run 10 s: 1 S2000 and 7 MX-5s race, 1 MX-5 waits.
  - `_test_stock_order`: with no parts, `earning()` of every class is `paid_px_per_sec * pay_multiplier`.
- [x] **Step 2: Run it.** Expected: `would_race(&"S2000")` is true, so it fails.
- [x] **Step 3: Implement.** `_class_earning` passes `_class_stat_bonus`. `_retire_slower_kart` compares with `_class_earning(class_id)` instead of `vehicle_class.earning()`. Set `parts_pace_share` in each `.tres` from the spec's "Pace share" column.
- [x] **Step 4: Run `car_parts_test`, `full_track_test`, `nested_tracks_test` at the same time.** Expected: 0 failures.
- [x] **Step 5: Commit** "Count car parts when a full track picks its cars"

### Task 3: The 70 parts, and old saves

**Files:**
- Create: `Scripts/CarParts.gd`
- Modify: `Resources/UpgradeData.gd`, `Resources/UpgradeDatabase.tres`, `Scripts/SaveManager.gd`
- Test: `Tests/car_parts_test.gd`, `Tests/save_test.gd`

**Interfaces:**
- Produces: `UpgradeData.tierNames: PackedStringArray` (empty for everything that is not a car part); `CarParts.is_part(upgrade: UpgradeData) -> bool` (true when `tierNames` is not empty); `CarParts.convert_kits(saved: Dictionary, upgrades: Array[UpgradeData]) -> Dictionary`

- [x] **Step 1: Write the failing tests**
  - `_test_part_data`: there are 70 parts, 5 per class over 14 classes. Each has `maxLevel == 3`, 3 tier names, `costGrowth == 2.0`, the spec's tier 1 price, and one prerequisite. No `saveID` ends in `Power` or `Corner`. All `saveID`s in the database are unique.
  - `_test_stat_totals`: for each class, the sum of `valuePerLevel * 3` over its parts equals the spec's stat total for each of speed, acceleration, braking and grip (within 0.01).
  - `_test_convert_kits`: `{"MX5Power": 1, "BuyNextMX5": 2}` becomes `{"BuyNextMX5": 2, "MX5IntakeExhaust": 1, "MX5Gearbox": 1}`. `{"LMP2Corner": 1}` becomes `{"LMP2CarbonDiscs": 1, "LMP2LowDragBody": 1}`, and `{"LMP2Power": 1}` does not give `LMP2LowDragBody`. A part already at tier 2 stays at 2. The input dictionary is not changed.
  - In `save_test`: write a version 1 slot with all 28 kits and every `BuyNext` at 1, load it. No kit id is left, every converted part is at tier 1, money and cars are the same, and it saves as version 2.
- [x] **Step 2: Run both.** Expected: fail, 0 parts found.
- [x] **Step 3: Add the data.** Per part:
  - **Prerequisite:** Go 1 and Corner 1 need the car's `BuyNext...`. Go 2 needs Go 1, Corner 2 needs Corner 1, and part 5 needs the second part of the chain named in the spec.
  - **Effects:** percent type, `targetClassId` = the car's `class_id`. `valuePerLevel` = stat total / 3, or / 6 when two parts share the stat. `CAR_TYRE_LIFE` and `CAR_FUEL_RANGE` = 10.
  - **Name and text:** `displayName` is the part name only. `description` starts with the car, e.g. "Your MX-5s pull harder out of corners", in the style of the kit texts.
  - **Icons:** engine `ico_power_kit`, turbo or hybrid `ico_turbo`, gearbox, chain, clutch or exhaust `ico_acceleration`, brakes `ico_braking`, suspension or axle `ico_corner_kit`, wing, floor or body `ico_cornering`, tyres `ico_tyre_care`, fuel `ico_fuel_care`.
  - Delete the 28 kits and their effects, and update the `upgrades` array.
- [x] **Step 4: Implement `convert_kits`.** A Power kit gives tier 1 of that class's parts that have speed or acceleration and no braking or grip. A Corner kit gives tier 1 of the parts that have braking or grip. Call it in `SaveManager._load_slot` before `restore_levels`. Set `SaveManager.VERSION = 2`, so an older copy of the game does not erase the parts.
- [x] **Step 5: Run `car_parts_test`, `save_test`, `economy_upgrades_test`, `tree_layout_test` at the same time.** Expected: 0 failures, and `tree_layout_test` reports `crossing_count=0 edge_tile_hit_count=0` and no overlaps. If not, swap which chain part 5 hangs behind for the reported car, and update the spec table.
- [x] **Step 6: Commit** "Replace the car kits with five parts per car"

### Task 4: Measure and tune the pace

**Files:**
- Create: `Tests/diag_part_pace.gd` and `.tscn`, based on `Tests/diag_class_earnings.gd`
- Modify: `Resources/UpgradeDatabase.tres`, `Resources/Vehicles/*.tres`, `Design/CarPartsDesign.md`, `Design/TuningNotes.md`

**Interfaces:**
- Consumes: the parts from Task 3 and `parts_pace_share` from Task 2

- [x] **Step 1: Write the harness.** For each class: 6 drivers, 2 timed laps, same seed, stock and then with every part at tier 3 (applied through `UpgradeManager.ApplyEffect`). Print `PARTPACE <class> stock=<px/s> maxed=<px/s> gain=<%> target=<px/s> off=<%> share=<gain / stat total>`. The target is the next car's stock px/s from the same run, or stock x the spec's percentage. An optional class list on the command line lets it run as 3 processes at once.
- [x] **Step 2: Run it.** Expected: 14 lines.
- [x] **Step 3: Tune.** For any class more than 3% off, change the stat total and split it over the parts by the Task 3 rule. Re-run only those classes until every `off` is within 3%.
- [x] **Step 4: Copy the results.** Set each `parts_pace_share` to the printed share. Update the spec's number table and the totals in `_test_stat_totals`. Put the measured lines in `TuningNotes.md`.
- [x] **Step 5: Check the prices.** Run `diag_price_pacing` on this branch and on `master`, and note both whole-game times in `TuningNotes.md`. Do not change prices here; report the difference to the user.
- [x] **Step 6: Run `car_parts_test` and `full_track_test`.** Expected: 0 failures.
- [x] **Step 7: Commit** "Tune car parts so a maxed car matches the next one"

### Task 5: Garage text

**Files:**
- Modify: `Scripts/UpgradesMenu.gd` (`_show_effects`, `_format_car_effect`, `_format_effects`, `_refresh_status`)
- Test: `Tests/car_parts_test.gd`, `Tests/shot_garage.gd`

**Interfaces:**
- Consumes: `UpgradeData.tierNames`, `CarParts.is_part`

- [x] **Step 1: Write the failing tests** (select `MX5Tyres` and read the labels)
  - Level 0: head is `Next tier: Street`. Level 1: `Next tier: Semi-Slick`. Level 3: `Fitted: Race Slick`.
  - Level 0 effect text: `+4% grip, +10% tyre life`. Level 3: `+12% grip, +30% tyre life`. A fuel part reads `+10% fuel range`.
  - `EcoSponsorStickers` still says `Each level`.
  - An owned car that has to wait shows `Upgrade this car or make room for more`.
  - Every part's name fits its card in 2 lines at the minimum font size (use `UpgradeNode._name_fits`).
- [x] **Step 2: Run it.** Expected: fails with head `Each level`.
- [x] **Step 3: Implement.** Add the two new types to `_format_car_effect`, and make `_format_effects` send them there before the `>= LAP_PAY` check. Shorten any part name that does not fit, in the database and the spec.
- [x] **Step 4: Run `car_parts_test` and `shot_garage`** (`shot_garage` without `--headless`). Look at cropped `states` and `full` shots: no overlapping cards, readable names, ropes in order. Compare its refresh and frame times with `master`, since the board goes from 83 to 125 cards.
- [x] **Step 5: Commit** "Show part tiers in the garage"

### Task 6: Docs and a full check

**Files:**
- Modify: `AGENTS.md` (upgrade data line), `Design/UpgradeCatalogueDesign.md` (the "pace collapses to 2 tiles per class" decision now points to `CarPartsDesign.md`), `Design/SaveGameDesign.md` (version 2, kit conversion), `Design/CarPartsDesign.md` (status), `TODO.md` (G4 kits part done; G5 still open; E1 gains part icons)

- [x] **Step 1: Update the docs above.**
- [x] **Step 2: Run every pass/fail scene, 4 at a time:** `car_parts_test`, `full_track_test`, `nested_tracks_test`, `save_test`, `economy_upgrades_test`, `driver_upgrades_test`, `tree_layout_test`, `smoke_test`. Expected: 0 failures, no script errors.
- [x] **Step 3: Commit** "Document car parts"
- [ ] **Step 4: Ask the user to play:** buy a car, buy 2 or 3 tiers, and watch whether the car is visibly quicker.
