"""Generate the port's English caption catalog from local PC subtitle tables."""

import argparse
import json
from pathlib import Path
import re
import struct
import tempfile

TABLES = (
    "CH_00_DREAMWORLD", "CH_01_HOBBITON", "CH_02_ROASTMUTTON",
    "CH_02A_TROLLHOLE", "CH_04_OVERHILL", "PAGETURNS",
)
# These are the book pages accompanying the implemented chapters.
STORY_PAGES = {f"NARRATOR_PT{i:02}" for i in range(1, 7)} | {
    "NARRATOR_PT01_ALT", "NARRATOR_PT02_ALT",
}
TIMING = re.compile(r"<[0-9.]+>")


def read_table(path, codepage):
    raw = path.read_bytes()
    if len(raw) < 4:
        raise ValueError(f"{path}: missing string count")
    count, = struct.unpack_from("<I", raw)
    base = 4 + 4 * count
    if base > len(raw):
        raise ValueError(f"{path}: truncated offset table")
    offsets = (*struct.unpack_from(f"<{count}I", raw, 4), len(raw) - base)
    if offsets[0] != 0:
        raise ValueError(f"{path}: unexpected first string offset")
    rows = {}
    for start, end in zip(offsets, offsets[1:]):
        if not (0 <= start < end <= len(raw) - base) or (start | end) % 2:
            raise ValueError(f"{path}: invalid string range {start}..{end}")
        record = raw[base + start:base + end].decode("utf-16-le")
        # PC releases store Windows-codepage bytes in UTF-16 code units.
        fields = record.rstrip("\0").encode("latin-1").decode(codepage).split("\0")
        if len(fields) < 2:
            raise ValueError(f"{path}: incomplete subtitle at {start}")
        key, body = fields[:2]
        if key in rows:
            raise ValueError(f"{path}: duplicate subtitle {key}")
        rows[key] = (body, fields[2].strip() if len(fields) > 2 else "")
    return rows


def clean(text):
    return " ".join(TIMING.sub(" ", text).replace("''", '"').split())


def catalog(root):
    ids, texts, speakers = {}, {}, {}
    for table in TABLES:
        name = f"{table}_SUBTITLES.BIN"
        en = read_table(root / "ENG" / name, "cp1252")
        ru = read_table(root / "RUS" / name, "cp1251")
        for key, (caption, speaker) in en.items():
            if table == "PAGETURNS" and key not in STORY_PAGES:
                continue
            body = clean(caption)
            if not body:
                continue
            ids[key] = body
            # Cinematic controllers and sound banks use both forms.
            ids[key.removeprefix("VOICE_")] = body
            if key not in ru:
                continue
            russian, actor = ru[key]
            if actor:
                # The English Hobbiton table omits the speaker field.
                name_id = key.removeprefix("VOICE_").split("_", 1)[0]
                speakers[actor] = speaker or {
                    "FEMHOBBITA": "Hobbit", "MALEHOBBITA": "Hobbit",
                }.get(name_id, name_id.capitalize())
            for form in (clean(russian), TIMING.sub("", russian).strip(),
                         TIMING.sub("", russian).replace("  ", " ").strip()):
                if form:
                    texts.setdefault(form, body)

    # Additional port captions for clips that lack an English retail cue.
    ids["VOICE_ORI_02_01"] = ids["ORI_02_01"] = "[humming]"
    ids["HOLBERT_01_06"] = (
        "Mr. Baggins, take the wheat to the mill. Sandyman will grind it into flour for you."
    )
    texts["Гэндальф приближается к дому Бильбо…"] = "Gandalf approaches Bilbo's home…"
    speakers.update({"Тётушка Ежевикинс": "Gammer", "Холберт": "Holbert",
                     "Холман": "Holman", "Рассказчик": "Narrator"})
    return {"ids": ids, "texts": texts, "speakers": speakers}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("game", type=Path, help="Local PC installation containing Common/SUBTITLES")
    parser.add_argument("--project", type=Path, default=Path("GodotPrototype"))
    args = parser.parse_args()
    data = catalog(args.game / "Common" / "SUBTITLES")
    destination = args.project / "localization" / "en_subtitles.json"
    destination.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile("w", dir=destination.parent, encoding="utf-8", delete=False) as out:
        temporary = Path(out.name)
        try:
            json.dump(data, out, ensure_ascii=False, sort_keys=True, indent=2)
            out.write("\n")
        except BaseException:
            out.close()
            temporary.unlink(missing_ok=True)
            raise
    try:
        temporary.replace(destination)
    finally:
        temporary.unlink(missing_ok=True)
    print(f"{destination}: {len(data['ids'])} cue keys, {len(data['speakers'])} speakers")


if __name__ == "__main__":
    main()
