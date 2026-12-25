# Driver Upgrades Design

**Status:** decided (user, 2026-12-25). Prices and effect sizes are untested starting values. Built 2026-12-25; the pass and mistake counts under "How we'll know it works" are not measured yet.
**Vision doc:** [GameVision.md](GameVision.md)
**Related:** [UpgradeTreeDesign.md](UpgradeTreeDesign.md) · [UpgradeCatalogueDesign.md](UpgradeCatalogueDesign.md) · [CoreLoopDesign.md](CoreLoopDesign.md) · [PitstopDesign.md](PitstopDesign.md)

## Problem

The tree sells cars, pit bays and hosting room, but nothing about the people driving. How does the track owner pay to make the drivers better, and see the difference while watching?

Facts (from the code, 2026-12-25): every kart rolls its own driver traits. Consistency, corner confidence, throttle, braking point, tyre care, slipstream skill and weight already change how it drives, and the follow panel shows them. Aggression is used only when a kart picks its passing side.

## Proposal

A driver branch of 16 one-time tiles starting from Better Base Pay. Each tile is team-wide: it applies to every driver, including karts bought later. No driver screens.

```text
Better Base Pay
└─ Driver School ($80)
   ├─ SPEED:     Fitness Training ($100) → Throttle Application ($150)
   │             → Cornering Training ($600) → Braking Point Practice ($400)
   ├─ CONTROL:   Weight Transfer ($150) → Trail Braking ($250)
   │             → Awareness ($350) → Quick Recovery ($500)
   ├─ RACECRAFT: Slipstream Training ($150) → Overtaking Lessons ($300) → Slingshot ($500)
   └─ STINT:     Tire Management ($120) → Fuel Management ($200) → Pit Lane Practice ($300)

Pro Coaching ($1500) needs Braking Point Practice + Quick Recovery
```

## Tiles

| Tile | Starting effect | What the player sees |
|---|---|---|
| Driver School | Consistency moves 25% of the way to perfect | Fewer corner mistakes |
| Fitness Training | Drivers weigh 15 kg less | Quicker off corners, mostly light karts |
| Throttle Application | Throttle skill +4% (about +4% acceleration, +1.6% top speed) | Stronger exits |
| Cornering Training | Corner speed +6% | Faster through corners |
| Braking Point Practice | Brakes 15% later | Later braking into corners |
| Weight Transfer | 40% of slides and spins do not happen | Fewer spins |
| Trail Braking | 40% of locked brakes and deep entries do not happen | Cleaner corner entry |
| Awareness | 40% lower chance of being caught in another kart's spin | Fewer pile-ups |
| Quick Recovery | Spins last 30% less time | Spun karts leave sooner |
| Slipstream Training | Slipstream skill +20% | Tow picked up from further back |
| Overtaking Lessons | Passes started from 40% further back, higher aggression | More passes tried (measured: barely any more) |
| Slingshot | Speed gain in a tow +25% | Faster runs up to a pass |
| Tire Management | Tyres last 20% longer | Longer stints |
| Fuel Management | A tank lasts 20% longer | Fewer fuel stops |
| Pit Lane Practice | Pit lane speed +15% | Quicker through the pits |
| Pro Coaching | Consistency moves another 25% of the remaining way | Fewest mistakes, steadier pace |

A driver at 50% consistency goes to about 63% after Driver School; one at 90% goes to about 93%.

## Decisions

- **Driver upgrades are buyable now.** Supersedes "Driver/staff: deferred" in [UpgradeCatalogueDesign.md](UpgradeCatalogueDesign.md) and "driver traits stay background variety" in [CoreLoopDesign.md](CoreLoopDesign.md). Still no driver screens or per-kart pages.
- **Team-wide, not per driver or per class.** 16 tiles stay readable; per driver or per class would multiply them.
- **Branch starts at Better Base Pay**, beside the car, pit and venue branches.
- **Upgrades keep drivers different.** Each tile shifts every driver by the same kind of step, never to one fixed value. Equal-car tests gave no overtakes when the corner confidence spread was cut to a third.
- **Tiles that barely help karts come late and cost more.** Corner speed does nothing for karts that never slow for corners (Junk, Rental, Sport), so Cornering Training and Braking Point Practice cost more than a GT3 ($300).
- **Mistake tiles come early**, because mistakes are rolled at corner entry for every class.

## Rejected

- **Defensive driving tile:** better blocking likely means fewer passes and less pass money.
- **Driver screens, or training one driver at a time:** spreadsheet risk, and it drifts toward a team-manager game.
- **Endurance parts (tanks, hard tyres, worn-tyre grip) in this branch:** they belong to the car side.

## Numbers

All prices and effect sizes above are hypotheses. They live in `Resources/UpgradeDatabase.tres`, not in scripts. Reprice a tile if it is nearly always bought first, or never bought.

## Build notes

- Team-wide values are in `Scripts/Track/Sim/DriverTraining.gd`. Personal traits are recalculated from each driver's first roll, so steps never drift.
- Overtaking Lessons moves aggression 40% of the way to maximum and starts passes from 40% further back. The follow panel now shows aggression.
- Measured 2026-12-25 (mistakes off, 6 karts, 4 runs of 8 minutes): passes per minute with and without Overtaking Lessons were Rental 0.53/0.53, GT3 1.22/1.22, Formula 1 1.13/1.06. Fitness at 15 kg saves 1.4% of a Rental lap and 0.1-0.25% for cars.
- Weight Transfer and Trail Braking also cancel mistakes caused by holding boost.
- Quick Recovery spins the kart faster, so a shorter spin still turns the same amount.
- Cornering Training raises corner speed without raising mistake chance.

## Known tension

The catalogue decided on no global speed bonus, to protect the gap between classes that creates passes. Fitness, Throttle, Cornering and Braking are small global pace gains. Accepted as driver training; check passes per minute and cut their sizes if passing drops.

## Non-goals

- Hiring, firing, salaries or named drivers.
- Upgrades that remove mistakes completely.
- Car parts inside this branch.

## Open questions

- Is Overtaking Lessons noticeable? Aggression affects only the passing-side choice. Strengthen it, or drop the tile if it still does nothing.
- Is Braking Point Practice noticeable? Earlier tests put a 20% braking point change at about 1% lap time.
- Does Fuel Management make the pit fuel tiles less worth buying, and Tire Management the tyre tiles?

## How we'll know it works

- **Visible:** after buying a tile, the player can name what changed, on track or in the follow panel. Wrong if they cannot.
- **Fewer mistakes:** count mistakes per 10 minutes before and after the control line. It should fall, and not reach zero.
- **Racing survives:** count passes per minute with no tiles and with all 16. Wrong if it falls.
- **Real choice:** players buy driver tiles between car buys, not all first or all last.
- **Overtaking Lessons:** passes per minute with and without it, mistakes off.
