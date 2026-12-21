# Post-Mortem Template

Use this structure when writing a post-mortem. Fill in each section from verified evidence gathered during the workflow in the parent skill. **Lite** post-mortems (one small incident) fill in only Summary, Timeline, Root cause, Action items, and Open questions, and say so in the identifiers. **Full** post-mortems fill in every section.

## Title and identifiers

- Incident / bug / change name:
- Date of occurrence:
- Date of analysis / write-up:
- Size: lite / full (lite = one small incident — fill in only Summary, Timeline, Root cause, Action items, and Open questions)
- Severity / impact level: (rate the impact that actually happened, not the worst imaginable — 1 = game cannot be played, or player save data is lost/corrupted; 2 = a feature is broken but the game runs, e.g. an upgrade-purchase crash; 3 = development only is slowed down or confused, no player harm, e.g. the F1 cheat-key clash; 4 = only working habits caused trouble, no code defect, e.g. the agent misread a request and the mistake was caught before it affected play. Give the level and a one-line reason.)
- Scope included:
- Scope excluded:
- Sessions / commits covered: (for all-chats runs, list each session ID analyzed in this run — new chats only, not already-covered ones)
- Previous post-mortem: (link if this is a follow-up; otherwise n/a)
- Coverage ledger (`PostMortems/coverage.md`) updated: yes / no

## Evidence sources

- Sources actually used: (chats read — IDs/titles/dates; earlier post-mortems; commits; files; run outputs/logs. Point key claims below to one of these so they can be checked.)
- Limitations: (what could not be checked — missing chats, logs, or files — and how confident the findings are because of that. For example: "based only on the current chat, from memory" means lower confidence.)

## Summary

- One-paragraph description of what happened and the outcome.
- Confirmed impact (users, data, money, schedule).

## Timeline

- Chronological entries with timestamps where known, in the order things really happened — keep "first seen" and "noticed/reported" as separate times when both are known:
  - First symptoms
  - Detection (who noticed, and how)
  - Mitigation / workaround
  - Recovery
  - Follow-up actions taken
- For multi-chat runs keep this short (one line per chat/date; chats with no finding can be grouped in one line) and put the detail under Root cause / Lessons learned, grouped by repeated problem with the chats as examples.

## Root cause

- Root cause statement (systemic, not just the immediate trigger). Include the test: "If we removed this cause, would the same problem happen again?" — if yes, keep digging or name another cause alongside it.
- Proximate triggers that activated it — written neutrally as the situation (e.g. "the request was short and could mean two things, and there was no confirmation step"), not as a person's exact words or fault.
- Contributing factors (process, tooling, environment gaps). Name at least one, or write "none found — checked …".
- For multi-chat runs: group repeated problems under one cause here, with the chats as examples, instead of writing a separate cause per chat.

## Lessons learned

- What went well (detection, mitigation, communication).
- What went poorly (contributing factors).
- For multi-chat runs: group repeated problems here too, with chats as examples, instead of repeating the same lesson under every chat. Write what people said in plain words; quote exact words only when the wording itself is the evidence, and leave out private details that are not needed.

## Action items

Repeat this block once per item, numbered (1., 2., …). Every field must be filled in — never leave a field blank, and never write only "ongoing". If a field truly does not apply, write `n/a — <reason>`.

- Action item:
- Owner: (who does the work, and who checks it is done if that is someone else — e.g. "agent, checked by user")
- Priority / severity:
- Due date or trigger: (a real date, or a clear event that starts it — e.g. "before the next change that adds a `KEY_*` binding". It must be possible to tell when the item is due.)
- Verification: (the concrete check that shows it is done, and the proof to record — e.g. a search result, a headless Godot run with no script errors, or a commit/file)
- Status: open / done / superseded (start as `open`; when finished, add the date and proof here, or link the item that replaced it)
- Also listed in `TODO.md`: yes / no — reason (every `open` item must also be a checkbox in `TODO.md`, linking back here)
- Generalized follow-up rule: how the root cause should be prevented or handled in future similar situations (state the lasting rule, not a one-off fix).

## Agent–user communication

- Where the agent misunderstood or missed context:
- What the user clarified:
- What the agent should have asked / done differently:

## Open questions / unknowns

- Items that could not be determined during analysis and need follow-up.
