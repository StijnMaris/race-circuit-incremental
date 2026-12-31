# AGENTS.md

Guidance for AI coding agents working in this repository.

## Project overview

- Single-project **Godot 4.8** (GDScript) racing game. Not a monorepo; no build system, package manager, lockfiles, or CI.
- No tests, linters, or typecheck step exist. Verification means opening/running the project in the Godot editor (see Commands).
- `README.md` is essentially empty — treat the code and `project.godot` as source of truth.

## Environment

- Default shell is **PowerShell 5.1** on Windows (not bash/Linux). Bash-only commands (`which`, `head`, `grep -i`, `sed -i`, `awk`, `wc -l`) will fail — use PowerShell equivalents (`Get-Command`, `Select-Object -First N`, `Select-String`, etc.).
- PowerShell does not support `&&` chaining; use `;` or run statements separately.
- Godot executable is **not on PATH**. Use the full path: `& "C:\Godot\Godot_v4.8-stable_win64.exe"`.

## Commands

- Open the project in the **Godot 4.8 editor** (`C:\Godot\Projects\race-circuit-incremental`).
- Run the game: main scene is `res://Scenes/main.tscn` (set as `run/main_scene` in `project.godot`).
  - Editor: F5 (Play main scene).
  - CLI: `& "C:\Godot\Godot_v4.8-stable_win64.exe" --path .` or `--editor --quit`; add `--headless` to run without display (e.g. `& "C:\Godot\Godot_v4.8-stable_win64.exe" --headless --path .`).
- There is no lint/typecheck/test command to run. After script changes, run the project headless in the editor to surface script errors. Note: the editor headless scan (`--headless --editor --quit`) registers `class_name` types and parses files, but does not compile function bodies or load autoloads — after adding/renaming a `class_name`, run the scan first, then verify behaviour with a runtime scene run (e.g. `Tests/smoke_test.tscn`), because a parse-only pass missed a nonexistent-API bug in the 2026-12-06 orchestrator session.

## Architecture notes

- **Event bus**: `Scripts/GameEvents.gd` (autoload) holds signals; `Scripts/GameEnums.gd` (autoload) holds enums.
  - Events: `UpgradesMenuButtonPressed`, `UpgradeRequested(upgradeData)`, `UpgradePurchased(upgradeData)`; economy: `TrySpendCurrency(currency, amount, succesCallback: Callable)`, `CurrencyChanged`; car: `IncreaseCarBaseSpeed`, `IncreaseCarSpeedMultipier` (note misspelling), `CarTotalSpeedChanged`.
- Manager nodes are **scene instances**, not autoloads (recent change): `UpgradesMenu.tscn` contains the `UpgradeManager` node; `main.tscn` instantiates `Track`, `Economy`, `MainViewUI`, `UpgradesMenu`.
- Upgrade flow: `UpgradeButton._on_pressed` → `GameEvents.UpgradeRequested` → `UpgradeManager.OnUpgradeRequested` → `GameEvents.TrySpendCurrency` → `Economy.OnTrySpendCurrency` → callback → `UpgradeManager.Purchase` → `GameEvents.UpgradePurchased` → `AttributeManager` + `UpgradesMenu` refresh.
- `RaceSimulator` keeps all state, the fixed-step loop (`_process`) and the public API; logic lives in `RefCounted` helpers in `Scripts/Track/Sim/` (`sim` back-reference): `SimGeometry` (slice indexing, kart boxes, racing line, world pos), `SimPitstop` (pit geometry/ramps, laterals, wear, stations/queues, pit `_cfg_*`), `SimMistakes` (mistake rolls, boost risk, `_trigger_mistake`), `SimOvertaking` (`_update_overtaking` and pass helpers), `SimDefense` (leader covers the attacked side), `SimGuide` (`_step_guide`, desired speed, cruise target, effective stats), `SimBody` (`_step_body`, `_resolve_bumps`, body steer target). Forwarders that other scripts still reach (`sim._x(...)`, `simulator._x(...)` or by string like `.call("_step_guide")`) stay on `RaceSimulator` as one-liners; the unused ones were deleted 2026-12-20, so call a helper directly when no forwarder exists. Edit the logic in the helper, not the forwarder.
- Saving: `SaveManager` (last child of `main.tscn`) writes 3 slot files and restores a slot by re-applying upgrade effects; design in `Design/SaveGameDesign.md`. It is off unless `main.tscn` is the running scene, so test scenes never touch real saves (`Tests/save_test.tscn` turns it on with its own folder). A `saveID` is permanent once players have saves.
- Upgrade data lives in `Resources/UpgradeDatabase.tres` (125 upgrades: Speed → Acceleration → Max Speed → Turbo → Overdrive / Boost, plus Extra Car → Income Amount → Prize Money → Sponsorship, and 14 `BuyNext...` cars with 5 parts each, 3 named tiers per part, design in `Design/CarPartsDesign.md`); tuning values in `Resources/ConfigData.gd` / `ConfigData.tres`.
- `Track.gd` builds the Mugello/procedural circuits, spawns karts into `RaceSimulator` (pit spawns queued while the upgrades menu is open), and applies boost: a click on the track button starts a short burst that then has to recharge (tuning in `ConfigData`) that `RaceSimulator` applies to top speed, acceleration and corner speed, with corner overspeed risk (`_boost_risk_chance_per_sec`).
- Nested tracks (design in `Design/NestedTracksDesign.md`): `Track.gd` adds `Scenes/ClubTrack.tscn` and `Scenes/KartTrack.tscn` (each with its own `RaceSimulator`; kart inside club inside Mugello) when `main.tscn` is the running scene; other scenes get Mugello alone unless `Track.gd`'s `force_nested_tracks` is set. `track.simulator` is always Mugello; use `_all_karts()` / `_simulators()` for things that apply to both. `kart.position` is in its own track's space.
- Cheat pattern: new cheats go through `GameEvents.CheatAddCurrency(amount)` → `Economy.OnCheatAddCurrency` → `Economy.AddMoney` (emits `CurrencyChanged` for HUD updates); never mutate `Economy.currentMoney` from outside the economy.

## Godot best practices

When writing or modifying GDScript, follow the official Godot conventions so the project stays idiomatic:

- Follow the official GDScript style guide: https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_style_guide.html
- Use PascalCase for class/scene names, snake_case for variables and functions, UPPER_SNAKE_CASE for constants, PascalCase for signals, and a `_` prefix for private members.
- Prefer typed GDScript (for example `var speed: float = 0.0`) and `@export` / `@onready` annotations over hard-coded values and manual node lookups.
- Prefer composition over inheritance; instance scenes instead of duplicating node trees; keep one clear responsibility per scene.
- Communicate through signals (`Scripts/GameEvents.gd`) and `Callable` callbacks instead of tightly-coupled node references; reserve autoloads for truly global singletons.
- Prefer built-in engine features (`Area2D`, `Path2D`, `PathFollow2D`, `Tween`, built-in signals) over hand-rolled polling or timers.
- Use `_physics_process` for physics logic and `_process(delta)` for frame-rate-dependent logic, and pass/use `delta`.
- Keep tuning and upgrade data in `Resources/` rather than hard-coding values in scripts.
- Never add code comments unless truly needed: clear names and small functions come first. This covers every kind: `#` lines above constants and fields, `##` doc comments above functions, comments inside function bodies, and `# --- Section ---` headers. A comment must not repeat what the code says (what a function does, what a flag toggles, what a loop is for), and must not hold history (session or plan numbers, "measured on <date>", "was X before"). Only two kinds may stay in a script: a short warning about a trap that breaks things silently (e.g. `RaceSimulator` must sit at an identity transform), and a doc comment that defines an API contract (e.g. the keys `set_circuit` expects).
- Everything else that is worth keeping (why a constant has its value, how constants relate, design intent, measurements) goes in `Design/TuningNotes.md` (grouped by script, then constant or function), or in the matching design doc when it is a design decision, never in the script. When you edit a function or constant that carries such a comment, move or delete the comment in the same change.
- When a script fails to parse, check base classes and global classes first — errors cascade from the root cause.

## Agent workflow

- When implementing ambiguous or open-ended feature requests, confirm the intended behavior before writing code; treat user pushback as a scope clarification, not a technical debate.
- Before adding a new input handler, cheat key, or `KEY_*` binding, search the codebase for existing `_unhandled_input`, InputMap, and `KEY_*` usages to avoid conflicts.
- When changing canvas/render layering, include a visibility sanity-check (quick headless run) after the change.
- When adding new input handling to a Control-based UI (e.g. drag), prefer `_input` over `_unhandled_input` and verify with a headless run after wiring.
- Overtaking/pass/follow test harnesses run with mistakes OFF (`simulator.set_mistakes_enabled(false)` at start; overtaking stays on) unless the user asks otherwise - mistakes only add noise to these measurements.
- Every headless harness must quit on a watchdog timer, not only at the end of its happy path — a GDScript error before the final quit leaves headless Godot running until the shell timeout (happened twice on 2026-12-06).
- When diagnosing a visual mismatch from a screenshot, measure first (deviation px, bend radius, widths, counts) and label unmeasured readings as hypotheses; do not present eyeball causes as findings.
- Before editing a file, check whether it changed since you read it (mtime / `git status`) — the user may be live-tuning it in the editor; treat half-saved constants/comments as work-in-progress, not inconsistencies to report.
- For long subagent/shell work, say at launch what is running, where progress is tracked, and when the next update comes; silence reads as a hang.

## Token budget

- Read and search files with the `read` and `grep` tools, not `Get-Content` or `Select-String` in the shell. This includes files in a worktree: never dump source files through the shell, use `read` with offset/limit and `grep`.
- Optimization and other wide tasks: measure first (time each part), then read only the functions that turn out slow. Never read several whole `Scripts/Track/Sim/*.gd` files up front.
- Change code with `edit`. Do not write PowerShell scripts that rewrite source files.
- Diffs: run `git diff --stat` first, then diff one file at a time.
- Shell output: cap it, e.g. with `| Select-Object -Last 50`.
- Test scripts longer than about 20 lines: save them to a file and run the file instead of sending them inline.
- Screenshots: crop to the area being checked and shrink to about 1000 px wide before reading them (a full-size PNG stays in the chat and is re-sent every turn). Read a before/after pair only when the comparison itself is the point.
- Godot output: always cap it, e.g. `& "C:\Godot\Godot_v4.8-stable_win64.exe" --headless --path . res://Tests/smoke_test.tscn 2>&1 | Select-Object -Last 50`. Test harnesses should print a short summary at the end rather than a line per episode or frame; if a filter like `Select-String` still matches hundreds of lines, add `| Select-Object -Last 50` after it.
- Any file (script, scene, resource, doc, log): search before reading. `grep` for the function, property, node or heading you need, then read only that range with offset/limit (e.g. `^func _update_overtaking` in `Scripts/Track/RaceSimulator.gd`). Read a file whole only when it is small (under ~150 lines) or you need all of it. Do not re-read a range you already read this session unless the file changed.
- Line count can mislead: 80 lines of `Scenes/track.tscn` were 24,000 characters of point data. In files with very long lines (`.tscn`, `.tres`, data dumps), rely on `grep` hits instead of reading ranges.
- Keep `grep` narrow: set `path` (e.g. `Scripts/`) and a `limit`, and avoid long `a|b|c` patterns over the whole project.
- Logs and diagnostic output (e.g. `diag_out.log`, temp `passdiag*.txt` files): read the last lines or search them for what you need; never read them whole.
- Fresh sessions: a new session costs ~20k tokens to start, while every turn of a long chat re-reads its whole history. So keep going in the same session by default, including from one plan task to the next. Suggest a new session only when the chat has grown long (roughly 80-100k+ tokens of context, e.g. after reading several big files, screenshots or long logs) or when moving to unrelated work. When you do, say why in one line; the plan file's checkboxes carry the progress over.

## Response style

- Keep responses concise and to the point; use short summaries and bullets only when they genuinely help. Avoid long verbose explanations.
- When explaining things, use simple, everyday words and give a concrete example for each idea — preferably one from this project (e.g. say "check `PostMortems/coverage.md` so we do not read the same chat twice", not just the word "dedup"). If a technical word is unavoidable (for example a Godot or code name), explain it in plain words the first time you use it.
- Do not invent words or jargon. Use ordinary words and the normal Godot/code terms that already exist. If a new name really is needed, say plainly that it is a new name and what it means in simple words.

## Quirks / gotchas

- GDScript uses **tabs** for indentation (standard Godot style; `.editorconfig` only sets charset=utf-8).
- Scripts follow PascalCase scene/script naming (`naming/scene_name_casing=1`, `naming/script_name_casing=1` in `project.godot`).
- Godot 4.4+ generates `.uid` files next to scripts — do not hand-edit them.
- `.godot/` is generated and gitignored (uid cache, shader cache, editor state).
- `*.tmp` scene files and `Content/Temp/` are local artifacts and ignored — do not commit them.
- Godot binary is not on PATH — use full path: `& "C:\Godot\Godot_v4.8-stable_win64.exe" --headless --editor --quit`; self-audit new scripts for tabs-only indentation, no BOM/CR, ASCII content, no space-indent.
- Recent work is WIP: some functions are incomplete (e.g. `AttributeManager.OnUpgradePurchased`, missing `_on_animation_player_animation_finished` referenced by `main.tscn`). Expect rough edges when touching economy/upgrade logic.
