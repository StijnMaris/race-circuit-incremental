# Upgrade Tree Design

**Status:** decided on direction and constraints; draft on open questions. Do not implement from this doc yet.
**Related:** [UpgradeCatalogueDesign.md](UpgradeCatalogueDesign.md), [CoreLoopDesign.md](CoreLoopDesign.md), [GameVision.md](GameVision.md)

## Problem

The player watches idle karts earn money and, mid-watch, decides what to buy next. With 20+ kart types, the upgrade surface becomes enormous. It must feel vast and worth coming back to (awe, infinite-playability feel), while still letting the player find and make the next right buy in seconds without a race-finish pause to study a menu. What shape of UI makes a 20+ type catalogue feel like an endless map rather than a finished list?

## Facts (checkable in code/docs)

- Today's Garage (`Scenes/UpgradesMenu.tscn`) is one pannable board; tiles are hand-placed via `editorPosition` on `UpgradeData`; reveal tiers (available / visible-locked / marked / hidden) already exist.
- Each `UpgradeData` already carries `targetClassId` (empty = global, otherwise e.g. `&"RentalKart"`), and `UpgradeManager` routes targeted vs global effects separately. Grouping by type is nearly free in data; the hand-placed board is the expensive part.
- No grouping/category field exists on `UpgradeData` today (inferred from the first effect's target).
- `CoreLoopDesign.md` decides: per-class parts by default; global scope only for shared things (rigs, crews, ≤2 capped income steps); no per-kart pages in first tests; max 3 per-kart slots (Pace/Fuel/Tyres) is a later candidate only; ~15 purchasable types / 5-tile first slice; Tank/Tyre/rig tiles enter at Stage 3 behind a measured pit-time trigger.
- `UpgradeCatalogueDesign.md` decides per-tile cuts (no repeatable flat income, no bare `+5% grip` tiles, no duplicate global multipliers); "catalogue explosion" mitigation (class templates, max 3 per-kart slots, one active part per slot, either/or); fix-it vs plain-power both exist but menu grouping is open.
- Field cap ~8 karts in tests (`GameVision.md` open question).
- User clarification: no races with starts/finishes; earning is continuous; the upgrades screen is where the player acts.

## Proposal

One Path of Exile-style upgrade tree as the map, computed from a repeating template, with fog-of-war discovery driven by what the player owns. Clicking a cluster opens that type's summary in the existing right-hand detail panel. Orientation aids (affordable highlight, lit path to frontier, zoom-to-next-buy) keep the tree huge without making it hard to navigate.

## Decisions (user-confirmed) with rationale

1. **End goal is 20+ kart types.** `~15` and "five-class" in older docs are Stage-1 slice counts, not ceilings. The 2-class test scope stays small on purpose.
   *Rationale:* the long-term game is much bigger than the current slice; docs must not cap it.
2. **Reject per-type pages.** *Rationale:* pages make the game look finished/small; awe needs an incomprehensible map; cross-type comparison dies behind tabs.
3. **One tree as the map; cluster click opens the type summary in the right-hand detail panel.** Panel stays a summary (parts, status, buy buttons) — not a hidden full page.
4. **Fog-of-war discovery.** Most nodes hidden at start; purchases reveal more. Reveal rules derive from what you own (recomputed, never stored separately). Silhouettes/outlines hint at more beyond the fog. Discovery is felt (small flare/animation).
5. **Orientation without shrinking the tree.** Keep the affordable highlight; add a lit path from start to frontier; add a zoom-to-next-buy button. Defer search/minimap.
6. **Computed layout, not hand-placed.** Repeating 3–4 node template per type + shared trunk + cross-type gates. "Template + keystone" middle path: repeating skeleton + one unique node per type + a few cross-type gates.
7. **Per-tile cuts survive.** Size comes from many types × few nodes each. No repeatable flat income, no bare `+5% grip` tiles, no duplicate global multipliers.
8. **Per-kart pages remain a non-goal.** A cluster per type is not a page per kart.
9. **Field cap ~8 karts in tests still applies.** Types beyond that are advertised by the tree, not on track.

## Rejected alternatives

- **Per-type pages:** comprehension over awe; at 20+ tabs become a filing cabinet; cross-type mix hidden; looks finished.
- **One flat list/grid:** hunting problem compounds; no spatial memory; can't show "infinite".
- **Pure hand-placed tree (today's form):** doesn't scale past ~25 nodes; fake prerequisite chains get invented to draw lines; contaminates pricing.
- **Pure bespoke clusters (no template):** 20 hand-designed clusters is a huge design/balance cost; risks inconsistency.

## Open questions (not decided)

- Template vs bespoke vs hybrid (leaning hybrid per decision 6, but not locked).
- Whether forks stay real late via limited per-kart slots (max 3 per kart, Pace/Fuel/Tyres) or another limit/respec.
- Locked types as silhouettes vs fully previewed.
- Whether a non-income repeatable sink exists to sustain the feeling after one-shots are bought.
- Whether search/minimap ever earn their place.
- Menu grouping for fix-it vs power (open, assigned to the UI pass).
- Fog reveal rule: ring per purchase, type cluster on first kart owned, line by line, or other.
- Whether lit path + zoom-to-next is enough orientation, or a minimap is needed sooner.

## Hypothesis (unverified)

- *Hypothesis:* a fogged, computed tree produces more awe and more named next goals than a paged catalogue at the same type count. Check: the A/B below.

## How we'll know it works (observable checks)

- **Awe check:** first open zoomed out → ask "how much game do you think is here?" and "what are you working toward?" Works if they gesture at the map, name a distant type, and can't say where it ends.
- **Practical half:** after closing and watching, do they return and buy within ~30 s without panning aimlessly? Count time-to-buy and zoom-to-next usage.
- **A/B:** pages-20 vs tree-80 on the same player; ask which they'd still play tomorrow (stated, weak) and whether they can name a next goal (behavioural, stronger). Tree wins if it produces a named goal pages didn't.
- **Aspiration proxy:** can they point at an unaffordable node and say "I'm saving for that"? If yes, the tree is doing its job; if no, it's noise.
- **[VISUAL CHECK]** once built: a human opens the Garage, does a targeted buy after watching a kart struggle, and a mix choice (next Rental vs Sport part), and explains each.

## Doc-update notes

For `UpgradeCatalogueDesign.md` and `CoreLoopDesign.md`:

- Re-read "~15 purchasable types" as a Stage-1 slice count, not the end state.
- The "five-class" assumption is superseded for the end goal; keep the 2-class test scope.
- Carry forward per-tile cuts, per-class scope, no per-kart pages, field cap, and the open fix-it grouping question unchanged.
- Add a link to this doc from `UpgradeCatalogueDesign.md`'s open-questions section.

## Future-first rule

Design for the 20+ end goal and the fog-of-war tree, not today's 2-type pannable board. Today's form (hand-placed tiles, reveal tiers, detail panel) is the legacy baseline for measurements only; the board's pan-only navigation and hand positions are placeholders to be replaced by computed layout + zoom.