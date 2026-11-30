"""Convert Balin, Kili and Fili from unpacked PC data into local Godot assets."""
import argparse
import shutil
import sys
import tempfile
from pathlib import Path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--game", type=Path, required=True, help="Directory containing Common/ and Levels/")
    parser.add_argument("--hmct-tools", type=Path, required=True, help="HMCT tools directory")
    parser.add_argument("--decoder", type=Path, required=True, help="hobbit_animations checkout")
    parser.add_argument("--output", type=Path, required=True, help="Local Godot asset root")
    args = parser.parse_args()
    base = args.game.resolve()
    characters = base / "Common/CHARACTERS"
    npc = characters / "DWARFANIMS.CHARANIM"
    combat = characters / "DWARFPCANIMS.CHARANIM"
    level = base / "Levels/CH02A_TROLLHOLE"
    tools = args.hmct_tools.resolve()
    decoder = args.decoder.resolve()
    files = [npc, combat, tools / "rgeom2obj.exe", tools / "xbmpconverter.exe",
             decoder / "decoding.py", decoder / "bitstream.py"]
    meshes = {name: level / ("CHAR_" + name.upper() + "_BIND.NPCGEOM") for name in ("kili", "fili", "balin")}
    for path in [*files, *meshes.values()]:
        if not path.is_file():
            parser.error(f"Required file missing: {path}")

    sys.path.insert(0, str(decoder))
    sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "work/reverse"))
    import ch01_actors_export as native

    native.TOOLS = tools
    native.LEVEL = level
    native.COMMON = base / "Common"
    original_animation = native.animation

    def animated_pelvis(scene, bank, clip, bones, bind):
        original_animation(scene, bank, clip, bones, bind)
        name, frames, _, positions = native.read_clip(bank, clip)
        track = [[value * 100 * native.SCALE for value in point] for point in positions[0]]
        start, end = track[0], track[-1]
        keys = []
        for index, (x, y, z) in enumerate(track):
            fraction = index / (frames - 1) if frames > 1 and name in ("Walk", "Run") else 0
            keys.append([x - start[0] - (end[0] - start[0]) * fraction + bind[0][0], y,
                         z - start[2] - (end[2] - start[2]) * fraction + bind[0][2]])
        animation = scene.doc["animations"][-1]
        times = scene.acc([(i / 30.,) for i in range(frames)], "SCALAR", "f", True)
        animation["channels"].append({"sampler": len(animation["samplers"]), "target": {"node": 0, "path": "translation"}})
        animation["samplers"].append({"input": times, "output": scene.acc(keys, "VEC3", "f")})

    with tempfile.TemporaryDirectory(prefix="hobbit-actors-") as scratch:
        native.WORK = native.DEST = Path(scratch)
        prepared = []
        for name, mesh in meshes.items():
            dest = Path("campaign/ch02a_data/actors") / (mesh.stem.lower() + ".glb")
            clips = {(npc, clip) for clip in ("Conversation", "Run", "Walk", "StandIdle3")}
            if name == "balin":
                dest = Path("ch01_actors/party_balin.glb")
                native.animation = animated_pelvis
                names = {native.clean_name(row[0]) for row in native.sections(npc)["parsed"]["anims"]}
                clips = {(npc, clip) for clip in names - {"Headtrack", "Lipsync", "SwingAxe"}} | {(combat, "SwingAxe")}
            else:
                # Preserve the Godot resource name independently of source filename case.
                local_mesh = native.WORK / (mesh.stem.lower() + mesh.suffix)
                shutil.copyfile(mesh, local_mesh)
                mesh = local_mesh
            native.export_model(mesh, npc, clips)
            prepared.append((native.DEST / (mesh.stem.lower() + ".glb"), args.output / dest))
        for source, target in prepared:
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(source, target)
            print(f"{target} ({source.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
