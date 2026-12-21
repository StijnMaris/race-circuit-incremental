# Global OpenCode setup bundle

Copy of the user-level setup, so a new machine matches this one.

Install: `powershell -ExecutionPolicy Bypass -File .opencode\global\install.ps1`

Installs into `~/.config/opencode`: skills (execution-plan, game-design, godot-optimization, post-mortem, i-have-adhd), `OrchestratorWorkflow.md`, `CLAUDE.md` (shared rules), `AGENTS.md`, and a minimal `opencode.json` (superpowers plugin + instructions) if none exists.

Not included on purpose (secrets / machine-specific): `service.json` (remote password), provider API keys, the local Unsloth provider. Set up the `claude-agent` provider, `claude` login and remote access on the laptop by hand.

Refresh the bundle after changing the originals in `~/.config/opencode` or `C:\.local\CLAUDE.md`.
