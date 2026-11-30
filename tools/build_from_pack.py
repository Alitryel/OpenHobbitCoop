"""Build a local playable PCK from this checkout and a matching co-op EXE/PCK."""
import argparse
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("donor", type=Path, help="Local co-op export of the same version")
    parser.add_argument("--godot", default="godot", help="Path to the Godot editor executable")
    parser.add_argument("--output", type=Path, default=ROOT / "build" / "local.pck")
    args = parser.parse_args()
    source = args.donor.resolve(strict=True)
    target = args.output.resolve()
    if source == target:
        parser.error("Choose an output path different from the donor.")
    target.parent.mkdir(parents=True, exist_ok=True)
    helper = ROOT / "tools" / "pack_tool"
    with tempfile.TemporaryDirectory(dir=target.parent) as temp:
        pack = Path(temp) / "game.pck"
        subprocess.run([args.godot, "--headless", "--path", str(helper), "--script",
                        str(helper / "assemble.gd"), "--", str(source),
                        str(ROOT / "GodotPrototype"), str(ROOT / "tools" / "asset_paths.txt"),
                        str(pack)], check=True)
        pack.replace(target)
    print(target)


if __name__ == "__main__":
    main()
