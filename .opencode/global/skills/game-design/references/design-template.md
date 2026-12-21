# Design doc template

Copy this structure for a new design doc. Keep sections short; write `n/a — <reason>` instead of leaving a section blank. Delete the guidance notes (in italics) when filling it in.

```markdown
# <Feature> Design

Status: draft | decided | prototype | shipped | superseded by <link>
Vision doc: <link — the north star this design is judged against>

## Problem

<One paragraph: the player-facing question this design answers. What is missing,
broken, or a placeholder today — and what should the player feel/do differently?>

## Proposal

<What we will build, described by the player's experience first, systems second.
The smallest version that tests the idea.>

## Player experience

- Moment-to-moment: <what the player watches, clicks, waits for, decides>
- Session shape: <first minutes / mid-game / long-term effect>
- Visible cue: <how the player can see why this happened>

## Core loop impact

<Where this sits in earn → spend → grow (or the project's loop): new, stronger,
replaced placeholder, or none — and why that is wanted.>

## Decisions

- Decided: <choice> — because <reason>
- <one line per decision the user confirmed>

## Alternatives considered

- <Option> — rejected: <reason>
- <Option> — rejected: <reason>
(Keep these. A rejected idea with its reason stops it being re-proposed.)

## Numbers / tuning

| Name | Starting value or range | Why this starting point | What would move it |
| ---- | ----------------------- | ----------------------- | ------------------ |
| …    | …                       | hypothesis, to test     | <observable signal> |

<Values live in the project's tuning/config files, not in scripts or here as
final constants. Mark anything unmeasured as a hypothesis.>

## Non-goals

<Deliberately out of scope for this design, so it does not creep.>

## Open questions

- <Question the design deliberately does not answer yet>
(Mirror new/answered questions in the project TODO / vision open-questions list.)

## How we'll know it works

- Hypothesis: <guess about feel/behaviour> → Check: <what the player observably
  does/sees, over how long> → "Works if … / wrong if …"
- For visual claims: measured values first (counts, distances, times); label the
  rest hypotheses.

## Risks

- <What could make this feel wrong, break pacing/economy, or be expensive to
  reverse — and the cheapest way to find out early>
```

## Handoff note (in the chat report, not the doc)

End the design session with: **Decided:** … · **Still open:** … · **Doc:** `<path>` ·
**Next step (separate):** execution plan / prototype / build. Do not write the
execution plan or code inside the design session.
