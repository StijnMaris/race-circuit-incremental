# Art Style Build & Execution Plan

Breaks down [ArtStyleDesign.md](ArtStyleDesign.md) and [GameVision.md](GameVision.md) into
7 sessions (each ~1–2 files). Any future session can pick up the next unchecked
item whose dependencies are `[x]`, verify it, and check it off — only the
orchestrator changes checkboxes.

## How to Use This Plan

1. Pick a session whose **Depends on** items are `[x]`. `[~]` does not count.
2. **Parallel sessions:** same `[PARALLEL GROUP]` tag = disjoint files, safe to
   run together. No tag = one at a time, in order.
3. **Verification after every session:** `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --editor --quit`
   then a runtime smoke run (`Tests/smoke_test.tscn` headless with watchdog).
4. `[VISUAL CHECK]` sessions: clean headless run earns `[~]`; the user runs the
   game, looks at/presses the session's Visual check line, and confirms.
   Only then `[~]` → `[x]`.

### Status states

- `[ ]` — Not started, or verification failed and it needs fixing.
- `[~]` — Implemented and headless-clean, awaiting visual confirmation.
  Not finished; satisfies no `Depends on:`.
- `[x]` — Finished and verified (plus user visual confirmation if tagged).

## Dependency & Parallelism Map

```
Phase 1: Gate (manual)
  └── [1.1] Screenshot pixelation gate (manual) [VISUAL CHECK]

Phase 2: Native-grid prototype
  ├── [2.1] Renderer stroke discipline (ProceduralTrackRenderer.gd) [PARALLEL GROUP A]  ──┐
  ├── [2.2] Code-drawn kart identity (KartArt.gd + Kart.gd) [PARALLEL GROUP A]          │  both depend on 1.1
  │                                                                                      │
  │   after group A:                                                                     │
  ├── [2.3] Pooled particles + spin/wide/wear visuals (Kart.gd + EffectPool.gd) [PARALLEL GROUP B]  ──┐
  ├── [2.4] Skid scars on asphalt (ProceduralTrackRenderer.gd) [PARALLEL GROUP B]                     │  2.3 depends on 2.1,2.2; 2.4 depends on 2.1
  │                                                                                                   │
  └── [2.5] Headless verification harness (Tests/art_style_check.gd + .tscn) — depends on 2.3, 2.4

Phase 3: Optional retro toggle
  └── [3.1] SubViewport retro mode (Track.gd + track.tscn) — depends on 2.1, 2.2 (optional; can skip)
```

## Phase 1 — Gate

### [x] Session 1.1 — Screenshot pixelation gate `[VISUAL CHECK]` *(skipped by user decision 2026-12-17: gate not meaningful on pre-pixel-art rendering; decision recorded: native only)*
- **Depends on:** None
- **Files to create:** None — manual visual gate; no code changes.
- **Files to modify:** None.
- **Tasks:**
  1. Take 2–3 1080p screenshots of a generated circuit (F3) with ~12 karts, one with a spun kart, at 1× and 4× speed.
  2. Downscale each to 640×360 and 480×270 with Nearest, palette-limit to 12–16 colours, upscale back to 1080p with Nearest.
  3. Show the original and both treated versions to 2–3 people. Ask: "Can you tell a pass from a bump? Can you tell kart A from kart B? Which grid feels right?"
  4. Record the preferred grid (or "native only") and any readability failures in `Baselines/ArtStyleBaselines.md` (new file) or a note in `Design/ArtStyleDesign.md`.
- **Done criteria:** Visual check recorded; preferred grid noted before Session 2.1 runs. No code changes, so no headless run needed; if any code is touched, run `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --editor --quit`.
- **Visual check (user):** open the treated screenshots and confirm which grid reads best and that passes, bumps, and kart classes are distinguishable. Record the choice; it gates the rest of the plan.

## Phase 2 — Native-grid prototype

### [x] Session 2.1 — Renderer stroke discipline `[PARALLEL GROUP A]` *(verified 2026-12-17: headless scan clean, smoke ALL DONE)*
- **Depends on:** Session 1.1
- **Files to create:** None.
- **Files to modify:**
  - `Scripts/Track/ProceduralTrackRenderer.gd` (kerb colours/width, asphalt/runoff colours, width snapping)
- **Tasks:**
  1. Cap kerb brightness: change `kerb_red` from `Color(0.85, 0.2, 0.2)` to `Color(0.55, 0.15, 0.15)` and `kerb_white` from `Color(0.9, 0.9, 0.9)` to `Color(0.6, 0.6, 0.6)` (starting values, hypothesis).
  2. Snap kerb line width from `5.0` to `4.0` px.
  3. Snap ribbon widths to the 2 px unit: in the asphalt and runoff loops, round `width_left + width_right` to the nearest even value via `snappedf(..., 2.0)` before passing to `draw_line`/`draw_circle`.
  4. Nudge asphalt colour from `Color(0.23, 0.23, 0.25)` to `Color(0.22, 0.22, 0.24)`; keep runoff `Color(0.35, 0.32, 0.22)` and background `Color(0.20, 0.26, 0.16)`.
  5. Keep the start/finish checker and pit strip as-is (already 2 px-ish).
- **Done criteria:** `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --editor --quit` exits cleanly with zero script errors; smoke run (`Tests/smoke_test.tscn`) passes; kerb width variance around a lap ≤ 1 px and kerb max channel ≤ 0.65 (verified in Session 2.5).

### [x] Session 2.2 — Code-drawn kart identity `[PARALLEL GROUP A]` *(verified 2026-12-17: headless scan clean, smoke ALL DONE; note: per-track sprite scale now pinned to 1.0 via Kart._process — see report)*
- **Depends on:** Session 1.1
- **Files to create:**
  - `Resources/UI/KartArt.gd` (`class_name KartArt`, `extends RefCounted`, runtime-painted sprites, same pattern as `MenuArt.gd` and `Kart.gd`'s puff texture)
- **Files to modify:**
  - `Scripts/Kart/Kart.gd` (`apply_vehicle_class` — set sprite texture instead of modulate-only)
- **Tasks:**
  1. In `KartArt.gd`, paint 4 chassis silhouettes at 18×36 px as `Image` (boxy rental, sport wedge, wide GT, long open-wheel Formula), each with a 2 px near-black outline and a 2 px accent stripe/decal. Store as a small cache of `ImageTexture`.
  2. Add `static func kart_sprite(chassis: int, accent: int) -> Texture2D` returning the cached texture, and `static func chassis_for_class(class_id: StringName) -> int`.
  3. Accent palette: Rental amber `#e0a33c`, Sport teal `#3cc8c0`, GT off-white `#e8e6df`, Formula graphite `#1a1d22` with amber stripe (matches `RaceTheme.tres`).
  4. In `Kart.gd.apply_vehicle_class`, set `sprite.texture = KartArt.kart_sprite(KartArt.chassis_for_class(data.class_id), accent_index)` and keep `sprite.modulate` as a fallback tint for the placeholder.
  5. Map classes: `RentalKart`→boxy/amber, `SportKart`→wedge/teal, `GTCar`→wide/off-white, `FormulaCar`→long/graphite+amber stripe.
- **Done criteria:** Headless scan clean; smoke run passes; karts show new sprites; 4 classes distinguishable by silhouette in a still frame.

### [x] Session 2.3 — Pooled particles + spin/wide/wear visuals `[PARALLEL GROUP B]` *(verified 2026-12-17: headless scan clean, smoke ALL DONE)*
- **Depends on:** Session 2.1, Session 2.2
- **Files to create:**
  - `Scripts/Track/EffectPool.gd` (`class_name EffectPool`, pooled particle container — one pooled `MultiMeshInstance2D` or a small set of pooled emitters)
- **Files to modify:**
  - `Scripts/Kart/Kart.gd` (particles route through `EffectPool`; add spin/wide/wear visuals)
- **Tasks:**
  1. In `EffectPool.gd`, implement a pooled emitter: puff texture, amount cap ≤ 8 particles/kart, lifetime ≤ 1 s, with `emit(pos, colour, velocity, count)` and per-frame update. Reuse the existing puff texture from `Kart._setup_particles`.
  2. In `Kart.gd`, remove the two `CPUParticles2D` direct emissions; route smoke (slip > 18° or MISTAKE/SPIN_RECOVERY) and dirt (RUNOFF surface) through `EffectPool`.
  3. Scale particle lifetime by `1.0 / time_scale` (read from the simulator) so effects do not stretch 4× in world distance.
  4. Add spin visual: when `state == SPIN_RECOVERY`, emit a dust ring + a short "!" badge (2 px text or small sprite) at the kart.
  5. Add wide/off-track visual: dirt puff + a capped skid segment request (segment drawing lives in Session 2.4).
  6. Wear visual: dithered 2×2–4×4 px puffs at ≤ 0.35 alpha when the kart is in a degraded state (stub with a TODO if no state exists yet).
- **Done criteria:** Headless scan clean; smoke run passes (3 s, no errors); particle count ≤ 8/kart and lifetime ≤ 1 s.

### [x] Session 2.4 — Skid scars on asphalt `[PARALLEL GROUP B]` *(verified 2026-12-17: headless scan clean, smoke ALL DONE)*
- **Depends on:** Session 2.1
- **Files to create:** None.
- **Files to modify:**
  - `Scripts/Track/ProceduralTrackRenderer.gd` (skid scar ring buffer + draw)
- **Tasks:**
  1. Add a ring buffer of skid segments (`Array` of `{from: Vector2, to: Vector2, age: float}`) capped at 256 segments.
  2. Add `add_skid_segment(from, to)` called by karts during wide/off-track/mistake events (wire via a signal or direct call from `Kart`).
  3. In `_draw()`, after the asphalt ribbon, draw each skid segment as a dark line (e.g. `Color(0.12, 0.12, 0.14, 0.7)`) with a 2 px width.
  4. Age segments each frame and remove when age exceeds a cap (e.g. 30 s) so scars fade rather than accumulate forever.
- **Done criteria:** Headless scan clean; smoke run passes; skid segments render and are capped at 256.

### [x] Session 2.5 — Headless verification harness *(verified 2026-12-17: headless scan clean, harness ALL DONE; draw_calls=0 (headless), karts=1, kerb_variance=0.0, kerb_max_channel=0.6)*
- **Depends on:** Session 2.3, Session 2.4
- **Files to create:**
  - `Tests/art_style_check.gd`
  - `Tests/art_style_check.tscn`
- **Files to modify:** None.
- **Tasks:**
  1. Model on `Tests/smoke_test.tscn`/`.gd`: boot `main.tscn`, dismiss the menu, switch to a generated circuit (F3), run at 4× for 5 s.
  2. Measure: draw calls via `Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)`, kart count, kerb width variance (sample 20 slices), kerb max channel brightness.
  3. Print `ARTSTYLE draw_calls=<n> karts=<n> kerb_width_variance_px=<n> kerb_max_channel=<n>` lines.
  4. Watchdog timer 60 s; quit at end. (Every harness must quit on a watchdog — see AGENTS.md.)
  5. Optionally save one frame to `user://art_style_check.png` for manual visual review.
- **Done criteria:** Harness runs to completion, prints ARTSTYLE lines, quits. Targets: draw calls ≤ 150, kerb width variance ≤ 1 px, kerb max channel ≤ 0.65.

## Phase 2b — Kart art refinement

### [~] Session 2.6 — Kart silhouette refinement `[VISUAL CHECK]` *(headless clean + smoke ALL DONE; awaiting visual confirmation)*
- **Depends on:** Session 2.2
- **Files to create:** None.
- **Files to modify:**
  - `Resources/UI/KartArt.gd` (outline thickness, accent width, detail pass)
- **Tasks:**
  1. Reduce outline thickness from 2 px to 1 px (`OUTLINE_WIDTH = 1`) so the body has more room and reads as a kart, not a block.
  2. Reduce the accent stripe from 2 px to 1 px (`OUTLINE_WIDTH`-based stripe width).
  3. Add recognizable kart details to each chassis: wheel arches (small 2–3 px cutouts on the sides), a cockpit notch (1–2 px indentation in the centre), and a rear wing (horizontal bar at the tail). Keep within the 18×36 canvas.
  4. Ensure Formula chassis wheels are clearly separated from the body (they already are via spans).
  5. Keep the 4 chassis silhouettes distinct (boxy rental, wedge sport, wide GT, long formula).
- **Done criteria:** Headless scan clean. Smoke run passes. Human confirms karts read as karts (not colored rectangles) at full-screen view.
- **Visual check (user):** run the game, look at the field at 1× and 4×; confirm karts look like karts (recognizable shape, not abstract blocks) and classes are distinguishable by silhouette.

## Phase 3 — Optional retro toggle

### [x] Session 3.1 — SubViewport retro mode (optional — can skip) `[VISUAL CHECK]` *(dropped by user decision 2026-12-18: feature removed from Track.gd; retro mode is not part of the final design)*
- **Depends on:** Session 2.1, Session 2.2
- **Files to create:** None.
- **Files to modify:**
  - `Scripts/Track.gd` (add `retro_mode` export + viewport setup)
  - `Scenes/track.tscn` (SubViewport + nearest upscale TextureRect; UI outside the viewport)
- **Tasks:**
  1. Add `@export var retro_mode: bool = false` and `@export var retro_scale: int = 2` to `Track.gd`.
  2. When `retro_mode`, render the world (track + karts + particles) into a SubViewport of size `(1920 / retro_scale) × (1080 / retro_scale)` with `canvas_transform` scaled by `1.0 / retro_scale`, then upscale via a nearest `TextureRect` at 1920×1080. UI stays at 1920×1080.
  3. Verify the hold-to-boost `TextureButton` still receives input through the viewport transform.
  4. Verify any in-world text is moved to the UI layer.
  5. Default `retro_scale = 2` (960×540) to match the UI's 2 px unit; allow 3 (640×360) for more retro punch.
- **Done criteria:** Headless scan clean; smoke run passes in both modes; retro mode shows chunky pixels; toggle works via the export flag.
- **Visual check (user):** run with `retro_mode = true` and confirm chunky pixels, readable karts, and working boost input; compare against native mode.

## Future improvements (not sessions)

- 20+ kart types (new chassis silhouettes + accents) — after type count grows.
- Cinematic zoom mode (opt-in) — after base style ships.
- Wear visuals beyond stub (fuel/tyre gauges) — after Stage 3 of core loop.
- Atlas baking for class tints (if modulate breaks batching) — after draw-call measurement in Session 2.5.
- Pit crew pixels, garage building sprite — after procedural circuit garage placement lands (TODO.md).
- Skid scar fading/persistence tuning — after Session 2.4 playtest.
- Retro toggle (Session 3.1) if skipped — revisit if the user wants chunky mode later.

## Hand-off

**Plan:** `Design/ArtStyleExecutionPlan.md` · **Sessions:** 7 · **Next step (separate):** user approval, then the orchestrator workflow runs it. No batches, sub-agents, verification, or checkbox changes inside this skill.