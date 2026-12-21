# Execution plan template

Plan skeleton. Replace `<…>`; keep every field — write `None` / `n/a — <reason>` instead of deleting a field. Delete these guidance notes when filling in.

```markdown
# <Feature> Build & Execution Plan

Breaks down [<Feature>Design.md](<design>) and [GameVision.md](<vision>) into
<N> sessions (each ~1–2 files). Any future session can pick up the next
unchecked item whose dependencies are `[x]`, verify it, and check it off —
only the orchestrator changes checkboxes.

## How to Use This Plan

1. Pick a session whose **Depends on** items are `[x]`. `[~]` does not count.
2. **Parallel sessions:** same `[PARALLEL GROUP]` tag = disjoint files, safe to
   run together. No tag = one at a time, in order.
3. **Verification after every session:** `<project verification command from AGENTS.md>`
4. `[VISUAL CHECK]` sessions: clean headless run earns `[~]`; the user runs the
   game, looks at/presses the session's Visual check line, and confirms.
   Only then `[~]` → `[x]`.

### Status states

- `[ ]` — Not started, or verification failed and it needs fixing.
- `[~]` — Implemented and headless-clean, awaiting visual confirmation.
  Not finished; satisfies no `Depends on:`.
- `[x]` — Finished and verified (plus user visual confirmation if tagged).

## Dependency & Parallelism Map

​```text
Phase 1: <name>
  ├── [Session 1.1] <title> (<files>) [PARALLEL GROUP A]
  └── [Session 1.2] <title> (<files>) [PARALLEL GROUP A]
            │
            ▼
Phase 2: <name>
  └── [Session 2.1] <title> — Depends on: 1.1, 1.2
​```

## Phase 1 — <name>

### [ ] Session 1.1 — <Title> `[PARALLEL GROUP A]`
- **Depends on:** None
- **Files to create:**
  - `<path>`
- **Files to modify:**
  - `<path>` (one line only: <what>)
- **Tasks:**
  1. <Concrete step: exact class/signal/method names and numbers from the design.>
  2. …
- **Done criteria:** `<verification command>` exits cleanly with zero script
  errors; <any observable/numeric check, with before/after numbers recorded>.

### [ ] Session 1.2 — <Title> `[VISUAL CHECK]`
- **Depends on:** Session 1.1
- **Files to modify:**
  - `<path>`
- **Tasks:**
  1. …
- **Done criteria:** Headless run passes. Tagged `[VISUAL CHECK]` —
  orchestrator marks `[~]`, not `[x]`.
- **Visual check (user, in the editor):** <exactly what to look at / press / play
  and what "right" looks like>.

## Future improvements (not sessions)

- <Deferred idea + why deferred. Prune an item when its session ticks `[x]`.>
```

## Hand-off note (in the chat report, not the plan)

End with: **Plan:** `<path>` · **Sessions:** `<N>` · **Next step (separate):**
user approval, then the orchestrator workflow runs it. Do not start batches,
sub-agents, verification, or checkbox changes inside the plan-making skill.
