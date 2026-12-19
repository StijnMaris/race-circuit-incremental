# Art Style Design

Status: decided — 2026-12-17 (user confirmed: native 1 px world grid base, SubViewport retro toggle optional, free screenshot gate first)
Vision doc: [GameVision.md](GameVision.md)
Related: [UI pass plan](ExecutionPlans/UIPassExecutionPlan.md) (pixel-flavoured flat UI already decided), [CoreLoopDesign.md](CoreLoopDesign.md), [ThreePathCruiseDesign.md](ThreePathCruiseDesign.md)

## Problem

The game currently has no committed art style: it mixes real-circuit photos (Mugello/Spa/Silverstone) as track backgrounds, a procedural renderer that draws flat coloured ribbons, one tinted kart sprite, and a recently re-skinned pixel-flavoured UI. `GameVision.md` lists "Art style, and whether desktop-only is assumed" as an open question, and explicitly says the current placeholder sprite is not a presentation commitment. The player-facing question is: **what should the owner see on screen moment to moment, and which pixel-art approach makes the racing (passes, mistakes, crashes, wear) readable and satisfying to watch — while being buildable mostly in code, on desktop only, and surviving the move to procedural corner-complex circuits and 20+ kart types?**

## Proposal

**Recommended base style: native 1 px world grid, fixed full-field camera, borrowed 2 px design unit from the UI.** In plain words: keep the world at the full 1920×1080 resolution (one art pixel = one screen pixel), but design every stroke, outline and shadow on the same 2 px unit the UI already uses, so karts (~18×36 art px) have enough pixels to carry class identity, heading and a readable outline, while the track stays crisp. Effects are event-driven and pooled. No SubViewport, no camera zoom as the base.

**Why this over a chunky low-res grid:** the vision ranks clean overtakes first and visible mistakes second, and plans 20+ kart types. A 2× or 3× world grid shrinks a kart to ~9×18 or ~6×12 art px, which is too few pixels for a class silhouette or a 2 px accent stripe, and makes 40 karts mush together. Performance is not the deciding factor: the sim (not drawing) is the bottleneck at 4×, and 100 sprites from one atlas are cheap. The track draw is static. So choose on readability and future fit, not draw calls.

**The chunky "retro" look is still available as a reversible toggle:** render the world into a 960×540 (or 640×360) SubViewport and upscale with Nearest. That pixelises the procedural geometry for free. It is a later, opt-in "retro mode", not the foundation, because it starves kart identity. Design the art so it survives both (disciplined 2 px strokes, sprite-based karts, no per-circuit hand snapping).

**First step before any code (free gate):** pixelate 2–3 1080p screenshots of a generated circuit at candidate grids (640×360, 480×270) with a 12–16 colour palette and show them to 2–3 people. Ask "can you tell a pass from a bump, and kart A from kart B?" without explaining. If it reads badly even static, change palette/scale before code; if well, proceed.

## Player experience

- **Moment-to-moment:** the owner watches the field from above. Karts are the largest moving objects, each with a clear class colour and silhouette, a 2 px outline and an offset shadow. A pass forming shows as a kart closing on another's tail with a speed tail; a spin shows rotation plus a dust ring and a short badge; wear shows as dithered puffs and fading pace before a kart pits. The track feels like *a place you own*: skid scars linger on the asphalt, pit boxes have crew pixels, the start/finish checker and kerbs frame the circuit.
- **Session shape:** first minutes — the whole circuit and all karts visible, no camera to learn, no zoom to chase. Mid-game — at 8–16 karts the field stays readable; at 40 karts the palette and silhouettes keep classes apart. Long-term — bigger circuits add slices, not a new render approach; prestige tiers can recolour without new art; 20+ types slot in as new silhouettes × accent colours.
- **Visible cue:** class identity by chassis silhouette first, colour second (amber Rental, teal Sport, off-white GT, graphite Formula with amber stripe). Every kart has a near-black outline plus an offset shadow. Desaturate a screenshot to grayscale: karts must still pop from asphalt, kerb and runoff.

## Core loop impact

No new loop. This replaces a placeholder presentation (photos + one tinted sprite) with a committed style, and it supports the earn→spend→grow loop by making the paid moments (passes, mistakes, pit merges) the most readable things on screen. It sits under all future work (fuel/tyre wear, pit stations, 20+ types, bigger circuits) without re-doing the art each time.

## Decisions (recommended — pending user confirmation)

- Decided (recommended): **native 1 px world grid, fixed full-field camera** — because readability of passes/mistakes and room for 20+ types outweigh chunky authenticity, and performance is not the bottleneck.
- Decided (recommended): **2 px design unit borrowed from the UI** (kerbs 4 px, outlines 2 px, shadows offset 2 px) — so world and HUD read as one product.
- Decided (recommended): **class identity by code-drawn chassis silhouettes** at 36×72 px (2× the original 18×36 canvas). ~6 chassis archetypes × 4 accent colours (24+ identities). Rental amber, Sport teal, GT off-white, Formula graphite+amber stripe. Matches `RaceTheme.tres` palette. Karts are drawn nose-up in `KartArt.gd` and rotated +90° at runtime so the nose points along heading 0.
- Decided (recommended): **event-driven effects, pooled** (spin = rotation + dust ring + badge; wide/off-track = dirt puff + capped skid segment; wear = dithered 2×2–4×4 px puffs ≤ 0.35 alpha). No continuous trails except skid scars.
- Dropped: **SubViewport "retro mode"** — removed by user decision 2026-12-18; the chunky-pixel toggle did not produce a usable result and is not part of the final design. Native 1 px grid is the only presentation mode.
- Decided (recommended): **free screenshot pixelation gate first**, before any code.

## Alternatives considered

- **Chunky SubViewport at 2×/3× (production lens Option B)** — rejected as the base: shrinks karts to ~9×18 or ~6×12 art px, too few for class silhouettes or a readable accent stripe, and 40 karts crowd. Kept as the reversible "retro mode" toggle.
- **"Pit-lane diorama" at 3× (feel lens Option 1)** — rejected as the base: same pixel-starvation problem, and it fights the 20+ types and wear visuals. Its spectacle elements (skid scars, speed tails, pit crew pixels, lived-in track) are adopted into the native-grid style.
- **Native-res chunky vector with no sprites (production lens Option C)** — rejected: a curved ribbon from float slices shows uneven widths and half-pixel seams unless every width is hand-snapped per circuit; consistency drifts as circuits grow. Sprites + disciplined strokes instead.
- **Action-lens zoomed camera (readability lens Option C)** — rejected as base: camera motion in an idle game fights "watch the field" and costs a second of readability per transition. Worth adding later as an opt-in cinematic mode, not the base presentation.
- **Pixelating the real-circuit photos** — rejected outright: throwaway, and tuned contrast on a photo looks wrong on a generated ribbon. All judgement must be on a generated circuit.

## Numbers / tuning

| Name | Starting value or range | Why this starting point | What would move it |
| ---- | ----------------------- | ----------------------- | ------------------ |
| World grid | 1 art px = 1 screen px (1920×1080) | Max art pixels for karts and 20+ types; performance is not the bottleneck | Move to 2× SubViewport only if the user prefers chunky authenticity after the screenshot gate |
| Design unit | 2 px (UI + world) | Matches the already-decided UI pass; one product | — |
| Kart art size | ~48×64 px (48 wide × 64 long) | 3:4 ratio, closer to a real kart's proportions; 2.67× width and 1.78× height vs original 18×36; gives room for wheels, cockpit, body curves, and edge shading | Bigger if types need more identity; the canvas keeps the chunky pixel look at 1:1 scale |
| Outline | 2 px near-black | Reads at 4× speed; matches UI borders | 1 px if it crowds small karts |
| Shadow | offset (2,2), 40% alpha | Depth without noise | Remove if it clutters at 40 karts |
| Kerb width | 4 px, brightness capped ~0.6 | Today's 0.85–0.9 kerbs compete with karts for attention | Narrow/widen by circuit type |
| Track corridor | 60–77 screen px (unchanged) | Already tuned around bumps/lanes; do not retune for art | — |
| Particle budget | ≤ 8 particles/kart, ≤ 1 s lifetime (≤ 320 at 40 karts) | Smoke/dirt are the draw-call risk (up to 80 emitters today) | Pool into one `MultiMeshInstance2D` if draw calls exceed budget |
| Effects lifetime at 4× | scale lifetime by 1/time_scale | Smoke lifetime 0.65 s is fixed while motion scales, so effects stretch 4× in world distance otherwise | — |
| Draw-call budget | ≤ 150 calls, ≤ 2 ms render CPU, 60 fps at 40 karts / 4× | Verify with `Performance.get_monitor(RENDER_TOTAL_DRAW_CALLS_IN_FRAME)` in a headless harness with a watchdog quit | — |
| Retro toggle (optional) | 960×540 (S=2) or 640×360 (S=3) SubViewport, Nearest upscale | Pixelises procedural geometry for free; reversible | S=2 default if adopted (avoids 3 px vs 2 px UI mismatch); S=3 for more retro punch |
| Palette | 12–16 colours for the screenshot gate; ~6–8 for the final world | Limited palette is the pixel-art signature | Expand only if types need more distinction |

Values live in `Resources/ConfigData` / the renderer constants / `RaceTheme.tres`, never hard-coded in scripts without a config path. Mark anything unmeasured as a hypothesis.

## Non-goals

- No 20+ kart types now (current 4 classes); the style must *support* them later, not deliver them.
- No pit/fuel/tyre visuals, no animation beyond direction frames, no UI rework (UI is already pixel-flavoured).
- No particles redo beyond pooling/budgeting.
- No asset pipeline, atlas tooling, or artist commissioning (mostly procedural/code-drawn). Kart sprites are code-drawn in `KartArt.gd`.
- No sim, economy, or upgrade changes.
- No photo backgrounds in the final style (procedural circuits are the end state).
- No camera zoom as the base presentation (opt-in cinematic mode only, later).

## Open questions

- Does the user prefer crisp pixel art (native grid) or chunky retro (SubViewport) once they have seen both side by side? → the screenshot gate answers this.
- Rotation shimmer at native grid: accept smooth rotation, or add 8+ direction frames? (Hypothesis: 8 directions is enough for top-down karts; shimmer is acceptable at 4×.)
- (Removed) Retro toggle — dropped by user decision.
- Opt-in cinematic zoom mode later: partially answered in [FollowCamDesign.md](FollowCamDesign.md) (click entry, manual exit, integer 2× zoom, no rotation/slow-mo, procedural-only v1). Still open there: dead zone, hold time, boost availability while following, authored-track support, and whether following one kart stays interesting (dwell test).
- Wear visual budget at 40 karts: decals vs effects, and whether skid scars persist or fade.
- Whether kart sprites are baked into one atlas (batching) given per-sprite `modulate` tint in Godot 4.

## How we'll know it works

- Hypothesis: a native grid with 2 px strokes and class silhouettes makes passes and mistakes readable at 4× → Check: 40-kart frame at 4×, human identifies the leading pair and any spun kart in under 2 seconds, and names at least 3 of 4 classes from silhouette alone → Wrong if: karts blur into one mass or classes are indistinguishable.
- Hypothesis: the style reads as one product with the UI → Check: grayscale desaturation test — karts pop from asphalt/kerb/runoff; no element competes at kerb brightness → Wrong if: kerbs or particles outshine karts.
- Hypothesis: the free screenshot gate predicts the code result → Check: people who pick a grid in the screenshot test still prefer it after seeing the live prototype → Wrong if: static preference reverses in motion (then trust the live result).
- Hypothesis: pooling particles keeps draw calls ≤ 150 at 40 karts / 4× → Check: headless harness with watchdog quit, read `RENDER_TOTAL_DRAW_CALLS_IN_FRAME`.

## Risks

- **Pixel-starvation if we go chunky:** 2×/3× grids are hard to reverse for type identity once 20+ sprites exist. Mitigation: keep sprites as separate 18×36 sources and render them through the SubViewport only in retro mode, so the base stays crisp.
- **Stroke discipline drift:** native grid only looks like pixel art if every stroke is a 2 px multiple. Risk of half-pixel seams on curved ribbons. Mitigation: snap in the renderer; verify with a kerb-width sample (≤ 1 px variance around a lap).
- **False positive from the native-res reskin:** a chunky look at native res can "read well" without being pixel art. Mitigation: the screenshot gate tests true pixel grids first; if the user wants authenticity, adopt the SubViewport toggle.
- **Rotation shimmer** at native grid. Mitigation: 8+ direction frames or accept smooth rotation; test at 4×.
- **Per-sprite modulate breaking batching** in Godot 4. Mitigation: bake class tints into the atlas; verify draw calls.
- **Palette too limited for 20+ types** later. Mitigation: silhouette-first identity (6 chassis × 4 colours) leaves room; expand palette only if needed.

## Handoff

**Decided (recommended, pending your confirmation):** native 1 px world grid, fixed full-field camera, 2 px design unit, class identity by chassis silhouette × accent colour, event-driven pooled effects, SubViewport retro toggle kept optional, free screenshot gate first.
**Still open:** chunky vs crisp preference (screenshot gate), rotation handling, retro toggle scope, cinematic zoom mode, wear budget, atlas batching.
**Doc:** `Design/ArtStyleDesign.md`
**Next step (separate):** if you confirm, an execution plan for (1) the screenshot gate, (2) a native-grid prototype on one generated circuit with pooled effects, and (3) an optional retro-toggle prototype — not done here.