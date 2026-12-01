"""Check the first-run picker and persisted preferences using disposable profiles."""
import argparse
import os
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--project", type=Path, default=ROOT / "GodotPrototype")
    parser.add_argument("--pack", type=Path)
    args = parser.parse_args()
    base = [args.godot, "--headless", "--audio-driver", "Dummy"]
    if args.pack:
        base += ["--main-pack", str(args.pack.resolve(strict=True))]
    else:
        base += ["--path", str(args.project.resolve(strict=True))]
    base += ["--script", str(ROOT / "tests" / "language_choices.gd"), "--"]
    with tempfile.TemporaryDirectory(prefix="hobbit-languages-") as temp:
        for mode in ("fresh", "reload", "legacy"):
            profile = Path(temp, "legacy" if mode == "legacy" else "new")
            profile.mkdir(exist_ok=True)
            env = dict(os.environ, APPDATA=str(profile), XDG_DATA_HOME=str(profile),
                       XDG_CONFIG_HOME=str(profile))
            subprocess.run([*base, mode], env=env, check=True, timeout=60)


if __name__ == "__main__":
    main()
