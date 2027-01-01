# Garage art prompts

How to use:

1. Make piece 1 (the wall) first. Attach that picture to every later prompt, so the style stays the same.
2. Start every prompt with the **style block**.
3. Ask for one piece per picture. Redo a piece if it has text, blur or soft edges.
4. Keep the originals in one folder. They still need cutting out and shrinking to a true pixel grid.

## Style block (paste at the start of every prompt)

```text
16-bit pixel art for a cozy motorsport garage game. Hard square pixels, no anti-aliasing, no blur, no gradients, one consistent pixel size. Dark 1-pixel outlines, 3 to 4 shades per material, light from the top left. Palette: warm wood browns, blueprint blue #14508f, pale blue #9cc7f2, white, orange #e8572a, yellow #ffe27a, green #38c94a, gold #ffc81f. No text, no letters, no numbers, no watermark.
```

## Wall and frame

**1. Pegboard wall**

```text
A seamless tileable texture of a warm wooden pegboard wall: evenly spaced round holes, subtle wood grain, a few small scratches. Flat front view, even lighting, no objects, square image, edges must tile perfectly.
```

**2. Wall props**

```text
A sprite sheet of garage props seen from the front, arranged in a 4 by 3 grid with wide spacing on a flat solid magenta #ff00ff background: spanner, hammer, coiled air hose, tyre, racing helmet, oil can, checkered flag, desk lamp, coffee mug, roll of tape, stopwatch, small trophy.
```

**3. Top bar**

```text
A long dark wooden workbench plank used as a game top bar, seen from the front, metal bolts at both ends, empty middle, horizontally tileable, very wide and short, on a flat solid magenta #ff00ff background.
```

**4. Side panel**

```text
A tall empty clipboard-style panel holding a large sheet of blueprint paper, dark wooden frame, metal clip at the top, faint blueprint grid, the whole middle left plain for text, on a flat solid magenta #ff00ff background.
```

## Upgrade cards

All cards are the same size and shape. Make 5A first and attach it to 5B to 5D.

**5A. Normal card**

```text
A single square sheet of blueprint paper with a faint grid and a pale blue inner border, slightly worn corners, a soft hard-edged shadow. Plain empty centre, a flat empty band across the bottom. No pin. Flat front view on a solid magenta #ff00ff background.
```

**5B. Can buy**

```text
The same card, same size and shape, with a bright green border and the bottom band solid green.
```

**5C. Maxed**

```text
The same card, same size and shape, with a shiny gold border and the bottom band solid gold.
```

**5D. Locked**

```text
The same card, same size and shape, turned into dull grey paper with a dark grey bottom band.
```

"Can't afford" and "unknown" need no extra picture: the game darkens 5A, and uses 5D.

## Small parts

**6. Pins and badges**

```text
A sprite sheet in a 3 by 2 grid with wide spacing on a flat solid magenta #ff00ff background: red push pin, gold push pin, grey push pin, chunky padlock, gold star rosette, large question mark.
```

**7. Buttons**

```text
Three empty game buttons of the same wide shape, stacked with spacing on a flat solid magenta #ff00ff background: orange and raised, grey and disabled, cream and small. Thick bevelled pixel edges, empty faces.
```

## Upgrade icons

Put this after the style block for each sheet:

```text
A sprite sheet of game icons in a 4 by 4 grid, evenly spaced with wide gaps, on a flat solid magenta #ff00ff background. Each icon is a detailed 32x32 pixel sprite with a dark outline and shading, mostly white and pale blue with small orange and yellow accents, readable on dark blue. In reading order:
```

**8A. Car and money**

```text
stack of coins, speedometer, double forward arrows, speed limit arrow hitting a line, turbocharger, gear shifter gate, flame boost, car with a plus sign, banknote, prize medal, sponsor star, small oval race track, twisting grand prix track, engine block, corner of a road with a kerb, grandstand.
```

**8B. Pit stop and driver**

```text
fuel pump, fast fuel can with speed lines, racing tyre, spinning tyre with speed lines, wrench, graduation cap, dumbbell, accelerator pedal, steering wheel, brake disc with caliper, balance scales, curved braking path with dots, eye, circular recovery arrow, wind slipstream lines, car overtaking arrow.
```

**8C. The rest** (leave the last 7 cells empty)

```text
slingshot, tyre with a check mark, fuel droplet, pit lane entry road, coach's whistle, coin with a lap arrow, checkered flag, pit shop with striped awning, trophy cup.
```

## Car part icons (2027-01-01)

Only needed if the icons made by `Tools/PixelArt/` should be replaced by generated ones. Attach `Content/Art/icon sprites.jpeg` to every prompt as the style example. Each block is complete, style block included. Save the results in `Content/Art/` as `part icons A.jpeg` to `part icons D.jpeg`.

**9A. Brakes**

```text
16-bit pixel art for a cozy motorsport garage game. Hard square pixels, no anti-aliasing, no blur, no gradients, one consistent pixel size. Dark 1-pixel outlines, 3 to 4 shades per material, light from the top left. Palette: warm wood browns, blueprint blue #14508f, pale blue #9cc7f2, white, orange #e8572a, yellow #ffe27a, green #38c94a, gold #ffc81f. No text, no letters, no numbers, no watermark.

Match the attached sheet exactly: same pixel size, same pale blue steel, same soft shading, same thin dark navy outline, only one small orange or yellow accent per icon.

A sprite sheet of game icons in a 4 by 4 grid, evenly spaced with wide gaps, on a flat solid magenta #ff00ff background. Each icon is a detailed 32x32 pixel sprite with a dark outline and shading, mostly white and pale blue with small orange and yellow accents, readable on dark blue. In reading order:

1. a pair of curved brake pads
2. a plain smooth brake disc without a caliper
3. a brake master cylinder with a fluid bottle on top and a hose
4. a big six-piston brake caliper on its own
5. a brake disc with curved slots and a caliper at the bottom
6. a thick vented brake disc seen at an angle, cooling holes in its edge
7. a brake disc with a wavy outer edge
8. a dark carbon brake disc with a caliper on the right
9. a dark carbon brake disc glowing orange from heat
10. a brake pedal with an electric cable and a small lightning bolt
11. a dark slotted carbon brake disc with a caliper on the left
12. an old racing brake disc with two small silver calipers, top and bottom
13. a brake disc with an air scoop and a cooling hose
14. a round clutch plate with friction pads and springs
15. a bent exhaust pipe with a fat silencer
16. a go-kart rear axle with two wheel hubs and a sprocket
```

File names in the same order: `brake_pads`, `brake_disc`, `brake_hydraulic`, `brake_caliper`, `brake_slotted`, `brake_vented`, `brake_wave`, `brake_carbon`, `brake_glow`, `brake_wire`, `brake_carbon_red`, `brake_classic`, `brake_duct`, `clutch`, `exhaust`, `axle`.

**9B. Tyres and track**

```text
16-bit pixel art for a cozy motorsport garage game. Hard square pixels, no anti-aliasing, no blur, no gradients, one consistent pixel size. Dark 1-pixel outlines, 3 to 4 shades per material, light from the top left. Palette: warm wood browns, blueprint blue #14508f, pale blue #9cc7f2, white, orange #e8572a, yellow #ffe27a, green #38c94a, gold #ffc81f. No text, no letters, no numbers, no watermark.

Match the attached sheet exactly: same pixel size, same pale blue steel, same soft shading, same thin dark navy outline, only one small orange or yellow accent per icon.

A sprite sheet of game icons in a 4 by 4 grid, evenly spaced with wide gaps, on a flat solid magenta #ff00ff background. Each icon is a detailed 32x32 pixel sprite with a dark outline and shading, mostly white and pale blue with small orange and yellow accents, readable on dark blue. In reading order:

1. a worn-out bald tyre with a patch and a crack
2. a small go-kart tyre with grooves and a plain rim
3. a small smooth go-kart slick tyre with a coloured ring
4. a road sports tyre with two deep grooves and a five-spoke rim
5. a racing slick wheel seen straight from the side, many thin spokes
6. two open-wheel racing tyres lying stacked on each other
7. one very wide slick tyre seen straight from the front
8. a racing slick with a wheel gun in front of it
9. a racing slick with a small clock in front of it
10. a modern formula wheel from the side with a closed wheel cover and a coloured ring
11. a coilover spring and damper standing diagonally
12. a white trackside braking marker board with three diagonal red stripes on a post
13. a start light gantry with a row of red lights
14. a winners podium with a trophy on the top step
15. a fuel nozzle with a hose and one drop
16. a stopwatch
```

File names in the same order: `tyre_scrap`, `tyre_rental`, `tyre_soft`, `tyre_track`, `tyre_gt`, `tyre_formula`, `tyre_wide`, `tyre_race`, `tyre_endurance`, `tyre_racing`, `coilover`, `brake_board`, `start_lights`, `podium`, `fuel_nozzle`, `stopwatch`.

**9C. Gearboxes and engines**

```text
16-bit pixel art for a cozy motorsport garage game. Hard square pixels, no anti-aliasing, no blur, no gradients, one consistent pixel size. Dark 1-pixel outlines, 3 to 4 shades per material, light from the top left. Palette: warm wood browns, blueprint blue #14508f, pale blue #9cc7f2, white, orange #e8572a, yellow #ffe27a, green #38c94a, gold #ffc81f. No text, no letters, no numbers, no watermark.

Match the attached sheet exactly: same pixel size, same pale blue steel, same soft shading, same thin dark navy outline, only one small orange or yellow accent per icon.

A sprite sheet of game icons in a 4 by 4 grid, evenly spaced with wide gaps, on a flat solid magenta #ff00ff background. Each icon is a detailed 32x32 pixel sprite with a dark outline and shading, mostly white and pale blue with small orange and yellow accents, readable on dark blue. In reading order:

1. a short piece of roller chain, large links, diagonal
2. one large and one small gear meshing
3. the back of a racing steering wheel with two gear shift paddles
4. four gears of rising size on one shaft
5. a small square kart gearbox with cooling ribs
6. a race car gearbox with a large round bell housing
7. a tall sequential shift lever with an up arrow and a down arrow
8. an old gear lever with a round wooden knob and a leather boot
9. a long road car gearbox with a gear lever on top
10. a camshaft with egg-shaped lobes, diagonal
11. an engine computer chip with a small bar graph
12. a monitor showing two curved power lines
13. a small V6 race engine with a battery pack and a lightning bolt
14. a small air-cooled two-stroke engine with cooling fins
15. a turbo turbine wheel seen from the front
16. two turbochargers side by side joined by a pipe
```

File names in the same order: `chain`, `gear_pair`, `paddles`, `gear_cluster`, `gearbox`, `transaxle`, `sequential`, `gear_knob`, `manual_box`, `camshaft`, `engine_map`, `dyno`, `power_unit`, `two_stroke`, `turbine`, `twin_turbo`.

**9D. Fuel, body and suspension**

```text
16-bit pixel art for a cozy motorsport garage game. Hard square pixels, no anti-aliasing, no blur, no gradients, one consistent pixel size. Dark 1-pixel outlines, 3 to 4 shades per material, light from the top left. Palette: warm wood browns, blueprint blue #14508f, pale blue #9cc7f2, white, orange #e8572a, yellow #ffe27a, green #38c94a, gold #ffc81f. No text, no letters, no numbers, no watermark.

Match the attached sheet exactly: same pixel size, same pale blue steel, same soft shading, same thin dark navy outline, only one small orange or yellow accent per icon.

A sprite sheet of game icons in a 4 by 4 grid, evenly spaced with wide gaps, on a flat solid magenta #ff00ff background. Each icon is a detailed 32x32 pixel sprite with a dark outline and shading, mostly white and pale blue with small orange and yellow accents, readable on dark blue. In reading order:

1. an electric motor with a lightning bolt
2. a long round fuel tank lying on its side
3. a black square racing fuel cell with a filler cap
4. a cone-shaped sports air filter with a pipe
5. a round fuel gauge with the needle near full
6. a wide modern formula front wing with many elements and a nose
7. a simple small formula front wing with one plane and a nose
8. a tall GT rear wing with end plates
9. a formula front wing and rear wing together, one above the other
10. a low prototype race car from the side with air flowing over it
11. the rear of a hypercar with a big diffuser and wing
12. a go-kart nose cone and two side pods
13. a race car floor from above with tunnels and a diffuser
14. a low 1980s formula car from the side, almost touching the ground
15. a race damper with a separate oil reservoir
16. a U-shaped anti-roll bar with two end links
```

File names in the same order: `electric_motor`, `fuel_tank`, `fuel_cell`, `air_filter`, `fuel_gauge`, `front_wing`, `front_wing_small`, `rear_wing`, `wing_set`, `aero_body`, `aero_kit`, `bodywork`, `floor`, `low_ride`, `damper`, `sway_bar`.
