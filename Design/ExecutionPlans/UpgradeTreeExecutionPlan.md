# Upgrade Tree UI — Build & Execution Plan

Breaks down [UpgradeTreeDesign.md](../UpgradeTreeDesign.md) and
[UpgradeCatalogueDesign.md](../UpgradeCatalogueDesign.md) into **7 sessions**
(each ~1–2 files). Any future session can pick up the next unchecked item
whose dependencies are `[x]`, verify it, and check it off — only the
orchestrator changes checkboxes.

**Scope of this plan: the first slice only.** The design's full tree (20+ kart
types, cross-type gates, keystones, per-kart fork limit, repeatable sink,
minimap/search, fix-it grouping) is *not* built here. This slice proves the
computed-layout + fog-of-war + zoom + cluster-summary mechanics on today's
13 catalogue tiles, so the awe/practicality checks in
`UpgradeTreeDesign.md` §"How we'll know it works" can actually be run. Later
slices grow the type count and add gates/keystones on top.

Plain-words reminders: a **cluster** = one kart type's group of nodes
(e.g. all Rental tiles); **fog of war** = most nodes hidden at start,
purchases reveal more, recomputed from ownership (never stored separately);
**lit path** = a highlighted line from the start to the frontier of
affordable/next nodes; **zoom-to-next** = a button that frames the next
buyable node.

Verified against the real code while planning (2026-12-16, working tree —
`git status` shows many files modified, including `Scripts/UpgradesMenu.gd`,
`Scripts/UpgradeButton.gd`, `Resources/UpgradeData.gd`; sessions must
re-check `git status` / mtimes before editing, per `AGENTS.md`):

- Today `UpgradesMenu.SpawnTree()` (line 289) places buttons at
  `upgradeData.editorPosition` and `GenerateConnections()` (line 351) draws
  lines between those positions; reveal tiers come from `_steps_away()`
  (line 319) + `_tier_for_steps()`. So grouping, positions and fog all
  already exist in some form — this plan replaces only the *position source*
  and adds zoom + cluster summary, not a rebuild.
- `NODE_BLOCK_RADIUS = 96.0` (`UpgradesMenu.gd:12`); node blocks are ~192 px
  across. At 80+ nodes the map is large and min-zoom readability is the
  main risk (see Risks).
- `UpgradeData` carries `editorPosition: Vector2` (line 10 of
  `Resources/UpgradeData.gd`) and `targetClassId` on its effects; grouping
  by type can be inferred from the first effect's `targetClassId` (empty →
  "Global") for all 13 current rows.
- The detail panel, drag-pan, affordable highlight and tier colours already
  exist and must be preserved (no behaviour change in 2.1/2.2).

## How to Use This Plan

1. Pick a session whose **Depends on** items are `[x]`. `[~]` does not count.
2. **Parallel sessions:** same `[PARALLEL GROUP]` tag = disjoint files, safe to
   run together. No tag = one at a time, in order.
3. **Verification after every session** (from `AGENTS.md`):
   - Parse scan:
     `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --editor --quit`
   - Runtime smoke run:
     `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/smoke_test.tscn`
     (must print `SMOKE ALL DONE`; the harness has a 120 s watchdog — keep it)
   - Tabs-only indentation in every `.gd` file touched (no spaces, no BOM/CR).
4. `[VISUAL CHECK]` sessions: clean headless run earns `[~]`; the user runs
   the game, looks at/presses the session's Visual check line, and confirms.
   Only then `[~]` → `[x]`.
5. Sessions gated on an open question (Q1–Q5 below) must not start until the
   user has answered it at plan approval. Proposed answers are spelled out so
   that, once approved, the session can run without re-reading the code.

### Status states

- `[ ]` — Not started, or verification failed and it needs fixing.
- `[~]` — Implemented and headless-clean, awaiting visual confirmation.
  Not finished; satisfies no `Depends on:`.
- `[x]` — Finished and verified (plus user visual confirmation if tagged).

### Out of scope (design Non-goals / deferred — no session may add these)

No cross-type gates or keystones; no minimap or search; no repeatable sink;
no per-kart fork limit (max 3 slots); no fix-it vs power grouping; no
per-type or per-kart pages; no save-data changes; no new upgrade rows or
cost changes (those belong to the catalogue plan); no wiring of
`AttributeManager`; no removal of the existing reveal tiers or tier colours;
no hand-editing generated `.uid` files; no changes to `Kart.gd`,
`RaceSimulator.gd`, `Economy.gd`, or `UpgradeManager.gd`.

## Open questions (answer before the gated session runs)

### Q1 — Grouping key (blocks Session 1.1)

Today grouping is implicit via `_steps_away` prerequisite chains; the tree
needs a type key per node. `UpgradeData` has no category field; the first
effect's `targetClassId` (empty → "Global") identifies the type for all 13
current rows.

**Answer (approved 2026-12-16):** infer the group from the first effect's
`targetClassId`, falling back to `"Global"` when empty, for slice 1. Add an
explicit `categoryId` field to `UpgradeData` only when a mixed-target tile
appears. No code change needed for the slice either way — only which key
the layout module reads.

### Q2 — Layout source of truth (blocks Session 1.1)

`editorPosition` is hand-placed today and drives `SpawnTree` and
`GenerateConnections`. The design wants computed layout.

**Answer (approved 2026-12-16):** the layout module fully replaces
`editorPosition` in tree mode; the field stays in `UpgradeData` and in the
`.tres` rows untouched (legacy fallback / historical record). No `.tres`
edits in this plan. If computed positions look wrong, tune constants in the
layout module, never the rows.

### Q3 — Fog reveal rule (blocks Sessions 1.1, 2.2)

Today's `_steps_away` gives a ring-per-purchase reveal (ring 0 = available,
ring 1 = visible-locked, ring 2 = marked "?", ring 3+ = hidden). The design
proposes "cluster on first kart owned" and "line by line".

**Answer (approved 2026-12-16):** keep `_steps_away` as the slice-1
baseline (it is already ownership-derived and recomputed), and add the
silhouette only for unowned clusters (see Q4). Re-decide the reveal rule
only after the awe/time-to-buy measurement in Session 3.1.

### Q4 — Locked-type preview (blocks Session 2.2)

Whether an unowned type shows as a silhouette or a full preview.

**Answer (approved 2026-12-16, with modification):** keep the 4 tiers, with
these visual states: invisible → `HIDDEN`; silhouette "?" → `MARKED` for
unowned clusters; visible-but-locked (needs prerequisite) → `VISIBLE_LOCKED`;
affordable → `AVAILABLE` with teal; maxed → `AVAILABLE` with yellow "MAX";
**not affordable → `AVAILABLE` with a new red style** (new `PALETTE_RED`
constant; today this case incorrectly reuses amber). Full `VISIBLE_LOCKED`
for the next node in an owned chain. No new tier is introduced; the red
"can't afford" look is added in Session 2.2.

### Q5 — Zoom scope (blocks Session 2.3)

Real scale transform vs recenter-only.

**Answer (approved 2026-12-16):** real scale transform on the board, with a
clamp and unscaled mouse coordinates, plus a zoom-to-next button.
Recenter-only is too weak to test the awe check (zoomed-out overview).

## Dependency & Parallelism Map

```text
Phase 1: Layout foundation (pure logic, headless-measurable)
  └── [Session 1.1] UpgradeTreeLayout.gd (new)            [GROUP A]
        grouping + template positions + reveal helpers
              │
              ▼
  └── [Session 1.2] tree_layout_test harness (new)         [GROUP B]
        Depends on: 1.1
              │
              ▼
Phase 2: Menu wiring
  ├── [Session 2.1] UpgradesMenu.gd (layout consumer)      [GROUP C]
  │     Depends on: 1.1
  └── [Session 2.2] UpgradeButton.gd (fog visuals)         [GROUP C]
        Depends on: 1.1  (file-disjoint with 2.1)
              │
              ▼
  └── [Session 2.3] UpgradesMenu.tscn + UpgradesMenu.gd (zoom)  [GROUP D]
        Depends on: 2.1
              │
              ▼
  └── [Session 2.4] UpgradesMenu.gd (cluster summary + lit path) [GROUP E]
        Depends on: 2.3, 2.2
              │
              ▼
Phase 3: Playtest
  └── [Session 3.1] Playtest + tuning                      [VISUAL CHECK]
        Depends on: 2.4 · gated on Q1–Q5
```

Sessions 2.1 and 2.2 are parallel (disjoint files). Sessions 2.3 and 2.4
are sequential on `UpgradesMenu.gd`.

## Phase 1 — Layout foundation

### [x] Session 1.1 — Computed layout module `[PARALLEL GROUP A]`
- **Depends on:** None · **Gated on:** Q1, Q2
- **Files to create:**
  - `Scripts/UpgradeTreeLayout.gd` (`class_name UpgradeTreeLayout`,
    `extends RefCounted`)
- **Files to modify:** None
- **Tasks:**
  1. `group_key(upgrade: UpgradeData) -> StringName` returning the first
     effect's `targetClassId`, or `&"Global"` when empty (per Q1).
  2. `compute(upgrades: Array) -> Dictionary` mapping
     `UpgradeData -> Vector2`, grouping by `group_key`, sorting groups
     alphabetically with "Global" last, and laying each group out as a
     vertical column of node blocks: block pitch 192 px (2 ×
     `NODE_BLOCK_RADIUS`), column pitch 288 px, first column at (96, 96).
     Each group's nodes sorted by `saveID` for determinism.
  3. Reveal helpers (pure, ownership-derived, no stored state):
     `_steps_away(upgrade, owned: Dictionary) -> int` mirroring the
     existing logic but taking an explicit owned set, and
     `tier_for_steps(steps: int) -> int` returning the same 4 tiers the
     menu already uses (0 available, 1 visible-locked, 2 marked, 3 hidden).
  4. Constants at top of file: `BLOCK_PITCH`, `COLUMN_PITCH`,
     `FIRST_COLUMN_X`, `FIRST_ROW_Y`, all `const float`.
- **Done criteria:** `--headless --editor --quit` exits cleanly with zero
  script errors; a quick `print()` of `compute()` on the 13 current rows
  shows one column per group, no overlapping rects, and deterministic
  output across two calls. (Full measurement is Session 1.2.)

### [x] Session 1.2 — Layout measurement harness `[PARALLEL GROUP B]`
- **Depends on:** Session 1.1
- **Files to create:**
  - `Tests/tree_layout_test.gd`
  - `Tests/tree_layout_test.tscn`
- **Files to modify:** None
- **Tasks:**
  1. Load `UpgradeDatabase.tres`, call `UpgradeTreeLayout.compute(...)`,
     print a measurement table: group key, node count, min/max x and y,
     total width/height, per-group column x, and whether any two node rects
     (NODE_BLOCK_RADIUS = 96) overlap (`overlap_count`).
  2. Print `worst_min_zoom` = the scale at which the whole map fits a
     1280×720 viewport (`min(1280/width, 720/height)`), and
     `label_readability_px` = `BLOCK_PITCH * worst_min_zoom`.
  3. Add a 120 s watchdog timer that quits the scene (per
     `AGENTS.md` — every headless harness must quit on a watchdog).
  4. Print `TREE LAYOUT ALL DONE` at the end.
- **Done criteria:** Headless run prints `TREE LAYOUT ALL DONE` with
  `overlap_count=0` and a recorded `worst_min_zoom` value; no script errors.
  Record the printed numbers in the chat summary (they gate Session 2.3's
  zoom clamp and Session 3.1's readability check).

## Phase 2 — Menu wiring

### [x] Session 2.1 — Menu consumes computed layout `[PARALLEL GROUP C]`
- **Depends on:** Session 1.1
- **Files to create:** None
- **Files to modify:**
  - `Scripts/UpgradesMenu.gd` (`SpawnTree` + `_compute_reset_pan` +
    `GenerateConnections` only)
- **Tasks:**
  1. In `SpawnTree()`, replace `buttonNode.position = upgradeData.editorPosition`
     with the position from `UpgradeTreeLayout.compute(...)` for that row
     (compute once and cache on the menu, refresh on database change).
  2. In `GenerateConnections()`, use the same cached positions for both
     endpoints instead of `editorPosition`.
  3. In `_compute_reset_pan()`, derive min/max from the cached positions
     instead of `editorPosition`.
  4. Do not change tier colours, pan/drag, buy flow, or the detail panel.
- **Done criteria:** Headless scan + smoke run clean (`SMOKE ALL DONE`); the
  smoke's menu-open segment still prints its money label correctly; no
  behaviour regression (buy still works). Positions are now computed, not
  hand-placed.

### [x] Session 2.2 — Fog visuals on tiles `[PARALLEL GROUP C]`
- **Depends on:** Session 1.1
- **Files to create:** None
- **Files to modify:**
  - `Scripts/UpgradeButton.gd` (style section only)
- **Tasks:**
  1. For unowned clusters (group has no owned node), render the tile as a
     silhouette: desaturated, "?" affordance, tier colour muted — per Q4.
  2. For the next node in an owned chain, keep `VISIBLE_LOCKED` as today.
  3. Add a `PALETTE_RED` constant and a red "can't afford" style in
     `_apply_style()` for `AVAILABLE` tiles where `can_afford == false`
     (today these reuse amber) — bg/border red tint, cost text red.
  4. Add a small reveal flare (scale pulse or modulate flash) when a node
     transitions from hidden/marked to visible, triggered from the existing
     refresh path.
  5. Use `UpgradeTreeLayout.tier_for_steps(...)` with an explicit owned set
     built from the current upgrade levels, instead of the menu's implicit
     `_steps_away(upgradeData, {})`.
- **Done criteria:** Headless scan + smoke run clean. Tier states still
  distinguishable at a glance (verified in Session 3.1's visual check).
  Tagged behaviour-only; visual correctness is Session 3.1.

### [x] Session 2.3 — Zoom on the board `[GROUP D]`
- **Depends on:** Session 2.1
- **Files to create:** None
- **Files to modify:**
  - `Scenes/UpgradesMenu.tscn` (add `ZoomToNextButton` + hint label)
  - `Scripts/UpgradesMenu.gd` (zoom state, scale clamp, unscaled mouse
    coords, hit-test)
- **Tasks:**
  1. Add a `ZoomToNextButton` and a short hint label to the scene (theme-
     driven, no hard-coded palette).
  2. Store `zoom: float` on the menu; apply it as the board's scale. Clamp
     to `[worst_min_zoom_from_Session_1.2, 1.0]`.
  3. Unscale mouse coordinates in the drag/hit-test code so panning and
     clicking still work at every zoom level; `IsOverUpgradeButton` must use
     unscaled positions against `NODE_BLOCK_RADIUS`.
  4. `ZoomToNextButton` frames the nearest affordable/buyable node (scale
     to 1.0 and recenter).
  5. Print `SMOKE zoom click_ok=1` when a tile is successfully clicked at
     min zoom during the smoke run.
- **Done criteria:** Headless scan + smoke run clean, with the new
  `zoom click_ok=1` line. No pan/drag/buy regression. Tagged behaviour;
  zoom feel is Session 3.1.

### [x] Session 2.4 — Cluster summary + lit path `[GROUP E]`
- **Depends on:** Sessions 2.3, 2.2
- **Files to create:** None
- **Files to modify:**
  - `Scripts/UpgradesMenu.gd` (`GenerateConnections` + detail panel
    population only)
- **Tasks:**
  1. Wire cluster ownership: build an owned set from current upgrade levels
     and call `SetClusterOwned(...)` on each tile so the silhouette vs
     visible-locked decision from Session 2.2 actually reflects ownership
     (currently defaulted to false). Swap the menu's implicit
     `_steps_away(upgradeData, {})` tier call to
     `UpgradeButton.TierForOwnedSet(...)` with that owned set.
  2. In `GenerateConnections`, additionally draw a lit path (brighter,
     thicker line) from the start node to the frontier of buyable nodes,
     using the cached positions.
  3. Cluster click: clicking a cluster's header/keystone area populates the
     existing right-hand detail panel with that type's summary (parts,
     status, buy buttons) — reuse the current detail panel, no new page.
  4. Keep the existing single-tile buy flow unchanged (clicking a tile
     still buys; cluster click is a separate hit region).
- **Done criteria:** Headless scan + smoke run clean (`SMOKE ALL DONE`,
  existing SMOKE lines unchanged). Cluster summary text is verified in
  Session 3.1.

## Phase 3 — Playtest

### [x] Session 3.1 — Playtest: awe + practicality + tuning `[VISUAL CHECK]`
- **Depends on:** Session 2.4 · **Gated on:** Q1–Q5
- **Files to create:**
  - `Baselines/UpgradeTreeBaselines.md`
- **Files to modify:**
  - `Scripts/UpgradeTreeLayout.gd` (constants only: pitches, first-column
    offset)
- **Tasks:**
  1. Run the awe check from `UpgradeTreeDesign.md`: first open zoomed out,
     ask "how much game do you think is here?" and "what are you working
     toward?"; record whether the player gestures at the map and names a
     distant type.
  2. Run the practical half: after closing and watching, time how long
     until the next buy (target under ~30 s without aimless panning);
     record zoom-to-next usage.
  3. Record in `Baselines/UpgradeTreeBaselines.md`: map dimensions, node
     count, `worst_min_zoom`, time-to-buy, awe-check outcome, and any
     constant tuned (before/after + on-screen effect).
  4. If a check fails, tune one constant per iteration (block/column pitch,
     first-column offset), then re-run the failed check. Record before/after.
  5. If min-zoom labels are unreadable, that is a recorded finding, not a
     silent fix — propose a level-of-detail follow-up rather than hacking
     around it here.
- **Done criteria:** Headless scan + smoke run clean after any tuning; the
  Baselines file contains the measurements above. Tagged `[VISUAL CHECK]`
  — orchestrator marks `[~]`, not `[x]`.
- **Visual check (user, in the editor):** F5, open the Garage (upgrades
  menu). Right looks like: a zoomed-out overview shows many nodes/types
  with fog hiding most of them; affordable highlight + lit path lead to a
  next buy; zoom-to-next frames a buyable node; buying reveals more (small
  flare); clicking a cluster shows its type summary in the right panel;
  tiles stay clickable at min zoom; no aimless panning needed to find the
  next buy. Wrong = map reads as a finished list, or the next buy takes
  more than ~30 s to find — record which, and stop tuning.

## Future improvements (not sessions)

- Cross-type gates and one keystone per type (needs a gating rule decided).
- Minimap / search (only if aimless panning shows up in Session 3.1).
- Repeatable sink (only if one-shots feel exhausted).
- Per-kart fork limit (max 3 slots: Pace/Fuel/Tyres) — needs Stages 1–3
  baselines.
- Fix-it vs power grouping — needs Stage 3 fix-it tiles to exist.
- Level-of-detail labels at min zoom (if Session 3.1 records unreadable
  labels).
- Silhouette-vs-preview rule change (if Session 3.1 shows the current
  choice is wrong).
- Re-deciding the fog reveal rule (cluster-on-first-kart-owned, line by
  line) based on the awe measurement.
- Growing the type count beyond 13 (separate catalogue/generator work).