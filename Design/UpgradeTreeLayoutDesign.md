# Upgrade Tree Layout Design

Status: built 2027-01-01. The user picked "the same upward tree, tidied, with the other directions filled so it is more even". Replaces the row packing in `Scripts/UpgradeTreeLayout.gd`; the decisions in [UpgradeTreeDesign.md](UpgradeTreeDesign.md) (one map, computed, room for 20+ cars, fog) stay.

## Why

Every upgrade sits on a row by its number of steps from the start, and each row is packed side by side. So the tree only grows up, leans left, and parts end up far from their car (the rope from Better Base Pay to Buy Junk Kart is 1532 px long, about 6 cards).

## Shape

First sketch with all 125 upgrades: [Mockups/UpgradeTreeLayout.png](Mockups/UpgradeTreeLayout.png). The built version has the Junk Kart directly above Better Base Pay, so it is on screen when the garage opens, and fans out the pits so no rope runs behind a card.

- **Centre:** Better Base Pay.
- **Up, the trunk:** Junk, Rental, Sport, Club Track, Formula 4, GP Track.
- **Left of Club Track:** MX-5, S2000, GT4. **Right:** Super Kart.
- **Left of GP Track:** GT3, LMP2, Hypercar. **Right:** Formula 2, MP4/4, Formula 1.
- **Left of the centre:** money. **Right:** drivers. **Down:** pits and kart places.

## Car block

Every car uses one template with three branches straight from the car:

- **Power:** parts 1 and 2 (engine, then gearbox or clutch).
- **Handling:** parts 3 and 4 (brakes, then tyres or suspension).
- **Extra:** the fifth part (fuel tank, wing, floor, tyres).

Trunk cars have power left and handling right. Cars in a side lane have power up and handling down. Only the fifth part of each car changes its prerequisite: the car itself instead of another part. A new car shows 3 part cards instead of 2.

## Tier names

Each part's three names must sound like steps up without reading the numbers. Example, Rental brake discs: Clean, Vented, Drilled becomes Budget, Sport, Race. Names that already climb (Clean Spark Plug, Big Carburettor, Chainsaw Engine) stay.

## Rules

- Cars and shared upgrades have a fixed cell in `Scripts/UpgradeTreeLayout.gd`; parts are placed around their car by the template. A new car needs one line: the next cell in its lane.
- No card overlaps another, no rope crosses another or passes behind a card that is not its own.
- Prices, effects and save IDs do not change, so saves keep everything.
- The first view shows Better Base Pay with something in every direction.

## Approaches considered

- **Four directions, cars to the right:** clearest lanes, but a very wide map.
- **Upward tree with filled sides (picked):** keeps the feeling of growing up, and is the most even in width.
- **Ring around the centre:** ropes at all angles and a huge outer ring with 14 cars.

## Done when

`Tests/tree_layout_test` fails on any overlap, crossing or rope behind a card, every part is within two cards of its car, and the garage has been checked in screenshots at the start, mid game and with everything owned.
