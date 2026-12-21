---
name: game-design
description: Run a game design session — frame a design problem, explore alternatives, decide with the user, and write/update the design doc, without implementing code or making an execution plan. Use for "design a feature", "game design", "let's brainstorm/design/balance", core-loop/economy/progression decisions, and revisiting open design questions.
---

# Game Design

Use this skill when the user wants to design a game feature, system, or balance change — or to brainstorm before anything is built. The output of a design session is a **decided design** (a design doc plus a short decision summary): what the player experiences, what was chosen, what was rejected and why, and what is still open. It is not code, and it is not a build plan.

> **Hard boundary — design ≠ execution plan:** This skill stops where design stops. Do not turn a design into ordered implementation steps, file-by-file task lists, sub-agent batches, or checkboxes in that same session. It also does not implement the feature. When the user asks for a plan or for code, say the design is decided (or still open) and that building/planning is the separate `execution-plan` skill. Only continue into planning or coding if the user explicitly asks to switch.

> **Future-first rule — always design for future plans and end goals, never for today's form only:** Today's code, layouts, numbers, and content are often placeholders for planned, unfinished work (check `TODO.md` and the vision doc's long-term direction before designing). Judge every proposal against (a) the end goal in the vision doc and (b) the planned future state of the neighbouring systems it touches — e.g. if a TODO says a generator is being replaced, design for the replacement's shapes, not the placeholder's. Measurements of today's form are a legacy baseline only; never let them veto an option that fits the future state, and never present a placeholder-shaped argument (e.g. "this maths misbehaves on today's ellipses") as a design reason without naming the planned replacement it will be re-judged against. If the future state is genuinely unknown, say so and design a reversible choice.

> **Project-specific parts in this copy:** Find the project's vision/design docs first (for this project: `Design/GameVision.md` plus the feature designs in `Design/`; elsewhere look for `Design/`, a README, or a GDD — or ask). If none exist, propose creating one; do not assume these paths exist in another project. Tuning/number conventions come from the project (for this project: `Resources/ConfigData.gd` / `ConfigData.tres` and the upgrade database — do not hard-code numbers in scripts).

## Workflow

### 1. Gather context before designing

- Read the vision doc (the "north star": player fantasy, core loop, non-goals) and any existing design doc for this feature or system. Judge proposals against the vision, not against today's code — current code may be a placeholder that contradicts the vision.
- Read the project's future plans before designing: `TODO.md` unfinished/placeholder items, the vision doc's long-term direction and end goals, and planned replacements of neighbouring systems. Write down, in the session framing, what the **end-goal shape** of the touched systems is (e.g. "tracks will be road-course layouts, not today's ellipses") and design for that. Today's form is a legacy baseline for measurements only — it never decides the design by itself.
- Read the project's open design questions (`TODO.md` and the vision doc's open-questions list) so a superseded or already-decided question is not re-opened silently. If you change one, say so.
- Skim only the code/config needed to know the real constraints (what systems exist, where tuning values live). Design is about intent; implementation limits are inputs, not the starting point.
- Separate three buckets and keep them separate for the whole session: **facts** (in the docs/code, checkable), **decisions** (the user's to make), **hypotheses** (your guesses about feel or balance, unmeasured).

### 2. Frame the problem in player terms

- State the design question in one sentence about the player, not the code: e.g. "how does the player earn their first upgrade, and what do they watch while waiting?" — not "add a currency source".
- Name what should change in the moment-to-moment loop, the session shape (first minutes / mid-game / long-term), or both. A change that only affects numbers late-game is a different design than one that changes what the player does every minute.
- Clarify ambiguous requests before designing around them (AGENTS.md rule: confirm intended behavior before writing code — here, before writing the design). Treat user pushback as a scope clarification, not a technical debate.

### 3. Explore alternatives, then decide with the user

- Offer 2–3 real alternatives with the trade-off of each in plain words, plus your recommendation and why. Include the "do nothing / keep the placeholder" option when it is honest.
- Check each option against: player fantasy, core loop, non-goals, scope (smallest version that tests the idea), cost of reversing later, **and future fit** — does it still work when the planned/unfinished neighbouring systems land (name them from step 1), or does it only work on today's placeholder form? An option that only fits today is a prototype at best; say so.
- The user decides. Record rejected options and the reason in the design doc — a rejected idea with its reason stops the next session re-proposing it.
- Do not present an eyeball guess about feel, pacing, or numbers as a finding. Label unmeasured readings as hypotheses and say how they would be measured (see step 5).

#### 3a. Panel brainstorm (3+ sub-agents) — for real design questions

Use this when the question is open, disputed, or wide (new system, economy/prestige/click-action redesign, anything with no obvious answer). Skip it for small tweaks or already-decided points — one short question to the user beats three sub-agents.

1. **Frame first:** write the one-sentence player-facing problem (step 2), the vision constraints, the future-plans/end-goal constraints from step 1 (what today's placeholders will be replaced by), and what is already decided/rejected. This framing goes into every sub-agent prompt verbatim, so they design the same problem — and never design to today's placeholder form.
2. **Spawn 3+ sub-agents in parallel** (use the `subagent` tool, one call each, same turn), each with a **different lens** so the options don't just repeat each other:
   - **Player fantasy / feel lens:** what the player watches, decides, and feels moment-to-moment.
   - **Systems / economy lens:** costs, rewards, pacing, and how it interacts with neighbouring systems.
   - **Scope / risk lens:** smallest prototype that tests the idea, non-goals, and cost of reversing later.
   - Add a 4th lens only if the question needs it (e.g. progression/long-term, or presentation/readability).
3. **Each sub-agent returns (read-only — no file edits, no code, no design doc):** 2–3 options, each with pros, cons, fit to the vision/non-goals, a starting number or range if relevant (labelled as a hypothesis), and the cheapest observable check that would tell us it's working. End with its single recommendation and why.
4. **Main agent combines and reports — do not just concatenate:** dedupe overlapping options, merge near-duplicates into one clearly-named option, flag where sub-agents disagree and why, keep each option's pros/cons attached to the option it belongs to, and add your own synthesis/recommendation. Present one comparison (a short table is fine: option · pros · cons · cheapest test), then stop for the user's decision.
5. Only after the user picks does the main agent write/update the design doc (step 6), recording the rejected panel options and their reasons.

### 4. Think through the system (checklist)

Ask, and answer in the doc, whichever apply:

- **Fantasy & feel:** what does the player feel/do differently? What do they watch, click, wait for, or decide?
- **Core loop:** where does this sit in the loop (earn → spend → grow → …)? Does it add a new loop, strengthen one, or replace a placeholder?
- **Choices & costs:** what decision does the player make, what does it cost (money, time, attention), and what is the failure state — is failure possible, visible, funny, punishing?
- **Economy & progression:** what does it earn/cost relative to neighbouring systems? Does it break pacing (too fast = nothing to want; too slow = nothing to do)? Name the comparison, don't just name a number.
- **Spectacle/readability:** for an idle/watching game especially — can the player *see* why this happened? Name the visible cue.
- **Scope & prototype:** what is the smallest version that answers the design question? What is deliberately out (non-goals)?
- **Future / end-goal fit:** what will the neighbouring systems look like when the planned work lands (from step 1)? Does this design still work then, or must it be redone? Name the trigger that would make us revisit it (e.g. "revisit when the generator swaps ellipses for road-course complexes").

### 5. Numbers and balance

- Express tuning as named values with a starting point or range and a reason ("starting value, to test: … because …"), never a bare magic number presented as final.
- Prefer formulas/ranges over single points where the feel is unknown, and say what observation would move the value up or down.
- Keep values in the project's tuning/config location (see the project note above), not hard-coded in scripts or in the design doc as if the doc were code.

### 6. Write or update the design doc

- Follow `references/design-template.md`. Write it where the project keeps design docs (this project: `Design/<Feature>Design.md`); if a doc for this feature already exists, update it instead of creating a competing one, and keep superseded designs linked/archived the way the project already does.
- Keep the doc short enough that a future session can re-read it in one pass. Decision-first writing: status, problem, proposal, decisions/rejected alternatives, open questions, how-we'll-know-it-works.
- Update the project's open-questions list in the same run: remove questions this design answers, add new ones it opens. Never silently drop an open question.
- Status is honest: a design the user has not confirmed is `status: draft / undecided`, even if you recommend it. Only mark `decided` after the user confirms.

### 7. Define "how we'll know it works", then hand off

- For each key hypothesis, name an observable check: what the player does/sees, over what play time, that would confirm or refute it (e.g. "player chooses X over Y at least sometimes without being told" beats "feels balanced"). For visual claims, use the project's measurement rule: measure first (counts, distances, times), label the rest hypotheses.
- End the session with a short handoff to the user: **Decided:** … · **Still open:** … · **Doc:** `<path>` · **Next step (separate):** execution plan / prototype / build — not done here.
- Do not start implementing, and do not generate the execution plan, inside this skill. Offer to do that as the next, separate step if the user wants it.

## Rules

- **Future-first, always:** design for the vision's end goals and the planned future state of neighbouring systems (step 1), never for today's placeholder form alone. If an argument only holds on today's unfinished work, label it a legacy-baseline observation and name the planned replacement it must be re-judged against.
- Confirm intended behavior before committing to a design for an ambiguous request — one short question beats a wrong doc.
- Judge proposals against the vision doc's fantasy, core loop, and non-goals; flag conflicts explicitly instead of quietly designing around them.
- Keep facts, decisions, and hypotheses labelled and separate; never invent a doc's contents, a number's origin, or a playtest result.
- Use simple everyday words and a concrete example from the project for each idea; explain any unavoidable technical/Godot term in plain words the first time. Do not invent jargon — if a new name is really needed, say plainly it is new and what it means.
- Preserve rejected alternatives and their reasons in the doc; do not re-litigate a decided point unless new evidence or the user reopens it.
- This run writes design docs (and the open-questions updates) only. Code changes found necessary while designing become notes in the doc or the handoff — not silent edits.
