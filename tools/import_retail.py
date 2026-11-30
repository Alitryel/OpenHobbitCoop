"""Generate part of the port's editor data from the local Russian Windows game."""
import argparse
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
INTERFACE_ITEMS = (
    "CPBORDERENDS", "CPBORDERMIDDLE", "HUD_BERRIE", "HUD_EMPTYBERRIE", "JUMPATTACKMETER_EMPTY",
    "JUMPATTACKMETER_STAFF", "JUMPATTACKMETER_STING", "SILVER_PENNY_MF",
)


def terrain(game, project):
    from xbmp import read_xbmp
    table = json.loads(Path(__file__).with_name("shire_textures.json").read_text(encoding="utf-8"))
    src = game / "Levels" / "CH01_HOBBITON"
    out = project / "ch01_world" / "textures"
    out.mkdir(parents=True, exist_ok=True)
    for name, mode in table.items():
        slug = re.sub(r"[^a-z0-9_-]+", "_", Path(name).stem.lower()).strip("_")
        read_xbmp(src / name).convert(mode).save(out / (slug + ".png"))
    print(f"Converted {len(table)} Hobbiton textures.")


def interface(game, project):
    from xbmp import read_xbmp
    from PIL import Image
    from native_font import export_font
    src = game / "Common"
    out = project / "campaign" / "interface"
    out.mkdir(parents=True, exist_ok=True)
    for name in INTERFACE_ITEMS:
        read_xbmp(src / "HUD" / (name + ".XBMP")).save(out / (name.lower() + ".webp"), lossless=True)
    read_xbmp(src / "UI" / "HEALTHPOTION_ICON.XBMP").save(out / "healthpotion_icon.webp", lossless=True)
    frame = read_xbmp(src / "UI" / "UI_MAINFRAME512.XBMP")
    frame.thumbnail((900, 900), Image.Resampling.LANCZOS)
    frame.save(out / "ui_mainframe512.webp", quality=94)
    export_font(read_xbmp(src / "UI" / "FONTEXTENDED.XBMP"), out)
    print("Converted 10 interface textures and the bitmap font.")


def menu(game, project, ffmpeg):
    encoder = shutil.which(ffmpeg)
    if not encoder:
        raise ValueError(f"FFmpeg executable not found: {ffmpeg}")
    src = game / "Common" / "New_intro_final.bik"
    out = project / "campaign" / "interface" / "writing_desk.ogv"
    out.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=out.parent) as temp:
        clip = Path(temp) / "menu.ogv"
        for options in ([], ["-g", "1"]):
            subprocess.run([encoder, "-v", "error", "-y", "-i", str(src), "-map", "0:v:0", "-an",
                            "-pix_fmt", "yuv420p", "-c:v", "libtheora", "-q:v", "8",
                            *options, str(clip)], check=True)
            # Some Windows libtheora builds emit corrupt interframes. Decode
            # the full stream and retry with independent frames if necessary.
            check = subprocess.run([encoder, "-v", "error", "-xerror", "-i", str(clip),
                                    "-f", "null", "-"], capture_output=True)
            if check.returncode == 0:
                break
        else:
            raise ValueError("The title movie failed verification. Try another FFmpeg build.")
        clip.replace(out)
    print("Converted and decoded the title loop.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("game", type=Path, help="Local PC game directory with Common/ and Levels/")
    parser.add_argument("--project", type=Path, default=ROOT / "GodotPrototype")
    parser.add_argument("--only", choices=["terrain","interface","menu","all"], default="all")
    parser.add_argument("--ffmpeg", default="ffmpeg")
    args = parser.parse_args()
    try:
        if args.only in ["all","terrain"]:
            terrain(args.game, args.project)
        if args.only in ["all","interface"]:
            interface(args.game, args.project)
        if args.only in ["all","menu"]:
            menu(args.game, args.project, args.ffmpeg)
    except (OSError, ValueError, subprocess.CalledProcessError) as exc:
        parser.exit(1, f"Import failed: {exc}\n")


if __name__ == "__main__":
    main()
