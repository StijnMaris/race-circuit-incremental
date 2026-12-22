# Credits Screen Design

## Intent

Give the main menu a Credits button that opens a static, readable credits panel, so the people who made the game can be named in-game.

## Scope

- In: main menu entry, full-screen overlay panel in the Settings style, close via button and Esc, name list editable in one place.
- Out: scrolling credits roll, music, opening credits from in-race menus.

## Approaches

1. Overlay scene modeled on `SettingsMenu` (picked). Same backdrop/card/title layout, hidden by default, opened from `MainMenu`, Esc closes. Fits existing pause and overlay handling (`MainMenu.OVERLAY_NAMES`).
2. Page inside `MainMenu`. Less code, but the main menu already swaps to overlays for Settings and the credits list would compete with the card layout.
3. Auto-scrolling roll. Extra animation work with no benefit for one name.

## Design

- New scene `Scenes/CreditsMenu.tscn` + `Scripts/CreditsMenu.gd`, instanced in `Scenes/main.tscn` alongside `SettingsMenu`.
- `MainMenu`: new `creditsButton` export and `CreditsButton` node between Settings and Quit; `_on_credits_pressed` mirrors the settings flow (always-process while open, hide main menu, restore on close). Add `"CreditsMenu"` to `OVERLAY_NAMES`.
- Content: a centered list of credits. Role label ("Game design, programming, art") next to "LocoTaco", plus a "Built with Godot Engine" line.
- Names live in a single array/constant in `CreditsMenu.gd`.
- `CloseButton` and `ui_cancel` hide the panel.

## Verification

Headless editor parse, then a short headless scene run that opens the credits panel from the main menu and closes it, checking visibility and no script errors.
