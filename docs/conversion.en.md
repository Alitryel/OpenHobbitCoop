# Importing models and levels from the PC game

[Русский](conversion.md) · **English**

## Balin, Kili, and Fili

The command below reconstructs three textured, rigged, and animated models as GLB files. You will need Windows, Python 3.10 or later, Pillow, the unpacked `Common` and `Levels` directories from your own copy of the game, and the two external tools listed below.

HMCT provides the mesh and texture conversion tools. The hobbit_animations decoder reads animation blocks. Install both separately using the tested revisions below. If your copy stores its data in DFS archives, use HMCT to unpack them into a separate working directory first. [HMCT, 239b336](https://github.com/09beckerboy/HMCT/tree/239b3361cb6b1251f554e40e04c0ef9f1aa0a26d) · [hobbit_animations, 0e36e29](https://github.com/bt2901/hobbit_animations/tree/0e36e293d3bc29fce5b9efbbb8fd5e7b6db033a5)

```powershell
python -m pip install Pillow
git clone https://github.com/09beckerboy/HMCT external/HMCT
git -C external/HMCT checkout 239b3361cb6b1251f554e40e04c0ef9f1aa0a26d
git clone https://github.com/bt2901/hobbit_animations external/hobbit_animations
git -C external/hobbit_animations checkout 0e36e293d3bc29fce5b9efbbb8fd5e7b6db033a5

python tools/import_dwarves.py --game "D:/Games/Hobbit-unpacked" --hmct-tools external/HMCT/tools --decoder external/hobbit_animations --output GodotPrototype
```

Each dwarf has 35 bones. Balin’s restored model includes 27 animation clips, including `SwingAxe`. Kili and Fili each have four base clips for talking, standing, walking, and running. Their in-game controllers supply additional movements. When the first public source tree was tested, all three generated GLBs matched the port’s local models byte for byte.

### Preview the three dwarves after import

A standalone Godot project displays the original models and plays the animation clips from their GLBs. It needs only the three model files and Godot 4.7.2. Run these commands from the repository root.

```powershell
python tools/import_dwarves.py --game "D:/Games/Hobbit-unpacked" --hmct-tools external/HMCT/tools --decoder external/hobbit_animations --output tools/dwarf_viewer/models
godot --headless --path tools/dwarf_viewer --import
godot --path tools/dwarf_viewer
```

Use the list below each character to select an animation. Try `Walk` on all three for a side-by-side comparison, then select `SwingAxe` for Balin. Hold the left mouse button and drag to turn a model. Generated models stay in `tools/dwarf_viewer/models/` on your machine.

### Balin’s attacks and stealth animations

After importing Balin and the combat dwarf from the prologue, build the local library of five movements. The input GLBs are `ch01_actors/party_balin.glb` and `campaign/ch00/actors/wardwarf_bind.glb` in the Godot project. The PowerShell command passes an absolute path to the script.

```powershell
$moveBaker = (Resolve-Path work/reverse/bake_balin_moves.gd).Path
godot --headless --path GodotPrototype --import
godot --headless --path GodotPrototype --script $moveBaker
python work/reverse/brother_outfits.py GodotPrototype
```

The Godot script saves the animation library to `party_arms/balin_moves.res`. The Python script generates alternate outfit colors for Kili and Fili using their original UV layouts.

## Chapter converters

`work/reverse/` contains the tools used to convert geometry, materials, PC animations, and object placement for the first chapters. The older tools resolve their inputs relative to the project root. To use their original directory layout, place **copies or links** to `Common/` and `Levels/` in your checkout, with HMCT at `work/HMCT/` and the decoder at `work/reverse/hobbit_animations/`. The tools read local data and write their output under `GodotPrototype/` and `work/`.

| Area | Starting point |
| --- | --- |
| Prologue | `work/reverse/ch00_export.py`, `ch00_melee.py` |
| Hobbiton | `work/reverse/ch01_world_export.py`, `ch01_actors_export.py` |
| Roast Mutton | `work/reverse/ch02_export.py`, `ch02_terrain_export.py` |
| Troll-hole | `work/reverse/ch02a_export.py` |
| Over Hill and Under Hill | `work/reverse/ch04_export.py` |

The development team ran these scripts in stages. A single command to rebuild the entire ported campaign from a clean retail installation is still in development. For the supported ways to run the editor or build from an existing local pack, see the [local build guide](../BUILDING.en.md).
