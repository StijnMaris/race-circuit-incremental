---
name: post-mortem
description: Run a blameless post-mortem for an incident, bug, failed change, or a chat/session to look back on — use for "post-mortem on this chat", "run on all chats", and "what went wrong" — gather timeline, identify root cause and contributing factors, document lessons learned, and define action items
---

# Post Mortem

Use this skill when the user wants to run or write a post-mortem for an incident, bug, failure, or failed change. Also use it when the user asks to look back on work — for example "post-mortem on this chat", "run on all chats", "what went wrong?", or summarizing a debugging or agent–user session into a post-mortem document. A plain summary is not enough: run the full workflow below, including the communication analysis, action items, coverage ledger, and the gated `AGENTS.md` step.

> **Project-specific parts in this copy:** `PostMortems/coverage.md` is this project's list of already-checked chats, `AGENTS.md` is this project's lessons file, and the Godot run command comes from `AGENTS.md`. In another project, find the matching files first (or ask the user) — do not assume these paths or commands exist there.

## Workflow

### 1. Gather context

- Confirm the subject: what happened, when it was noticed, how it was detected, and what the impact was (users affected, data lost, money lost, reputation, schedule impact).
- Confirm scope before gathering evidence: what is included, what is excluded, and the date/session/commit window. Record the scope in the post-mortem identifiers.
- Pick the size and rate how bad it was, using the scale in the template:
  - **Lite** for one small incident (for example a single key clash fixed in the same session): fill in only Summary, Timeline, Root cause, Action items, and Open questions.
  - **Full** for multi-chat look-backs, player-facing breakage, lost data, or a failed change with follow-up work: fill in every section.
  - Rate the impact that actually happened, not the worst that could be imagined. For example, the F1 cheat-key clash slowed development only, so it is not rated like a crash that stops play.
- If the scope is "all chats" (or any periodic/multi-session retro):
  - Read `PostMortems/coverage.md` first. The chats to analyze are the sessions in scope **minus** those already listed there as `covered`. Do not re-analyze covered chats.
  - A session listed as `partial` is re-checked only for the parts not yet covered; a session listed as `excluded` is skipped unless the user changes the scope that excluded it.
  - An explicit user instruction to redo/re-run already-covered chats overrides the ledger; note the reason in the new post-mortem.
  - Do not mark the session running this post-mortem as `covered` in this run — it becomes eligible on the next run.
  - Mark a chat `covered` only if its content was actually inspected in this run, not merely mentioned by another chat.
- Collect evidence before analysis, from this project's real sources:
  - The chats in scope: OpenCode sessions (ID, title, date). For "all chats" runs, only the new/uncovered chats (see the coverage rule above). If the only source is the current chat, say so — the result is lower-confidence than one built from session records.
  - Earlier post-mortems in `PostMortems/` and `PostMortems/coverage.md`, so finished work is not repeated.
  - Git history: `git log`, `git status` (this repo has untracked files that `git log` alone would miss), `git diff`, reverted or hotfixed changes. Note commit hashes for key changes.
  - Project files touched by the incident: relevant scripts/scenes, plus `TODO.md` and `AGENTS.md` (to check what was already recorded).
  - Errors and logs: Godot editor/console output and a headless run (using the Godot command in `AGENTS.md`) to see errors without showing the game window; crash logs if any exist. This project has no CI (no automatic online test runs) — do not look for CI output unless the user says it exists.
  - Reproduction steps and workarounds that were tried.
  - Related issues, TODOs, or session notes.
- Record the sources actually used in the template's Evidence sources section, and point key claims to their source (chat/session, commit, file, or log/run output) so a reader can check them without redoing the whole investigation. Also record what could not be checked (missing chats, logs, or files) as limitations.
- Capture the agent–user interaction as part of the context: where the agent misread intent, missed context, made an assumption, or applied a premature fix. Note what the user clarified and when.

### 2. Build the timeline

- Reconstruct a chronological timeline from the evidence, in the order things really happened: first symptoms → detection → mitigation/workaround → recovery → follow-up. Record the time the symptom was first seen and the time it was noticed/reported separately when both are known — do not merge them.
- Record unknowns explicitly instead of filling gaps with guesses.
- For multi-chat ("all chats") runs, keep the timeline short — one line per chat or date is enough, and chats with no finding can be grouped in one line. Put the detail in the findings instead: group repeated problems together (for example "requests were not confirmed first", with the chats as examples under it) rather than repeating the same lesson chat by chat.

### 3. Root cause analysis

- Walk the causal chain (for example, the 5 Whys) toward the root cause. Do not stop at the first easy answer.
- Test the cause before settling on it: "If we removed this cause, would the same problem happen again?" If yes, keep digging, or look for another cause alongside it. For example, "the drag amount was wrong" does not by itself teach the agent to confirm what "move the tree" means or to test dragging with the lines attached — keep going until the cause points at something the agent or process can change next time.
- Distinguish root cause, contributing factors, and proximate triggers in the findings.
- Name at least one contributing factor (a missing check, tooling gap, unclear step, or similar), or state that none was found and what was checked.
- Write triggers neutrally and without blame: describe the situation (for example "the request was short and could mean two things, and there was no confirmation step"), do not list a person's exact words as the cause. Focus on causes the agent or process can change.

### 4. Write the post-mortem

- Follow the structure in `references/postmortem-template.md`.
- Write the post-mortem to `PostMortems/YYYY-MM-DD-<slug>.md` in this repository: the date is the analysis/write-up date, and the slug is lowercase kebab-case naming the incident or session subject (e.g. `2026-12-06-all-chats-followup.md`).
- Before creating a new file, check `PostMortems/` for an existing post-mortem covering the same incident or window. If one exists, update it; or, for a follow-up window, create a new file that covers only the new ground, links the previous post-mortem, and does not repeat its timeline or action items unless their status changed.
- In the identifiers, state the scope (included/excluded) and the sessions/commits actually covered by this run.
- In the same run, update `PostMortems/coverage.md`: add each newly covered chat (session ID as known, title, chat date, `covered-in` file, status) and set its last-checked date. Use the longest session ID known; a prefix match against an existing entry counts as already covered.
- If an "all chats" run finds no new or uncovered chats, do not create an empty post-mortem — report that there is nothing new to cover (and update the ledger's last-checked date).
- Keep the write-up blameless: focus on systems and process, not individuals.

### 5. Define action items

- Convert each lesson learned into concrete, owned, verifiable action items with follow-up tracking.
- Repeat the template's action-item block once per item, numbered. **Every field is mandatory**: action, owner, priority, due date or trigger, verification, generalized follow-up rule, and status. Never leave a field blank and never write only "ongoing" — a plain word like that cannot be checked and can never be late. If a field truly does not apply, write `n/a — <reason>`.
  - **Owner:** who does the work (and who checks it is done, if that is someone else) — for example `agent, checked by user`. "Agent (ongoing)" alone does not count as owned.
  - **Due date or trigger:** a real date, or a clear event that starts it — for example "before the next change that adds a `KEY_*` binding" or "next session". It must be possible to tell when the item is due.
  - **Verification:** the concrete check that shows the item is done, and the proof to record when it is done — for example a search result, a headless Godot run with no script errors, or a commit/file that shows the change.
  - **Status:** start every item as `open`. When later evidence shows an item is finished, update it to `done` (with date and proof) or `superseded` (with a link to the item that replaced it) instead of creating a duplicate item.
- Mirror every `open` item into `TODO.md` as a checkbox under a suitable heading, linking back to this post-mortem item. When an item's status changes, update both places.
- Every action item must specify a **generalized solution**: state the root cause and the lasting rule to apply, so future sessions do not repeat the same issue.

### 6. Write down durable lessons (gated)

- After defining the action items, identify which lessons are durable, **generalized** rules — not session-specific fixes, fix logs, or one-off workarounds.
- Before editing the project's durable instruction file (for this repository: `AGENTS.md`): re-read the relevant sections, check for duplicates or conflicts with existing rules, and propose the exact generalized wording to the user for confirmation.
- Persist only confirmed, generalized rules. If a lesson is uncertain, duplicative, or declined, record it in the post-mortem (e.g. as an open question) instead of writing it to standing instructions.
- Persisting the generalized rules into standing instructions is part of the retro: action items that are not written down have no preventive effect on future sessions.

### 7. Final check and report

- This run writes only the post-mortem itself, plus the agreed updates to `PostMortems/coverage.md`, `TODO.md`, and (after confirmation) `AGENTS.md`. Fixing code or bugs found while looking back is a separate job unless the user asks for it in this run — record such finds as action items or open questions instead of silently fixing them.
- Before reporting done, check the finished file:
  - Every heading is filled in, or marked `n/a — <reason>` (lite runs omit the sections listed in step 1).
  - Every file path, session ID, and commit named in it exists / matches its source.
  - The sessions listed as covered match the entries added to `PostMortems/coverage.md` in this run.
  - Every `open` action item is also a checkbox in `TODO.md`, and no item is left with a blank field or only "ongoing".
  - `AGENTS.md` gained only confirmed, generalized rules (step 6).
  - Quotes follow the paraphrase rule below.
- Give the user a short report: the file created or updated, the main cause in one sentence, the open action items, the files changed, and anything that could not be checked.

## Communication-focused analysis

- For agent-caused incidents, include a communication breakdown: misunderstood requirement, missing context, wrong assumption, or unclear handoff between agent and user.
- Record what was unclear to the user and what clarifying question the agent should have asked.

## Rules

- Never invent facts or timeline entries; mark unverified items as hypotheses.
- Separate confirmed facts from open questions.
- Keep language blameless and constructive.
- Keep the final document concise and actionable; every action item must have all fields filled in (or `n/a — <reason>`), a clear owner, a specific due date or trigger, and an open/done status — and every open item must also be listed in `TODO.md`.
- Phrase action items and lessons as generalized root-cause rules, not one-off instance fixes (e.g. "when cloning a Path2D + Curve2D pair, copy the full transform chain" instead of "the racing line was fixed via Node 2D") — specific fixes don't transfer to future similar situations.
- Treat `PostMortems/coverage.md` as the source of truth for which chats have already been checked: never re-analyze a chat listed as `covered` unless the user explicitly asks for a redo, and never mark a chat covered unless its content was actually inspected.
- Write what people said in plain words instead of long word-for-word quotes. Quote exact words only when the wording itself is the evidence (for example a short ambiguous phrase such as "can we not use it?"). Leave out private details that are not needed (names, emails, secrets, personal file paths), and keep the tone fair — for example "the agent added the cheat on F1 without checking; the user caught it in the same session" teaches the same lesson as a frustrated quote, without the sting.
