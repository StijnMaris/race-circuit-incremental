# Save Game Design

Status: built 2026-12-25, including the proposed "Copy" button. Deleting or copying over the slot being played detaches the running game: the main menu shows "Play" again and nothing is saved until a slot is picked. A save from a newer version cannot be deleted either.
Vision doc: `Design/GameVision.md` (open question "Session shape")
Intended home: `Design/SaveGameDesign.md`

## Problem

Closing the game loses all money, karts and upgrades. Only settings are saved (`user://settings.cfg`). Paid circuit unlocks and prestige both add progress that must be saved, so saving comes first.

## Player experience

- "Play" on the main menu opens a screen with 3 save slots.
- A used slot shows its money, kart count, circuit and last-saved date. An empty slot shows "New Game".
- Picking a used slot restores money, upgrades and circuit. The karts drive out of the pits one by one.
- The game saves by itself, only to the slot being played.
- "Copy" puts a slot's progress into another slot as a backup. "Delete" empties a slot. Deleting, or copying over a used slot, asks for confirmation.
- When the game is paused, the main menu button still says "Resume". To change slot, the player uses "Change Save", which saves first.

## What is saved

One file per slot, `user://save_1.cfg` to `user://save_3.cfg`, written with `ConfigFile`, like the settings.

| Key | Example | Source |
|---|---|---|
| `version` | `2` (since car parts, 2026-12-31) | constant in `SaveManager.gd` |
| `money` | `1250` | `Economy.currentMoney` |
| `circuit` | `"Spa"` | `Track.trackNames[_current_track_index]` |
| `upgrades` | `{"BuyNextSport": 3}` | `UpgradeManager.levels`, keyed by `saveID` |
| `kart_count` | `4` | starter kart plus karts bought; only for the slot screen |
| `saved_at` | `1798200000` | system time; only for the slot screen |

Karts are not listed separately: `BuyNextSport = 3` brings back three Sport Karts. This also covers bought karts still waiting for the pits. The free starter kart always spawns.

## Decisions

- Agreed: restore money, upgrades, karts and circuit only. Karts restart from the pits. Exact mid-race positions add a lot of work for little gain.
- Agreed: 3 save slots, so players can keep a few backups.
- Agreed: karts leave the pits at the normal speed after loading.
- Agreed: autosave every 2 minutes (the user said 1 or 2). Purchases and circuit switches also save, so a crash loses at most 2 minutes of income.
- Proposed: a "Copy" button. Without it, each slot is a separate game and gives no backup of the current one.
- Proposed: rebuild all effects by re-applying upgrades, instead of saving computed values such as speed bonuses. Rebalanced upgrade values then also reach old saves.
- Proposed: store the circuit by name, so reordering the circuit list does not break saves.

## Loading

Picking a slot remembers its number, reloads the main scene, restores the slot, then starts the race. The reload guarantees that nothing from a previously played slot is left over. The chosen number must survive the reload, for example in a static variable.

`SaveManager` is the last child in `main.tscn`, so all other nodes are ready first. Order:

1. **Circuit:** apply it if the name is known and differs from the current one.
2. **Upgrades:** go through the database in order. Clamp each level to `0..maxLevel`, set it, then apply the effects once per level.
3. **Money:** set it last and emit `CurrencyChanged`, so the HUD updates.

Effects must be applied one level at a time: `UpgradeManager._effect_fraction` ignores the number of levels, so applying three levels in one call would give only one level of a percentage bonus.

Restoring does not call `Purchase` and does not emit `UpgradePurchased`, so nothing is charged and no buy sound plays. The upgrades menu must still show the restored levels when opened; check this during the build.

## Saving

Nothing is saved until a slot has been picked. After that, save to that slot when:
- a new game starts
- an upgrade is bought (several in one frame cause one save)
- the circuit is switched
- 2 minutes have passed since the last save
- the player presses "Change Save" or Quit, or closes the window

`get_tree().quit()` does not send the window-close notification, so the Quit button needs its own save call.

Safe writing, per slot:
1. Write `save_1.cfg.tmp`.
2. Move the current save to `save_1.cfg.bak`.
3. Rename the `.tmp` file to `save_1.cfg`.

The `.bak` file is an automatic safety net against a broken file. The player does not see it.

## When something is wrong

| Case | Behaviour |
|---|---|
| No save or backup | The slot is empty |
| Save missing or unreadable | Use the `.bak` file and log a warning |
| Save and `.bak` both unreadable | The slot shows "Damaged"; it can only be deleted |
| Unknown `saveID` | Skip it and log a warning |
| Unknown circuit | Stay on the default circuit |
| Save made by a newer game version | The slot shows "Needs a newer game version" and cannot be played or overwritten; the other slots work normally |

The newer-version case: a player saves in game version 2, then opens an old copy of version 1. Version 1 does not know what version 2 added and would erase it when saving. Raise `version` only when an older game could no longer read the save safely.

## Files to change

| File | Change |
|---|---|
| `Scripts/SaveManager.gd` (new) | Slot files, copy, delete, save timing, load order |
| `Scripts/SaveSlotsMenu.gd`, `Scenes/SaveSlotsMenu.tscn` (new) | Slot screen with confirmations |
| `Scenes/main.tscn` | Add the slot screen, and `SaveManager` as the last child |
| `Scripts/Economy.gd` | Restore money |
| `Scripts/UpgradeManager.gd` | Export and restore levels |
| `Scripts/Track.gd` | Get and restore circuit by name; signal a circuit switch |
| `Scripts/GameEvents.gd` | Circuit-switch signal |
| `Scripts/MainMenu.gd`, `Scenes/MainMenu.tscn` | Open the slot screen, "Change Save", save on Quit |
| `Tests/save_test.gd`, `Tests/save_test.tscn` (new) | Checks below |

The slot screen opens while the game is paused, so it needs the same always-running setup as the settings and credits panels, and must be added to `MainMenu.OVERLAY_NAMES`.

## Build order

1. Restore functions in `Economy`, `UpgradeManager` and `Track`.
2. `SaveManager` with slot files, safe writing and save triggers.
3. Slot screen and main menu changes.
4. Save test, then the existing smoke test.

## How we'll know it works

`Tests/save_test.tscn` uses its own folder and quits on a watchdog timer. It checks that:
- money, levels and circuit match after a reload
- the kart count per class matches once the pit queue is empty
- a kart's speed multiplier matches, including upgrades with several levels
- playing slot 1 leaves slots 2 and 3 unchanged
- a copied slot matches the original, and later saves change only the slot being played
- a broken save falls back to its `.bak` file
- an unknown upgrade is skipped without an error
- a save from a newer version is not changed
- loading `main.tscn` from a test leaves the real saves untouched

By hand: start slot 1, buy two karts, switch to Spa, copy to slot 2, quit, reopen, and play slot 2.

## Risks

- **Tests touching real saves:** about 40 test scripts load `main.tscn`. `SaveManager` only turns itself on when `main.tscn` is the running scene; `save_test` turns it on explicitly with its own folder.
- **Slow kart return:** karts leave the pits one at a time, so a 20-kart field takes a while to fill and earns less at first. Accepted by the user.
- **Starter kart position:** switching circuit puts existing karts on the start line, so on Spa or Silverstone the starter kart does not begin in the pits.
- **Retired kits:** version 1 saves can hold `<car>Power` and `<car>Corner`. `CarParts.convert_kits` turns them into tier 1 of that car's parts when the save loads. Never reuse those ids.
- **Renamed `saveID`:** the upgrade is lost from old saves. Treat a `saveID` as permanent once players have saves.
- **Cheats:** F4 and F7 money is saved like any other money.

## Not included

- Offline earnings (needs its own design)
- Cloud saves and slot names
- Lap count, kart positions, fuel and tyre state
- Generated (F3) circuits: the save keeps the last real circuit

## Open questions

- Is the "Copy" button wanted? It is in the design as a proposal.
