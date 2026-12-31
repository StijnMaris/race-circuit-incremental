# Car Parts Design

Status: built 2026-12-31. The user approved the approach and rules; part names, tier names and prices are still first proposals.
Related: [UpgradeCatalogueDesign.md](UpgradeCatalogueDesign.md), [UpgradeTreeDesign.md](UpgradeTreeDesign.md), [SaveGameDesign.md](SaveGameDesign.md)
Plan: [ExecutionPlans/CarPartsExecutionPlan.md](ExecutionPlans/CarPartsExecutionPlan.md)

## Why

All 14 cars have the same two one-time kits (Power and Corner). Every car should have about 5 parts that fit the model, each with several tiers. It should give each car its own character and give the player more to buy.

## Rules

- 5 parts per car, 3 named tiers per part. One garage card per part with 3 level marks. 70 cards replace the 28 kits.
- A car with every part maxed laps about as fast as the next car on its track does stock (within 3%).
- Cars with no next car on their track get +10% to +12% pace. The LMP2 gets +8%, because the stock Hypercar is only 3% faster.
- Parts change top speed, acceleration, braking, grip, tyre life or fuel range, for that car type only.
- On a full track, cars are ranked by what they earn **including their parts**. A car already racing keeps its place on a tie, so a maxed MX-5 holds off a stock S2000. Buying a part for a waiting car can bring it in.
- The kits go away. In old saves, a Power Kit becomes tier 1 of that car's speed and acceleration parts, and a Corner Kit becomes tier 1 of its braking and grip parts. Tier 1 is weaker than the old kit, so an old save can be slightly slower.

Not in scope: a choice between parts, parts per single car, downsides, new pages, and prestige (TODO G5).

## Approaches

1. **Maxed car equals the next car stock (picked).** Upgrades matter and the next car is still worth buying.
2. Maxed car always slower than the next car. Easy to balance, but upgrades stay weak.
3. Maxed car can beat the next car. Exciting, but new cars can feel like a downgrade.

## Parts

Each car has two short chains, so the garage does not reveal 5 cards at once: **Go 1 > Go 2** and **Corner 1 > Corner 2**. Part 5 hangs behind the chain named in its cell. Letters: S top speed, A acceleration, B braking, G grip, T tyre life, F fuel range. Tier names are in order.

| Car | Go 1 | Go 2 | Corner 1 | Corner 2 | Part 5 |
|---|---|---|---|---|---|
| Junk Kart | Lawnmower Engine (S A): Clean Spark Plug, Big Carburettor, Chainsaw Engine | Chain (A): Oiled, New Sprocket, Racing Chain | Brake Pads (B): Bicycle, Scooter, Disc Brake | Scrap Tyres (G T): Matching Set, Less Bald, Nearly New | Go: Fuel Can (F): Jerry Can, Big Can, Real Tank |
| Rental Kart | Engine Tune (S): No Limiter, Fresh Oil, Race Tune | Clutch (A): Serviced, Quick Grip, Race Clutch | Brake Discs (B): Clean, Vented, Drilled | Rental Tyres (G T): Fresh Set, Medium, Soft | Go: Long-Run Tank (F): Topped Up, Wide Tank, Twin Tank |
| Sport Kart | Two-Stroke Engine (S A): Stage 1, Stage 2, Factory Engine | Tuned Exhaust (A): Steel, Expansion Pipe, Works Pipe | Hydraulic Brakes (B): Rear, Four-Wheel, Floating Discs | Soft Slicks (G T): Hard, Medium, Soft | Corner: Stiff Axle (G): Medium, Hard, Magnesium |
| MX-5 | Intake & Exhaust (S): Air Filter, Sport Exhaust, Full System | Gearbox (A): Short Shifter, Close Ratios, Race Gearbox | Big Brakes (B): Sport Pads, Four-Piston, Race Discs | Coilovers (G): Lowered, Adjustable, Race Setup | Corner: Tyres (G T): Street, Semi-Slick, Race Slick |
| S2000 | High-Rev Cams (S): Mild, Hot, 9000 RPM | Short Gears (A): Final Drive, Close Ratios, Dog Box | Sport Brakes (B): Pads, Calipers, Two-Piece Discs | Sway Bars (G): Front, Front and Rear, Adjustable | Corner: Track Tyres (G T): Sport, Semi-Slick, Slick |
| GT4 | Engine Map (S): Club, Sprint, Qualifying | Paddle Gearbox (A): Fast Shift, Short Ratios, Race Logic | Steel Brakes (B): Race Pads, Cooling Ducts, Six-Piston | Dampers (G): Two-Way, Three-Way, Four-Way | Corner: GT Slicks (G T): Hard, Medium, Soft |
| Formula 4 | Engine Tune (S): Rebuilt, Blueprinted, Works Engine | Gear Ratios (A): Long, Medium, Short | Race Brakes (B): Pads, Discs, Brake Ducts | Front Wing (G): Extra Flap, New Endplates, Works Wing | Corner: Formula Slicks (G T): Hard, Medium, Soft |
| Super Kart | 250cc Engine (S A): Tuned, Twin Carbs, Grand Prix | Six-Speed Box (A): Close Ratios, Quickshifter, Race Box | Disc Brakes (B): Ventilated, Twin Front, Carbon Pads | Wide Slicks (G T): Hard, Medium, Soft | Go: Bodywork (S): Nose Cone, Side Pods, Full Fairing |
| GT3 | Race Engine Map (S): Endurance, Sprint, Qualifying | Race Gearbox (A): Fast Shift, Short Ratios, Seamless | Carbon Brakes (B): Pads, Discs, Full Carbon | Rear Wing (G): More Angle, Swan Neck, Big Wing | Corner: Race Slicks (G T): Hard, Medium, Soft |
| LMP2 | V8 Engine (S A): Fresh, Qualifying Map, Works V8 | Sequential Box (A): Fast Shift, Short Ratios, Seamless | Carbon Discs (B): Long Life, Sprint, Works | Low-Drag Body (S G): Smooth Floor, Dive Planes, Le Mans Kit | Go: Fuel Cell (F): Lightweight, Quick Fill, Full Stint |
| Hypercar | Turbo V6 (S): More Boost, Big Turbo, Works V6 | Hybrid Motor (A): Fast Charge, Front Drive, Full Deploy | Brake-by-Wire (B): Calibrated, Energy Recovery, Works | Aero Kit (G): Splitter, Diffuser, Full Aero | Corner: Endurance Tyres (G T): Double Stint, Triple Stint, Quad Stint |
| Formula 2 | Turbo Engine (S): More Boost, Fresh Turbo, Works Engine | Race Gears (A): Long, Medium, Short | Carbon Brakes (B): Pads, Discs, Brake Ducts | Wing Set (G): Extra Flap, New Endplates, Works Wings | Corner: Racing Slicks (G T): Hard, Medium, Soft |
| MP4/4 | Turbo V6 (S A): 2.5 Bar, New Turbos, Qualifying | Manual Gearbox (A): Six-Speed, Close Ratios, Works Box | Carbon Brakes (B): Pads, Discs, Full Carbon | Low Ride Height (G): Lowered, Flat Floor, Lay-Down Seat | Go: Fuel Saver (F T): Lean Mix, Cold Fuel, 150 Litres |
| Formula 1 | Power Unit (S): Spec A, Spec B, Spec C | Hybrid Battery (A): Fast Charge, Big Battery, Full Deploy | Brake Ducts (B): Cooler, Carbon Fins, Works | Front Wing (G): Extra Flap, Flexi Wing, Works Wing | Corner: Floor (G): New Edges, Tunnels, Works Floor |

## Numbers

Every one of S, A, B and G adds up to the car's **stat total** when all its parts are maxed. If two parts share a stat they split it evenly. A tier adds the same amount each time, and tiers add up instead of multiplying, so the panel's "+24%" is exact. T and F are +10% per tier for every car.

Measured with `Tests/diag_part_pace.tscn` (6 drivers, solo laps, mistakes off): every maxed car is within 2% of its target. Results are in [TuningNotes.md](TuningNotes.md). "Pace share" is pace gained per unit of stat gained; the full-track ranking uses it.

| Car | Pace target | Stat total | Pace share | Price of tier 1 |
|---|---|---|---|---|
| Junk Kart | Rental, +29% | 30% | 0.91 | $2 |
| Rental Kart | Sport, +33% | 39% | 0.77 | $3 |
| Sport Kart | +12% | 15% | 0.92 | $6 |
| MX-5 | S2000, +13% | 24% | 0.55 | $15 |
| S2000 | GT4, +8% | 15% | 0.50 | $12 |
| GT4 | Super Kart, +15% | 30% | 0.54 | $30 |
| Formula 4 | Super Kart, +11% | 13.5% | 0.79 | $26 |
| Super Kart | +10% | 15% | 0.68 | $26 |
| GT3 | LMP2, +9% | 18% | 0.54 | $55 |
| LMP2 | +8% | 13.5% | 0.55 | $105 |
| Hypercar | +10% | 18% | 0.62 | $230 |
| Formula 2 | MP4/4, +13% | 15% | 0.81 | $135 |
| MP4/4 | Formula 1, +10% | 15% | 0.69 | $160 |
| Formula 1 | +10% | 15% | 0.65 | $285 |

**Prices:** every part of a car costs the same, and each tier costs twice the one before. Tier 1 is priced so that, with 5 of that car, it earns itself back about as fast as buying the fifth car did. Rule: 0.95 x car price x pace target, at least $2.

**What prices do not fix:** all parts together cost about $38,000 against $34,000 for the kits. There are 210 purchases instead of 28, but the whole game gets only a little longer. TODO G5 stays open.

## Left to the builder

- Icons reuse the pixel icons the garage already has, one per kind of part. New art is a follow-up (TODO E1).
- Stat totals and pace shares may move to hit the pace targets; update this table when they do.
