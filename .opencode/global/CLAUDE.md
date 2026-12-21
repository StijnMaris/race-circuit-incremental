# Global instructions

## Use sub-agents only when they save tokens

Every sub-agent is a fresh session: it pays the full system prompt and instructions again, then re-reads files you may already have read. Running them in parallel saves time, not tokens.
- Do small and medium work directly (a few files, edits you already have the context for), e.g. a one-function fix in `Track.gd` you just read.
- Delegate only big, self-contained jobs whose raw output you do not need to keep, e.g. "search all scripts for `KEY_*` bindings and list them", or a whole execution-plan task with its own file list.
- Give each sub-agent the cheapest model that can do the job (search -> explore, mechanical edits -> fast).
- Do not delegate just to get a second opinion; ask for a review only when the change is risky or the user asks.
- Run sub-agents in parallel only when the plan allows it and their files do not overlap.

## Usage budget check before every task

The budget is the user's **5-hour usage window** (shown in their account usage), not the context window of the current chat. The agent cannot see this number itself.

Before starting any task, estimate how much of the 5-hour window it will use (files to read, edits, sub-agent runs, test runs). Tell the user the estimate in one line, e.g. "Estimate: ~5% of the 5-hour window".
- If the user has said how much of the window is used, compare against what is left, e.g. "Estimate: ~5% of the window, 70% left". If the estimate is more than 60% of what is left, do not start: tell the user and suggest a smaller split of the task.
- If the current usage is unknown, give the estimate and go ahead unless the task is very large; for very large tasks, ask the user for their current usage first.
- Sub-agents count too: they use the same 5-hour window, even though they have their own context.
- The estimate is a rough guess, not an exact count; when unsure, round up.
- A full context window is not a reason to stop: long chats get summarised automatically. For big tasks, still keep a short hand-off note (e.g. in `Design/`) so nothing is lost if that happens.
