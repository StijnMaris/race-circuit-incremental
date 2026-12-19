# Upgrade Tree — Shared Root & Free-Direction Layout — Build & Execution Plan

Breaks down [UpgradeTreeDesign.md](../UpgradeTreeDesign.md) (decisions 3 & 6:
one tree as the map, computed layout) and the completed
[UpgradeTreeExecutionPlan.md](UpgradeTreeExecutionPlan.md) into a **5-session**
follow-up that turns the column-based slice into a true PoE-style tree: one
shared income root with branches radiating in any direction, still computed
(not hand-placed), still fog-driven by prerequisites.

**Scope:** layout algorithm + prerequisite restructure + bounds-derived zoom/pan.
No new upgrade rows, no new effects, no economy rebalance beyond the root
prerequisite change, no save changes (levels are stored by saveID — verify in
Session 3), no changes to `Kart.gd` / `RaceSimulator.gd` / `Economy.gd`.

**User decisions (2026-12-17):** root reuses the existing `Better Base Pay`
tile; root unlocks the first car, then the car chain continues; fog still
derives from prerequisite distance (unchanged). Remaining open question Q1
(root cost) is gated below.

Plain-words reminders: a **ring** = one BFS depth from the root (root = ring 0,
its direct children = ring 1, …). An **angular sector** = the slice of the
circle a subtree gets, so branches don't overlap. **Fog** = visibility tier
derived from prerequisite distance (unchanged).

Verified against the real code (2026-12-17): 13 nodes, 5 groups, map 1344×576,
`MIN_ZOOM = 0.666667`, `PAN_LIMIT = (700,500)`, `_steps_away`/`tier_for_steps`
prerequisite-based and layout-independent, `IsOverUpgradeButton` uses a 96 px
circle in unscaled board space. Today there are two roots (`Speed` and
`BuyNextRental`, both empty prerequisites); `BasePayStep` depends on
`BuyNextRental`. The working tree is dirty (`UpgradeDatabase.tres` already
modified) — re-check mtime before editing.

## How to Use This Plan

1. Pick a session whose **Depends on** items are `[x]`. `[~]` does not count.
2. **Parallel sessions:** same `[PARALLEL GROUP]` tag = disjoint files.
3. **Verification after every session:**
   - Parse scan: `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --editor --quit`
   - Runtime smoke: `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/smoke_test.tscn` (must print `SMOKE ALL DONE`)
   - Tabs-only indentation in every `.gd` file touched.
4. `[VISUAL CHECK]` sessions: clean headless run earns `[~]`; user confirms in
   the running game before `[~]` → `[x]`.
5. Session 3 is gated on Q1 (root cost) — do not start until answered.

### Status states

- `[ ]` — Not started, or verification failed.
- `[~]` — Implemented and headless-clean, awaiting visual confirmation.
- `[x]` — Finished and verified (plus user visual confirmation if tagged).

### Out of scope

No new upgrade rows or effects; no economy rebalance beyond the root
prerequisite change; no save changes (verify only); no changes to `Kart.gd`,
`RaceSimulator.gd`, `Economy.gd`, `UpgradeManager.gd`; no removal of the
existing fog tiers or tier colours; no minimap/search; no hand-editing `.uid`
files. Cost tuning beyond Q1's single decision belongs to Session 5's
playtest (constants only).

## Open question

### Q1 — Root cost (blocks Session 3)

Today `Better Base Pay` costs 120 and earns +1 income/lap (the slowest
payback in the shop). Making it the root means it becomes the **first** buy
gate of the whole tree.

**Answer (approved 2026-12-17):** single root, cost 5 (cheap unlock so the
first buy is a quick "ticket to play" and the real choices open up
immediately after; the root is the only first buy by design). Session 2.1
sets `BasePayStep.baseCost = 5`. Tune further in Session 3.1 if needed.

## Dependency & Parallelism Map

```text
Phase 1: Layout algorithm (pure logic, headless-measurable)
  └── [Session 1.1] Radial layout rewrite                [GROUP A]
        Scripts/UpgradeTreeLayout.gd
              │
              ▼
  └── [Session 1.2] Harness: rings, crossings, zoom      [GROUP B]
        Tests/tree_layout_test.gd — Depends on: 1.1
              │
              ▼
Phase 2: Prerequisite restructure + bounds-derived zoom/pan
  ├── [Session 2.1] Root prerequisite restructure        [GROUP C]
  │     Resources/UpgradeDatabase.tres (prereqs only) — Depends on: 1.1
  └── [Session 2.2] Menu bounds-derived zoom/pan         [GROUP C]
        Scripts/UpgradesMenu.gd — Depends on: 1.1
              │
              ▼
Phase 3: Playtest
  └── [Session 3.1] Playtest + tuning                    [VISUAL CHECK]
        Depends on: 1.2, 2.1, 2.2 · Gated on Q1
```

Sessions 2.1 and 2.2 are parallel (disjoint files).

## Phase 1 — Layout algorithm

### [x] Session 1.1 — Radial tree layout `[PARALLEL GROUP A]`
- **Depends on:** None
- **Files to create:** None
- **Files to modify:**
  - `Scripts/UpgradeTreeLayout.gd` (`compute()` only; helpers unchanged)
- **Tasks:**
  1. Replace the column algorithm in `compute()` with a prerequisite-driven
     radial tree:
     - Build the prerequisite graph; treat every node with empty prerequisites
       as a root candidate, but if `BasePayStep` exists, use **only** it as
       the single root (it becomes the trunk).
     - BFS from the root: ring = BFS depth. Multi-root fallback (if no
       `BasePayStep`) keeps today's behaviour for safety.
     - Each node's subtree gets a disjoint angular sector; children sorted by
       `saveID` for determinism; minimum arc spacing of `BLOCK_PITCH` (192 px)
       enforced per ring (ring radius = `RING_PITCH * ring`, with
       `RING_PITCH = 220.0`).
     - Position: `x = center.x + radius * cos(angle)`, `y = center.y + radius * sin(angle)`,
       centre at `(672, 576)` (middle of the old map) so the map stays
       roughly the same size. Root at centre (ring 0).
  2. Add constants `RING_PITCH: float = 220.0` and `TREE_CENTER: Vector2`.
  3. Keep `group_key`, `_steps_away`, `tier_for_steps` unchanged (they are
     prerequisite-based, not layout-based).
- **Done criteria:** `--headless --editor --quit` clean; `compute()` returns
  one position per upgrade, no two positions closer than `BLOCK_PITCH - 1 px`,
  root at centre, deterministic across two calls.

### [x] Session 1.2 — Harness: rings, crossings, zoom `[PARALLEL GROUP B]`
- **Depends on:** Session 1.1
- **Files to create:** None
- **Files to modify:**
  - `Tests/tree_layout_test.gd`
- **Tasks:**
  1. Print per-node: group, ring (BFS depth), angle, x, y.
  2. Print `min_pairwise_distance`, `ring_counts` (nodes per ring),
     `crossing_count` (pairs of tree edges whose segments intersect, excluding
     shared endpoints), `total_width`, `total_height`.
  3. Print `worst_min_zoom` using board area 896×720 (as before) and
     `label_readability_px`.
  4. Add a determinism check: two `compute()` calls produce identical
     positions (print `deterministic=1/0`).
  5. Add a synthetic 20-node test (duplicate the 13 with shifted saveIDs) and
     print `synthetic_20_min_pairwise_distance` + `synthetic_20_worst_min_zoom`
     to confirm the radial algorithm scales (no code change to the .tres).
  6. Keep the 120 s watchdog and `TREE LAYOUT ALL DONE`.
- **Done criteria:** Headless run prints `TREE LAYOUT ALL DONE` with
  `min_pairwise_distance >= 191`, `crossing_count = 0`,
  `deterministic = 1`, and recorded `worst_min_zoom` / `label_readability_px`.
  Record the numbers in the chat summary (they gate Session 2.2's zoom clamp).

## Phase 2 — Prerequisite restructure + bounds

### [x] Session 2.1 — Root prerequisite restructure `[PARALLEL GROUP C]`
- **Depends on:** Session 1.1
- **Files to create:** None
- **Files to modify:**
  - `Resources/UpgradeDatabase.tres` (prerequisites only — re-check mtime first)
- **Tasks:**
  1. Re-check `git status` / mtime; the file is dirty in the working tree.
     Merge, never revert.
  2. Set `BasePayStep.prerequisites = []` (root).
  3. Set `BuyNextRental.prerequisites = [BasePayStep]`.
  4. Set `Speed.prerequisites = [BasePayStep]` (so the global speed branch
     hangs off the root too, matching "branch in different directions").
  5. Leave Sport/GT/Formula prerequisites as they are (Rental → Sport → GT
     → Formula).
  6. Set `BasePayStep.baseCost = 5` (Q1 decision: cheap single-root unlock).
  7. Do not touch any other field, position, or row.
- **Done criteria:** Headless scan + smoke clean (`SMOKE ALL DONE`); the
  smoke's pit-spawn lines unchanged; `UpgradeTreeLayout.compute()` now
  produces a single-root tree (root at centre). Verify save compatibility:
  confirm levels are stored by saveID (grep save code) and state the finding
  in the report.

### [x] Session 2.2 — Bounds-derived zoom & pan `[PARALLEL GROUP C]`
- **Depends on:** Session 1.1
- **Files to create:** None
- **Files to modify:**
  - `Scripts/UpgradesMenu.gd` (zoom/pan constants only)
- **Tasks:**
  1. Replace the hardcoded `MIN_ZOOM = 0.666667` with a value derived from
     `_ensure_layout_positions()` bounds and the board area (896×720), clamped
     to a sane floor (e.g. 0.4) and ceiling (1.0).
  2. Derive `PAN_LIMIT` from the layout bounds in `_compute_reset_pan()` so a
     wider radial map stays pannable; keep the existing clamp call.
  3. Keep `IsOverUpgradeButton`, `_apply_zoom`, buy flow, fog, and
     connections drawing unchanged.
  4. Print `SMOKE zoom click_ok=1` still fires (it already does at min zoom).
- **Done criteria:** Headless scan + smoke clean (`SMOKE zoom click_ok=1` +
  `SMOKE ALL DONE`). Zoom clamp adapts to the new bounds without code changes
  when nodes are added later.

## Phase 3 — Playtest

### [x] Session 3.1 — Playtest: tree shape + tuning `[VISUAL CHECK]`
- **Depends on:** Sessions 1.2, 2.1, 2.2 · **Gated on Q1**
- **Files to create:**
  - `Baselines/UpgradeTreeRadialBaselines.md`
- **Files to modify:**
  - `Scripts/UpgradeTreeLayout.gd` (constants only: `RING_PITCH`,
    `TREE_CENTER`, `BLOCK_PITCH`)
- **Tasks:**
  1. Awe check: first open zoomed out — does it read as a tree with a clear
     root and branches in 3+ directions?
  2. Practical half: time-to-buy under ~30 s; zoom-to-next lands on a buyable
     node; no aimless panning.
  3. Branch legibility: no branch line runs through an unrelated tile; labels
     readable at min zoom.
  4. Root gating: buying `Better Base Pay` reveals/unlocks the car and speed
     branches as expected; fog still hides deeper nodes.
  5. Record in `Baselines/UpgradeTreeRadialBaselines.md`: map dimensions,
     ring counts, crossing count, min pairwise distance, worst_min_zoom,
     time-to-buy, awe outcome, any tuned constants (before/after + on-screen
     effect).
  6. If a check fails, tune one constant per iteration, then re-run the
     failed check.
- **Done criteria:** Headless scan + smoke clean after any tuning; the
  Baselines file contains the measurements above. Tagged `[VISUAL CHECK]`
  — orchestrator marks `[~]`, not `[x]`.
- **Visual check (user, in the editor):** F5, open the Garage. Right looks
  like: a single root (Better Base Pay) sits near the centre; branches radiate
  outward in at least three directions (cars, speed, and room for pit upgrades
  later); no branch line crosses through an unrelated tile; fog hides deeper
  nodes until you buy up a branch; zoom-to-next frames a buyable node; tiles
  stay clickable at min zoom. Wrong = map still reads as columns, or a branch
  line runs through a tile, or the root is off-centre — record which and stop
  tuning.

## Future improvements (not sessions)

- Pit-upgrade branch (fuel/tyre/rig tiles) — Stage 3 gated, needs servicing
  systems first.
- Cross-type gates / keystones (design decision 6) on top of the radial base.
- Level-of-detail labels at min zoom if readability fails.
- Per-kart fork limit (max 3 slots) — needs Stages 1–3 baselines.
- Minimap/search if aimless panning shows up in Session 3.1.
- Re-deciding root cost after measurement.
- Re-deciding fog reveal rule (cluster-on-first-kart-owned) based on awe
  measurement.