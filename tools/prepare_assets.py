"""Install the local art/audio/data files needed by the Godot editor."""
import argparse
from pathlib import Path, PurePosixPath
import shutil
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
ASSET_LIST = Path(__file__).with_name("asset_paths.txt")


def asset_paths():
    names = ASSET_LIST.read_text(encoding="utf-8").splitlines()
    for name in names:
        path = PurePosixPath(name)
        if not name or path.is_absolute() or ".." in path.parts or ":" in name or chr(92) in name:
            raise ValueError(f"Invalid relative asset path: {name!r}")
    return names


def validate(folder, names):
    return [name for name in names if not (folder / name).is_file()]


def copy_changed(source, dest):
    if dest.exists() and dest.stat().st_size == source.stat().st_size:
        # Only skip equal contents; modified files can have the same size.
        with source.open("rb") as left, dest.open("rb") as right:
            while True:
                block = left.read(1 << 20)
                if block != right.read(1 << 20):
                    break
                if not block:
                    return
    dest.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=dest.parent, delete=False) as handle:
        temp = Path(handle.name)
    try:
        shutil.copyfile(source, temp)
        temp.replace(dest)
    finally:
        temp.unlink(missing_ok=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--from-prepared", type=Path,
                        help="GodotPrototype directory containing previously converted resources")
    parser.add_argument("--project", type=Path, default=ROOT / "GodotPrototype")
    args = parser.parse_args()
    project = args.project.resolve()
    names = asset_paths()
    if args.from_prepared:
        original = args.from_prepared.resolve()
        if original == project:
            parser.error("Choose different source and project directories, or omit --from-prepared to check.")
        missing = validate(original, names)
        if missing:
            sys.exit(f"Source is missing {len(missing)} resources, starting with {missing[:5]}.")
        for name in names:
            src = original / name
            dst = project / name
            copy_changed(src, dst)
            for suffix in [".import", ".uid"]:
                sidecar = Path(str(src) + suffix)
                if sidecar.is_file():
                    copy_changed(sidecar, Path(str(dst) + suffix))
    missing = validate(project, names)
    print(f"{len(names)-len(missing)} / {len(names)} local source assets present")
    if missing:
        sys.exit("Missing resources include: " + ", ".join(missing[:8]))


if __name__ == "__main__":
    main()
