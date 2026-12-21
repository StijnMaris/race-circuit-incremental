# OpenCode agent setup

Moved here from the project `AGENTS.md` so it is not loaded into every agent session.

Four primary agents are available, one per model family: `orchestrator-free`, `orchestrator-go-free`, `orchestrator-go`, `orchestrator-claude` (Claude models via the `claude-agent` provider). Each routes to a matching family of subagents (`planner-*`, `implementer-*`, `fast-*`, `reviewer-*`, `explore-*`).

Model picks live in `.opencode/models.json`; agent files are generated from `.opencode/templates/*.md` by `.opencode/generate-agents.py`. To update models (e.g. when a free model disappears), edit `models.json` and run `python .opencode/generate-agents.py` (add `--check` to validate against `opencode models`).
