# Credits Screen Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Main menu gains a Credits button that opens a static credits panel crediting LocoTaco, closed by button or Esc.

**Architecture:** New full-screen overlay scene `CreditsMenu` modeled on `SettingsMenu` (backdrop, centered card, title plate, close button). `MainMenu` opens it the same way it opens `SettingsMenu`, and restores the main menu when it hides.

**Tech Stack:** Godot 4.8, GDScript, `.tscn` scenes.

**Spec:** `Design/CreditsDesign.md`

## Global Constraints

- Indentation is tabs; ASCII only; values live in `Resources/` or exported fields, not hard-coded (this scene's credit list is the one named constant in `CreditsMenu.gd`).
- No comments except trap warnings or API contracts.
- Godot path: `& "C:\Godot\Godot_v4.8-rc1_win64.exe"`.
- Every headless harness must quit on a watchdog timer.
- User's tree has unrelated uncommitted changes: stage only the files of the task being committed.

## Review Focus

- Esc pressed while the credits panel is open must close credits, not resume the game or open the main menu.
- Esc while the main menu shows with credits closed must keep behaving as today (existing `_input` path).
- Clicking Credits twice / reopening after close must still return to the main menu on close.
- `MainMenu._is_overlay_open()` must treat credits as an overlay so Esc cannot leak through it.
- Credits panel must still respond to input while the tree is paused (main menu pauses the tree).
- Headless run with no display must not error when opening/closing the panel.

---

### Task 1: CreditsMenu scene and script

**Files:**
- Create: `Scripts/CreditsMenu.gd`
- Create: `Scenes/CreditsMenu.tscn`

**Interfaces:**
- Produces: `CreditsMenu` (Control, `hide()` closes), `@export var close_button: Button`.

- [ ] **Step 1: Create `Scripts/CreditsMenu.gd`**

```gdscript
extends Control

const CREDITS: Array[Dictionary] = [
	{"role": "Game design, programming and art", "name": "LocoTaco"},
]
const FOOTER_LINES: Array[String] = ["Built with Godot Engine"]

@export var close_button: Button
@export var credits_list: VBoxContainer

func _ready() -> void:
	if close_button != null:
		close_button.pressed.connect(hide)
	_populate_credits()

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		hide()
		get_viewport().set_input_as_handled()

func _populate_credits() -> void:
	if credits_list == null:
		return
	for entry in CREDITS:
		_add_label(str(entry["role"]), &"SecondaryLabel")
		_add_label(str(entry["name"]), &"HeadingLabel")
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 12)
	credits_list.add_child(spacer)
	for line in FOOTER_LINES:
		_add_label(line, &"SecondaryLabel")

func _add_label(text: String, variation: StringName) -> void:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.theme_type_variation = variation
	credits_list.add_child(label)
```

- [ ] **Step 2: Create `Scenes/CreditsMenu.tscn`**

Copy the structure of `Scenes/SettingsMenu.tscn`: root `Control` with `z_index = 10`, `z_as_relative = false`, full-rect anchors, script `res://Scripts/CreditsMenu.gd`, exports `close_button = NodePath("Panel/Content/ButtonRow/CloseButton")` and `credits_list = NodePath("Panel/Content/CreditsList")`. Children: `Backdrop` ColorRect (same color as Settings), `Panel` PanelContainer (custom_minimum_size `Vector2(520, 360)`, centered), `Panel/Content` VBoxContainer (`separation = 14`), `TitlePlate` Panel (`theme_type_variation = &"TitlePlate"`, min height 56) with `TitleLabel` Label (`theme_type_variation = &"HeadingLabel"`, text `"Credits"`, vertical_alignment 1, anchors full rect, offsets left/right 16), `CreditsList` VBoxContainer (size_flags_horizontal 3, `theme_override_constants/separation = 4`, alignment 1, size_flags_vertical 3), `Spacer` Control, `ButtonRow` HBoxContainer (alignment 2) containing `CloseButton` Button (text `"Close"`, `theme_type_variation = &"PrimaryButton"`).

- [ ] **Step 3: Parse check**

Run: `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --editor --quit --path . 2>&1 | Select-Object -Last 20`
Expected: no script parse errors mentioning CreditsMenu.

- [ ] **Step 4: Commit**

`git add Scripts/CreditsMenu.gd Scenes/CreditsMenu.tscn Scripts/CreditsMenu.gd.uid Scenes/CreditsMenu.tscn.uid` (whichever exist); `git commit -m "add credits screen scene" -- <those paths>`.

---

### Task 2: Wire credits into the main menu and verify

**Files:**
- Modify: `Scripts/MainMenu.gd`
- Modify: `Scenes/MainMenu.tscn`
- Modify: `Scenes/main.tscn`
- Create: `Tests/credits_smoke.gd`
- Create: `Tests/credits_smoke.tscn`

**Interfaces:**
- Consumes: `Scenes/CreditsMenu.tscn`, `Scripts/CreditsMenu.gd` from Task 1.
- Produces: `MainMenu.creditsButton` export; `Scenes/main.tscn` has `CreditsMenu` sibling, hidden by default.

- [ ] **Step 1: Wire `Scripts/MainMenu.gd`**

- Add `"CreditsMenu"` to `OVERLAY_NAMES`.
- Add `@export var creditsButton: Button`, `var _credits_opened_from_menu: bool = false`, `var _credits_prev_process_mode: Node.ProcessMode = Node.PROCESS_MODE_INHERIT`.
- In `_ready`: `if creditsButton != null: creditsButton.pressed.connect(_on_credits_pressed)`; connect `CreditsMenu.visibility_changed` to `_on_credits_menu_visibility_changed`.
- Add `_get_credits_menu() -> Control` (same lookup as `_get_settings_menu`) and `_on_credits_pressed()` mirroring `_on_settings_pressed` (sets `_credits_opened_from_menu = true`, saves/forces `PROCESS_MODE_ALWAYS`, hides main menu, shows credits).
- Add `_on_credits_menu_visibility_changed()` mirroring `_on_settings_menu_visibility_changed` (restore process_mode, show main menu).

- [ ] **Step 2: Add button and instance**

- `Scenes/MainMenu.tscn`: add `creditsButton = NodePath("CenterVBox/MenuCard/CardVBox/CreditsButton")` to the root `node_paths` list; add `CreditsButton` Button (`custom_minimum_size = Vector2(0, 50)`, `layout_mode = 2`, text `"Credits"`) between `SettingsButton` and `QuitButton`.
- `Scenes/main.tscn`: add ext_resource `res://Scenes/CreditsMenu.tscn` and node `CreditsMenu` (`parent="."`, `visible = false`, `layout_mode = 1`) after `SettingsMenu`.

- [ ] **Step 3: Write headless smoke harness**

`Tests/credits_smoke.tscn` -> script `res://Tests/credits_smoke.gd`. Script adds a watchdog Timer (10 s) that quits with code 1, instantiates `MainMenu.tscn` and `CreditsMenu.tscn` under a `Control` parent in the scene tree (paused like the game: `get_tree().paused = true`), then checks:
- main menu visible, credits hidden;
- `credits_button.pressed.emit()` -> credits visible, main menu hidden, credits `process_mode == PROCESS_MODE_ALWAYS`;
- pressing Esc (`InputEventAction` with action `"ui_cancel"`) -> credits hidden, main menu visible;
- prints `CREDITS_SMOKE PASS` and quits 0. On any failed check prints `CREDITS_SMOKE FAIL: <what>` and quits 1.

- [ ] **Step 4: Run harness**

Run: `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --path . res://Tests/credits_smoke.tscn 2>&1 | Select-Object -Last 20`
Expected: `CREDITS_SMOKE PASS`, exit 0.

- [ ] **Step 5: Commit**

`git add -- Scripts/MainMenu.gd Scenes/MainMenu.tscn Scenes/main.tscn Tests/credits_smoke.gd Tests/credits_smoke.tscn Design/CreditsDesign.md Design/ExecutionPlans/CreditsScreenExecutionPlan.md`; commit.
