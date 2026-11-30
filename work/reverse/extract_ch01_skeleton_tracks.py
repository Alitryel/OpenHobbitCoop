"""Export the recovered CH01 joint streams for a Godot Skeleton3D runtime.

The original animation decoder returns one decompressed stream per skeleton
joint.  This exporter keeps the source hierarchy and local bind translations,
then writes normalized local rotations for every frame.  Root motion remains
in CH01_ROOT_TRACKS.json because stream 0 is also used to move the actor in the
cinematic world.  Translation mode 3 is retained for the few joints that have
real per-frame translation; the older delta/copy modes are treated as bind
translations until their platform-specific semantics are fully documented.
"""

from __future__ import annotations

import ast
import json
import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PARSER = ROOT / "work" / "reverse" / "hobbit_animations"
sys.path.insert(0, str(PARSER))

from decoding import (  # type: ignore
    AnimationDecoder,
    decompress_animation,
    split_data_into_sections_and_parse,
)


def clean_name(value: str) -> str:
    try:
        raw = ast.literal_eval(value)
        if isinstance(raw, bytes):
            return raw.split(b"\x00", 1)[0].decode("ascii", "replace")
    except (ValueError, SyntaxError):
        pass
    return str(value)


def normalize_quaternion(values: tuple[float, float, float, float]) -> list[float]:
    length = sum(value * value for value in values) ** 0.5
    if length < 1e-6:
        return [0.0, 0.0, 0.0, 1.0]
    return [round(value / length, 7) for value in values]


def skip_scale(output: bytearray, position: int, mode: int, frame_count: int) -> int:
    if mode == 1:
        return position + 12
    if mode in (2, 3):
        return position + 12 * frame_count
    return position


def decode_rotations(output: bytearray, position: int, mode: int, frame_count: int) -> tuple[list[list[float]], int]:
    if mode == 0:
        return [[0.0, 0.0, 0.0, 1.0] for _ in range(frame_count)], position
    if mode == 1:
        value = normalize_quaternion(struct.unpack_from("<4f", output, position))
        return [value[:] for _ in range(frame_count)], position + 16
    if mode in (2, 4, 5, 6):
        values: list[list[float]] = []
        for frame in range(frame_count):
            packed = tuple(
                struct.unpack_from("<H", output, position + component * 2 + frame * 8)[0]
                for component in range(4)
            )
            values.append(normalize_quaternion(tuple(value / 32767.5 - 1.0 for value in packed)))
        return values, position + 8 * frame_count
    if mode == 3:
        values = [
            normalize_quaternion(struct.unpack_from("<4f", output, position + frame * 16))
            for frame in range(frame_count)
        ]
        return values, position + 16 * frame_count
    raise ValueError(f"unsupported rotation mode {mode}")


def decode_dynamic_translations(
    output: bytearray,
    position: int,
    mode: int,
    frame_count: int,
    bind_translation: list[float],
) -> tuple[list[list[float]], int]:
    # Mode 3 is the only translation mode whose output is a complete vector
    # per frame in the current community decoder.  Preserve the other modes as
    # the bind pose instead of inventing a second interpretation of the delta.
    if mode == 3:
        values = [
            [round(value / 100.0, 7) for value in struct.unpack_from("<3f", output, position + frame * 12)]
            for frame in range(frame_count)
        ]
        return values, position + 12 * frame_count
    if mode in (1, 2):
        return [bind_translation[:] for _ in range(frame_count)], position + 12
    return [bind_translation[:] for _ in range(frame_count)], position


def decode_block(path: Path, block_index: int, num_joints: int, bind_translations: list[list[float]]) -> tuple[list[list[list[float]]], list[list[list[float]]], int]:
    sections = split_data_into_sections_and_parse(path.read_bytes())
    compressed_offset, uncompressed_size, _ = sections["parsed"]["blocks"][block_index]
    raw = sections["raw"]["compressed_anim"][compressed_offset:]
    metadata = decompress_animation(raw, uncompressed_size)
    decoded = AnimationDecoder().decode_animation(raw, uncompressed_size, sections, strict=True)
    output = decoded["output_buffer"]
    frame_count = int(metadata["num_frames"])
    rotations: list[list[list[float]]] = [[] for _ in range(num_joints)]
    translations: list[list[list[float]]] = [[] for _ in range(num_joints)]
    for stream_index in range(num_joints):
        header = struct.unpack_from("<I", output, stream_index * 4)[0]
        position = header & 0x03FFFFFF
        position = skip_scale(output, position, metadata["scale_indices"][stream_index], frame_count)
        joint_rotations, position = decode_rotations(
            output,
            position,
            metadata["rotation_indices"][stream_index],
            frame_count,
        )
        joint_translations, _ = decode_dynamic_translations(
            output,
            position,
            metadata["translation_indices"][stream_index],
            frame_count,
            bind_translations[stream_index],
        )
        rotations[stream_index].extend(joint_rotations)
        translations[stream_index].extend(joint_translations)
    return rotations, translations, frame_count


def extract_clip(path: Path, wanted_name: str) -> dict:
    sections = split_data_into_sections_and_parse(path.read_bytes())
    joints = sections["parsed"]["joints"]
    bind_translations = [
        [round(value / 100.0, 7) for value in struct.unpack_from("<3f", bytes(raw_joint), 40)]
        for raw_joint in sections["raw"]["joints"]
    ]
    for animation in sections["parsed"]["anims"]:
        name, _, frame_field, _, rest = animation
        if clean_name(name).casefold() != wanted_name.casefold():
            continue
        frame_count = int(frame_field[0])
        _, num_joints, _, num_blocks, start_block, _ = rest
        # Stream 0..num_joints-1 are the skeleton joints.  The extra stream in
        # these files is a prop/attachment stream and is deliberately ignored.
        rotations: list[list[list[float]]] = [[] for _ in range(num_joints)]
        translations: list[list[list[float]]] = [[] for _ in range(num_joints)]
        for block_index in range(start_block, start_block + num_blocks):
            block_rotations, block_translations, _ = decode_block(
                path, block_index, num_joints, bind_translations
            )
            # Intermediate PC blocks contain 32 new samples plus the first
            # sample of the following block for interpolation.
            end = -1 if block_index + 1 < start_block + num_blocks else None
            for joint_index in range(num_joints):
                rotations[joint_index].extend(block_rotations[joint_index][:end])
                translations[joint_index].extend(block_translations[joint_index][:end])
        if len(rotations[0]) != frame_count:
            raise ValueError(f"{path.name}: overlapping blocks disagree with declared frame count")
        tracks = []
        for joint_index, joint in enumerate(joints[:num_joints]):
            tracks.append(
                {
                    "name": clean_name(joint[3]),
                    "parent": -1 if int(joint[1]) == 65535 else int(joint[1]),
                    "bind_translation": bind_translations[joint_index],
                    "rotations": rotations[joint_index][:frame_count],
                    "translations": translations[joint_index][:frame_count],
                }
            )
        return {
            "source_file": path.relative_to(ROOT).as_posix(),
            "name": clean_name(name),
            "frames": frame_count,
            "num_joints": num_joints,
            "duration_hint": frame_count / 30.0,
            "tracks": tracks,
        }
    raise ValueError(f"Animation {wanted_name!r} was not found in {path}")


def main() -> None:
    sources = {
        "intro_gandalf": (
            ROOT / "work/HMCT/The Hobbit(TM)/PC/Ch01_Hob/LEVELS/CH01_HOBBITON/CHAR_GANDALF_BIND.ANIM",
            "ch1cin1_gandalf_Intro",
        ),
        "intro_bilbo": (
            ROOT / "work/HMCT/The Hobbit(TM)/PC/Ch01_Hob/LEVELS/CH01_HOBBITON/BILBO.ANIM",
            "ch1cin1_bilbo_Intro",
        ),
        "stick_gandalf": (
            ROOT / "work/HMCT/The Hobbit(TM)/PC/Ch01_Hob/COMMON/CHARACTERS/GANDALFANIMS.CHARANIM",
            "IdleConversation",
        ),
    }
    clips = {key: extract_clip(path, name) for key, (path, name) in sources.items()}
    output = {
        "format": "The Hobbit v2001 Skeleton3D bridge",
        "source": "community hobbit_animations decoder over HMCT legacy binary assets",
        "notes": [
            "stream 0..num_joints-1 map to the source joint hierarchy",
            "root world translation remains in CH01_ROOT_TRACKS.json",
            "translation modes 1/2 use bind translations; mode 3 is frame sampled",
        ],
        "clips": clips,
    }
    target = ROOT / "GodotPrototype/legacy_import/CH01_SKELETON_TRACKS.json"
    target.write_text(json.dumps(output, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    for key, clip in clips.items():
        print(key, "frames", clip["frames"], "joints", clip["num_joints"])
    print("WROTE", target, target.stat().st_size)


if __name__ == "__main__":
    main()
