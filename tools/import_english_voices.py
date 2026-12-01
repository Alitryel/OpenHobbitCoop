"""Import the port's English PC dialogue and native facial-animation envelopes."""

import argparse
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
import shutil
import struct
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[1]
VOICE_DIRECTORIES = {
    "ch01_voice": "DX_CH01_PC",
    "campaign/ch02_data/voice": "DX_CH02_PC",
    "campaign/ch02a_data/voice": "DX_CH02A_PC",
    "campaign/ch04_data/voice": "DX_CH04_PC",
}
DREAM_AUDIO = "campaign/ch00/audio"
DREAM_VOICES = {f"BILBO_DW_{i:02}" for i in range(1, 7)} | {"BOLG_11_01"}
OPENING_VOICES = {"BILBO_01_01", "BILBO_01_20"} | {f"GANDALF_01_{i:02}" for i in range(1, 6)}


def targets(manifest):
    by_bank = {}
    for entry in manifest.read_text(encoding="utf-8").splitlines():
        path = Path(entry)
        if path.suffix.lower() != ".ogg":
            continue
        name = path.stem.upper()
        directory = path.parent.as_posix()
        bank = VOICE_DIRECTORIES.get(directory)
        if directory == DREAM_AUDIO:
            if name in DREAM_VOICES:
                bank = "DX_CHDW_PC"
            elif name == "GOBLIN_08_05":
                bank = "DX_CH08_PC"
        if bank:
            by_bank.setdefault(bank, {})[name] = path
    required = set(VOICE_DIRECTORIES.values()) | {"DX_CHDW_PC", "DX_CH08_PC"}
    if set(by_bank) != required:
        raise ValueError(f"Missing voice directories in {manifest}")
    return by_bank


def archive_entries(index):
    data = index.read_bytes()
    count, = struct.unpack_from("<I", data, 16)
    records, names = struct.unpack_from("<II", data, 32)
    entries = {}
    for i in range(count):
        a, b, _, ext, offset, length = struct.unpack_from("<6I", data, records + i * 24)
        name = b"".join(data[names + pos:].split(b"\0", 1)[0] for pos in (a, b, ext))
        entries[name.decode("ascii").upper()] = (offset, length)
    return entries


def extract_bank(source, entries, bank, destination):
    filename = bank + ".AUDIOPKG"
    if source.is_dir():
        shutil.copyfile(source / filename, destination)
        return
    if filename not in entries:
        raise ValueError(f"{filename} is missing from {source}. Supply the English PC dialogue banks.")
    offset, length = entries[filename]
    with source.with_suffix(".000").open("rb") as stream:
        stream.seek(offset)
        data = stream.read(length)
    if len(data) != length:
        raise ValueError(f"Incomplete {filename} in the PC archive")
    destination.write_bytes(data)


def mouth_envelopes(bank, wanted):
    # PC v1.6 stores 30 Hz mouth poses separately from the compressed wave.
    data = bank.read_bytes()
    if data[:4] != b"v1.6" or data[16:23] != b"Windows":
        raise ValueError(f"Expected a Windows v1.6 AUDIOPKG at {bank}")

    def u32(at):
        return struct.unpack_from("<I", data, at)[0]

    count = u32(160)
    names = 236
    lips = names + u32(172)
    ids = lips + u32(176)
    offsets = ids + 8 * count
    descriptors = offsets + 4 * count
    headers = descriptors + u32(168) + 2 * (count + 1)
    if u32(196) != count or u32(224) != 40:
        raise ValueError(f"Unsupported PC voice sample layout at {bank}")
    result = {}
    for i in range(count):
        name_at, descriptor = struct.unpack_from("<HH", data, ids + 8 * i)
        start = names + name_at
        name = data[start:data.index(b"\0", start)].decode("ascii")
        if name not in wanted:
            continue
        value = u32(descriptors + u32(offsets + 4 * descriptor) + 4)
        sample = headers + (value & 0x3fff) * 40
        start = lips + u32(sample + 12)
        frames, rate = struct.unpack_from("<II", data, sample + 24)
        length = (frames * 30 + rate - 1) // rate
        if data[start] != 30 or start + 1 + length > ids:
            raise ValueError(f"Invalid mouth data for {name} in {bank.name}")
        result[name] = list(data[start + 1:start + 1 + length])
    if set(result) != wanted:
        raise ValueError(f"Missing mouth poses in {bank.name}: {wanted - result.keys()}")
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--english", required=True, type=Path,
                        help="Directory holding English DX_*.AUDIOPKG files, or their single-volume DFS index")
    parser.add_argument("--decoder", required=True, type=Path, help="HMCT Audiopkg Manager's audiopkg.dll")
    parser.add_argument("--dotnet", default="dotnet", help="Runtime for the HMCT decoder")
    parser.add_argument("--ffmpeg", default="ffmpeg")
    parser.add_argument("--project", type=Path, default=ROOT / "GodotPrototype")
    parser.add_argument("--manifest", type=Path, default=ROOT / "tools/asset_paths.txt")
    args = parser.parse_args()
    english = args.english.resolve(strict=True)
    decoder = args.decoder.resolve(strict=True)
    runtime = shutil.which(args.dotnet)
    if not runtime:
        parser.error(f"Cannot find .NET runtime: {args.dotnet}")
    runtime = str(Path(runtime).resolve())
    by_bank = targets(args.manifest)
    entries = {} if english.is_dir() else archive_entries(english)
    dest = args.project.resolve() / "localization/en"
    dest.parent.mkdir(parents=True, exist_ok=True)
    # All decoding succeeds before any live game asset is replaced.
    with tempfile.TemporaryDirectory(prefix=".hobbit-voices-", dir=dest.parent) as temp:
        cache = Path(temp)
        staging = cache / "out"
        encoded = []
        lips = {}
        for bank_name, expected in sorted(by_bank.items()):
            folder = cache / bank_name
            folder.mkdir()
            bank = folder / (bank_name + ".AUDIOPKG")
            extract_bank(english, entries, bank_name, bank)
            if bank_name == "DX_CHDW_PC":
                lips.update(mouth_envelopes(bank, DREAM_VOICES))
            elif bank_name == "DX_CH01_PC":
                lips.update(mouth_envelopes(bank, OPENING_VOICES))
            subprocess.run([runtime, str(decoder), "-e", "-d", str(bank)], cwd=folder,
                           check=True, stdout=subprocess.DEVNULL)
            samples = {f.stem.upper(): f for f in folder.glob("*.wav")}
            missing = expected.keys() - samples.keys()
            if missing:
                raise ValueError(f"{bank_name} did not decode {sorted(missing)}")
            for name, path in sorted(expected.items()):
                (staging / path).parent.mkdir(parents=True, exist_ok=True)
                encoded.append((samples[name], staging / path))
            print(f"{bank_name}: {len(expected)} voice clips", flush=True)

        def encode(job):
            wav, ogg = job
            subprocess.run([args.ffmpeg, "-nostdin", "-v", "error", "-xerror", "-i", str(wav),
                            "-map_metadata", "-1", "-c:a", "libvorbis", "-q:a", "4", str(ogg)], check=True)

        with ThreadPoolExecutor(max_workers=4) as pool:
            list(pool.map(encode, encoded))
        envelopes = staging / "voice_envelopes.json"
        envelopes.write_text(json.dumps(lips, sort_keys=True, separators=(",", ":")), encoding="utf-8")
        for path in [p for _, p in encoded] + [envelopes]:
            target = dest / path.relative_to(staging)
            target.parent.mkdir(parents=True, exist_ok=True)
            path.replace(target)
        print(f"Imported {len(encoded)} English clips and {len(lips)} mouth envelopes to {dest}")


if __name__ == "__main__":
    main()
