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
