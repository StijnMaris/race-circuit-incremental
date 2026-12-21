---
name: execution-plan
description: Turn a decided design into a build/execution plan file — dependency-ordered sessions, parallel groups only where files are disjoint, done criteria and visual checks — and stop for approval. Use for "create a build plan", "make an execution plan for X", "plan how to build", or splitting a decided design into sessions. Does not run the plan; running it is the separate orchestrator workflow.
---

# Execution Plan (Build Plan)

Use this skill when a **decided** design needs to become an ordered work list. Output is one plan file (plus a short map for the user to approve): bite-sized sessions, each naming the only files it may touch, what it depends on, and how "done" is checked. Then stop.

> **Hard boundary — plan ≠ design:** This skill splits decided work; it does not redesign it. It needs a decided design first (the design doc says `status: decided`, or the user confirms the decision in chat). If the design is still `draft`/undecided, stop and hand back to the `game-design` skill — do not smuggle design choices (new systems, balance numbers, scope) into plan tasks. If planning exposes a design gap, record it as an open question in the plan and ask the user; never invent the missing design silently.

> **Hard boundary — plan ≠ running it:** Executing a plan (batches, sub-agents, central verification, ticking `[ ]`/`[~]`/`[x]`) is the **orchestrator workflow**, a separate thing with its own spec (`C:\Users\stijn\.config\opencode\OrchestratorWorkflow.md` for this setup) and its own trigger ("run the orchestrator on …"). This skill ends at the approved plan file and hands off to that workflow; do not run sub-agent batches, verify sessions, or tick checkboxes inside this skill.

> **Project-specific parts in this copy:** Verification commands, exe paths, and style rules come from the project's `AGENTS.md` (not from memory: for Godot, `& "C:\Godot\Godot_v4.8-rc1_win64.exe" --headless --editor --quit`, plus a runtime scene run when `class_name`/APIs are new). Plans here live in `Design/<Feature>ExecutionPlan.md`, linked to their design doc and `Design/GameVision.md`. In another project, find the matching instructions/plan location first (or ask) — do not assume these paths or commands exist there.

## Workflow — create the plan

### 1. Gather before splitting

- Read the decided design doc, the vision doc, the project's instructions (`AGENTS.md`), and `TODO.md`. Note what is explicitly a non-goal or deferred ("future improvements") — those are not sessions.
- Skim the real code the plan will touch. Verify every class, signal, method, and file the plan names actually exists (search, don't assume) — a plan that calls a method nobody defined forces the implementing session to edit a neighbour file and breaks its file list. Where a later session needs an API from an earlier one, the earlier session must create that API (with its name spelled out).
- Check `git status` / file mtimes before reading design/code as truth: the user may be live-tuning files in the editor; half-saved constants are work-in-progress, not inconsistencies to plan around.

### 2. Split into sessions

- Bite-sized sessions: ~1–2 files each, one clear responsibility, finishable and verifiable on its own. If a session needs "and also fix X in another system", it is two sessions.
- Order by dependency and by risk: foundations (data, signals, types) first; the core player-visible loop working as early as possible (bridge to existing systems, archive/replace the old path in a later, explicit session); declarative/content generation after the feel works.
- Each session lists `Depends on:` as session IDs, and every dependency must be satisfiable from earlier sessions in the plan (no circular or forward references).
- Deferred ideas go in a short **Future improvements** list at the end of the plan — not as half-specified sessions.

### 3. Write each task in the plan's exact format

Follow `references/execution-plan-template.md`. Every task carries, with no empty fields:

- Heading: `### [ ] Session <X.Y> — <Title>` plus tags — `[PARALLEL GROUP <letter>]` only when step 4 allows it, `[VISUAL CHECK]` when a human must look/play to confirm.
- `Depends on:`, `Files to create:` / `Files to modify:` (the **only** files that session may touch — if this list is empty or vague, the task is not ready), numbered `Tasks:` concrete enough to do without the design doc open (exact names/numbers copied from the design), `Done criteria:` (the project's verification command result plus any observable/numeric check), and for `[VISUAL CHECK]` tasks a `Visual check (user …):` line naming exactly what to look at/press/play.

### 4. Parallelism safety check (do this before writing tags)

- Same `[PARALLEL GROUP]` tag ⟹ the sessions may run at the same time later (by the orchestrator) ⟹ their file lists must be **completely disjoint** (no shared file, even for a one-line change) and neither may depend on the other, directly or transitively. No tag = runs one at a time, in plan order.
- If two sessions must edit the same file (e.g. sequential work on one big script), sequence them explicitly and say why in the plan — parallelising by default is right only for genuinely disjoint files.
- Settle naming/scope ambiguities (loop counters, exported names, what counts as "in scope") with the user *before* writing a rename/refactor session.
- Include a short **Dependency & Parallelism Map** (phases → sessions, arrows for `Depends on`, group letters) at the top of the plan, plus **How to Use This Plan** and the status states (`[ ]` / `[~]` / `[x]`) — these states are part of the plan's format even though only the orchestrator changes them later.

### 5. Review gate — stop and hand off

- Write the plan file where the project keeps plans (this project: `Design/<Feature>ExecutionPlan.md`); if a plan for this feature already exists, update it (preserving ticked states) instead of creating a competing file.
- Present the map and session list to the user and stop. Creating a plan does not authorise building it: running it is the separate orchestrator workflow, started only when the user asks for it.

## Rules

- Verify APIs exist before planning against them; a missing API becomes an explicit earlier session (creating it, named) or a reported gap — never a silent assumption.
- For visual/feel work, put measurement into the done criteria (record deviation px, bend radius, widths, counts, before/after numbers); label unmeasured readings as hypotheses, not causes.
- Keep language plain: explain any unavoidable technical term in simple words the first time, with a concrete project example; do not invent jargon.
- This skill writes the plan file (and its open questions) only. Design gaps, scope changes, and extra fixes become open questions or proposed new sessions for the user to approve — not silent edits, and not code.
