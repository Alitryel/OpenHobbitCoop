"""Count selectable campaign chapters with a corresponding Godot implementation."""
import argparse
import json
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
PC_CHAPTERS = json.loads((ROOT / "docs/chapters.json").read_text(encoding="utf-8"))


def constant(script, name, brackets):
    body = script.read_text(encoding="utf-8")
    match = re.search(r"^const\s+" + name + r"\s*:?=\s*(" + brackets + r")", body, re.MULTILINE | re.DOTALL)
    if not match:
        raise ValueError(f"{name} missing from {script.name}")
    return json.loads(match[1])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Also verify the figures in both published READMEs")
    args = parser.parse_args()
    project = ROOT / "GodotPrototype"
    campaign = project / "campaign"
    selected = constant(campaign / "expedition_room.gd", "CHAPTERS", r"\[[^\]]+\]")
    scripts = constant(campaign / "campaign.gd", "SCRIPTS", r"\{[^}]+\}")
    scripts["ch01"] = "res://chapter.gd"
    if len(set(selected)) != len(selected) or not set(selected).issubset(PC_CHAPTERS):
        raise ValueError("Lobby contains a duplicate or unknown PC chapter")
    if set(selected) != set(scripts):
        raise ValueError("Lobby and campaign scripts disagree")
    for chapter in selected:
        target = project / scripts[chapter].removeprefix("res://")
        if not target.is_file():
            raise FileNotFoundError(target)
    count, total = len(selected), len(PC_CHAPTERS)
    summary = f"{count}/{total} ({100 * count / total:.1f}%)"
    print("Selectable and implemented:", ", ".join(selected))
    print("Chapter coverage:", summary)
    if args.check:
        for name in ("README.md", "README.en.md"):
            if summary not in (ROOT / name).read_text(encoding="utf-8"):
                sys.exit(f"Update chapter coverage and evidence in {name}")


if __name__ == "__main__":
    main()
