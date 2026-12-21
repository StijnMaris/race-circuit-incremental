#!/usr/bin/env python3
"""Regenerate .opencode/agents/*-<family>.md from templates + models.json.

Usage:
    python .opencode/generate-agents.py            # regenerate all agent files
    python .opencode/generate-agents.py --check    # validate configured models exist (no writes)
"""
import argparse
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent
TEMPLATES = ROOT / "templates"
AGENTS = ROOT / "agents"
MODELS = ROOT / "models.json"
ROLES = ["orchestrator", "planner", "implementer", "fast", "reviewer", "explore"]


def load_models():
    with MODELS.open(encoding="utf-8") as f:
        data = json.load(f)
    families = data["families"]
    models = data["models"]
    for fam in families:
        assert fam in models, f"missing models for family '{fam}'"
        for role in ROLES:
            assert role in models[fam], f"missing model for {fam}/{role}"
    return data


def available_models():
    exe = r"C:\Users\stijn\AppData\Roaming\npm\node_modules\@opencode\cli\bin\opencode.exe"
    try:
        out = subprocess.run(
            [exe, "models"], capture_output=True, text=True, check=True
        ).stdout
    except (FileNotFoundError, subprocess.CalledProcessError) as e:
        print(f"warning: could not run 'opencode models': {e}", file=sys.stderr)
        return None
    return {line.strip() for line in out.splitlines() if line.strip()}


def check(data):
    avail = available_models()
    if avail is None:
        print("skip: opencode CLI unavailable")
        return 0
    bad = 0
    for fam, roles in data["models"].items():
        for role, model in roles.items():
            if model.split("#", 1)[0] not in avail:
                print(f"MISSING: {fam}/{role} -> {model}")
                bad += 1
    if bad:
        print(f"{bad} configured model(s) not available.")
        return 1
    print("all configured models are available.")
    return 0


def render(template_text, family, model):
    suffix = family
    names = {
        "PLANNER": f"planner-{suffix}",
        "IMPLEMENTER": f"implementer-{suffix}",
        "FAST": f"fast-{suffix}",
        "REVIEWER": f"reviewer-{suffix}",
        "EXPLORE": f"explore-{suffix}",
    }
    text = template_text.replace("{{MODEL}}", model)
    for key, val in names.items():
        text = text.replace("{{" + key + "}}", val)
    return text


def generate(data):
    AGENTS.mkdir(parents=True, exist_ok=True)
    count = 0
    for family in data["families"]:
        for role in ROLES:
            tpl_path = TEMPLATES / f"{role}.md"
            if not tpl_path.exists():
                print(f"skip (no template): {role}")
                continue
            model = data["models"][family][role]
            text = render(tpl_path.read_text(encoding="utf-8"), family, model)
            out_path = AGENTS / f"{role}-{family}.md"
            out_path.write_text(text, encoding="utf-8", newline="\n")
            count += 1
    print(f"generated {count} agent files into {AGENTS}")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true", help="validate models only")
    args = parser.parse_args()
    data = load_models()
    if args.check:
        sys.exit(check(data))
    generate(data)
    # also validate after generating
    rc = check(data)
    if rc:
        print("warning: some models are not currently available.", file=sys.stderr)


if __name__ == "__main__":
    main()
