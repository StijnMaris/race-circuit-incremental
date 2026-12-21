# Orchestrator Workflow

How a Markdown execution plan gets split into tasks, handed to sub-agents, and tracked until done.

You write the plan. I (the orchestrator) read it, start one sub-agent per task where the plan allows it, watch the results come back, check each task works, tick it off, and move to the next batch.

> A "batch" here just means: a group of tasks allowed to run at the same time.

---

## How to start a run

Say something like:

```text
Run the orchestrator on <path-to-plan.md>
```

Useful variations:

- `... — first batch only` — stop after the first batch and report back.
- `... — dry run` — show me the batches I would run, but start nothing yet.
- `... — only Session 2.1` — run just that one task.

---

## What your plan needs to say (per task)

Execution plans for this workflow follow this format (example task):

```markdown
### [ ] Session 1.1 — Race Enums & Decoupled Event Signals `[PARALLEL GROUP A]`
- **Depends on:** None
- **Files to modify:**
  - `Scripts/GameEnums.gd`
  - `Scripts/GameEvents.gd`
- **Tasks:**
  1. ...
- **Done criteria:** Headless run exits cleanly with zero script errors.
```

The rules I read from that format:

- **No `[PARALLEL GROUP]` tag** = runs one at a time, in plan order.
- **Same `[PARALLEL GROUP]` tag** = may run at the same time (say `A`, `B`, ... per batch).
- **`Depends on:`** = those tasks must be ticked `[x]` before this one starts.
- **`Files to create/modify:`** = the only files that sub-agent is allowed to touch.
- **`Done criteria:`** = what "finished" means, checked before ticking the box.
- **`[VISUAL CHECK]` tag** = finished also needs a human to look at / press / play things in the running game. Such a session can never go straight to `[x]` on a headless run alone — it goes to `[~]` first (see Status states below).

### Status states (`[ ]`, `[~]`, `[x]`)

- `[ ]` — Not started, or implemented but verification failed and it needs fixing.
- `[~]` — Implemented and headless-clean, but **waiting for visual confirmation. Not finished:** it does not satisfy `Depends on:` for any other task, so dependent tasks must not start from `[~]` alone.
- `[x]` — Finished and verified: headless-clean, plus — for tasks tagged `[VISUAL CHECK]` — confirmed by the user in the running game.

Only the orchestrator changes these states. `[ ]` → `[~]` happens after a clean headless run; `[~]` → `[x]` happens only after the user confirms the visual check (for example "Session 3.2 looks right").

---

## How the orchestrator works

1. **Read the plan.** List every unchecked task, its dependencies, its files, and its done criteria.
2. **Split it into batches.** A batch is a set of tasks whose dependencies are all ticked and that the plan marked as parallel. Tasks with no parallel tag form a batch of one.
3. **Safety check on parallel batches.** If two tasks in the same batch list the same file, they do *not* run together — the second waits for the first, and I tell you the plan's parallel note was wrong. Example: two tasks both editing `Scripts/GameEvents.gd` would overwrite each other's work if run at the same time.
4. **Start one sub-agent per task.** Sub-agents start with a blank memory, so each prompt carries everything it needs (see template below). All tasks in a batch are started together. Pick the cheapest agent that fits: reading/searching -> `explore-*`; purely mechanical edits -> `fast-*`; real logic -> `implementer-*`. Never use the built-in `general` sub-agent (it runs on the expensive main model). A task that is only a line or two, in a file I already have open, I do myself instead of starting a sub-agent.
5. **Report what started** in chat (task names + files), so you can see the batch before results arrive.
6. **Collect each result.** When a sub-agent finishes, I check its work against the task's done criteria and run the Godot check once myself (see "Verification" below).
   - **Pass, no visual check needed:** tick the task `[x]` in the plan file, and report it in chat.
   - **Pass headless, visual check needed (`[VISUAL CHECK]`):** mark it `[~]` — *not* `[x]` — and report in chat exactly what to look at / press / play. Do not start any task that depends on it. When you confirm the visual check, I change `[~]` to `[x]`; only then do dependents unlock.
   - **Fail or blocked:** leave the box unticked, report what went wrong in chat, and do *not* start any task that depends on it. I either retry by following up with the same sub-agent, or ask you — whichever fits the error.
7. **Next batch** starts only when every task it depends on is ticked `[x]`. A `[~]` task (implemented, awaiting visual confirmation) does not count.
8. **Finish with a summary table** (see "Tracking") plus a final headless run, and an honest list of anything still unticked or blocked.

### Verification

- The orchestrator runs the project's own verification command **once per finished task, one at a time**, after the sub-agent returns. Take the command from the project's instructions file (e.g. its `AGENTS.md`). Example (Godot projects):

  ```powershell
  & "<godot-exe>" --headless --editor --quit
  ```

- Sub-agents do **not** run the verifier themselves while a batch is running. Several verifier copies at once can fight over shared caches/build folders (e.g. Godot's `.godot/` cache) and corrupt each other's results. One check at a time, from the orchestrator, is slower but trustworthy. Note a headless editor/parse check may only register scripts without compiling every function body — when in doubt, also run the real app/scenario headlessly for a few seconds and watch for script errors.
- The headless run only proves scripts and resources load cleanly. For a `[VISUAL CHECK]` task, the remaining check is yours: run the game in the editor, look at / press what the task's **Visual check** line names, and tell me it looks right. I never mark such a task `[x]` from the headless run alone.

---

## Rules that stop sub-agents overwriting each other

- A sub-agent may only edit the files listed in its own task. Anything else it needs, it reports back instead of editing.
- No two sub-agents in the same batch edit the same file (step 3 above).
- Sub-agents never edit the plan file. Tick boxes are mine alone to change, so the plan file never has two writers at once.
- If a task is unclear or its criteria can't be met, the sub-agent reports that plainly instead of guessing or inventing new names/systems.
- If a plan task has no `Files to create/modify:` list, I ask you before starting it — an open-ended task is how files get stepped on.

---

## Sub-agent prompt template

Every sub-agent gets a self-contained prompt built like this (sub-agents have no memory of this chat):

```text
You are working on ONE task from an execution plan in the project at
<project-root>. Read the project's instructions file there first (e.g.
AGENTS.md) and follow it (formatting, naming, verification commands).

TASK: Session 1.1 — Race Enums & Decoupled Event Signals
DEPENDS ON (already done): None
FILES YOU MAY CREATE/MODIFY (only these):
- Scripts/GameEnums.gd
- Scripts/GameEvents.gd

DO:
1. ... (numbered steps copied from the plan)
2. ...

DONE WHEN: <the task's done criteria from the plan, typically a clean verification run>
NOTE: Do not run the verifier yourself; the orchestrator verifies after you finish.
Do not edit the plan file. If anything is unclear or blocked, say so
plainly instead of guessing.

REPORT BACK: files changed, what you did per step, and anything unfinished.
```

For a `[VISUAL CHECK]` task, append to the prompt: the sub-agent is finished when the code is ready for the headless check — the visual confirmation itself is done afterwards by the user, and the orchestrator marks the task `[~]` (not `[x]`) in the meantime. Sub-agents never change checkbox states themselves.

---

## Tracking (both places, on purpose)

- **In the plan file:** the `[ ]` / `[~]` / `[x]` checkboxes. Only the orchestrator changes them: `[ ]` → `[~]` after a clean headless run on a `[VISUAL CHECK]` task, and `[~]` → `[x]` (§Status states) only after the user confirms the visual check. This is the record that survives a closed chat — reopening the plan later shows exactly what is done, e.g. `PostMortems/` style notes are not needed for this.
- **In chat:** one short update per finished task, and a final table:

  | Task | Status | Files changed | Verified |
  |---|---|---|---|
  | Session 1.1 | Done | `Scripts/GameEnums.gd`, `Scripts/GameEvents.gd` | Headless run clean |
  | Session 3.2 | Implemented — awaiting visual check | `Scripts/Track.gd` | Headless clean; user to confirm in the running app |

A task in state `[~]` is reported as "Implemented — awaiting visual check", never as "Done", and does not unlock its dependents.

If the two ever disagree, the plan file wins — it is the one future sessions should trust.
