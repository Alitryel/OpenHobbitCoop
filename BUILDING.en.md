# Local build

[Русский](BUILDING.md) · **English**

This repository contains the GDScript source, Godot scenes, shaders, and asset preparation tools. Godot loads character models, voice recordings, fonts, textures, and level data from local files. Choose a build path based on the files you have.

| Local files | What you can do |
| --- | --- |
| The `Common` and `Levels` directories from the 2003 Russian PC release | Extract 185 Hobbiton textures, 10 interface images, font metrics and the font atlas, and the looping main menu movie. See the conversion steps below. |
| A compatible EXE or PCK exported from **this co-op port** | Run the code from your checkout using the export’s prepared assets. This works for script changes, menu testing, and gameplay checks. |
| A prepared `GodotPrototype` asset directory for the port | Edit the full project in Godot, reimport source assets, run it with F5, and export your own build. |

The project has been tested with **Godot 4.7.2 Standard**. Run the commands from the repository root with Python 3.10 or later. On Windows, the Godot executable on your PATH may be called `godot_console`.

## Convert assets from a local installation

The converter reads the installed game files in place and writes its output to `GodotPrototype/`. Install Pillow for texture conversion. For the menu movie, put an FFmpeg build with Bink decoding and libtheora encoding on your PATH.

```sh
python -m pip install Pillow
python tools/import_retail.py "/path/to/The Hobbit"
```

To run a single stage, pass `--only terrain`, `--only interface`, or `--only menu`. Use `--project /path/to/output` to choose another output directory and `--ffmpeg /path/to/ffmpeg` to select an FFmpeg executable. The converter reads Hobbiton terrain textures from `Levels/CH01_HOBBITON/*.XBMP`, interface assets from `Common/HUD` and `Common/UI`, and the movie from `Common/New_intro_final.bik`. It decodes the entire converted movie to verify it before replacing the local file. The texture list includes the color mode for each entry. [Hobbiton texture manifest](tools/shire_textures.json)

Four synthetic test cases exercise the bitmap decoder without a copy of the original game.

```sh
python -m unittest discover -s tests -p "test_*.py"
```

Running all the chapters available in the port also requires models, animations, maps, sound libraries, and event tables. A single procedure that reproduces every file from a clean PC installation is still in development. [Required asset paths](tools/asset_paths.txt) · [Individual converters](work/reverse/)

## English voice and subtitle assets

The release builds include both voice tracks. For source builds, import voice and subtitle assets separately. Each player's preferences are stored locally.

For the voices, you need original English PC dialogue banks (`DX_*.AUDIOPKG`), the HMCT Audiopkg Manager, .NET 8, and FFmpeg with libvorbis. Supply the directory containing the English banks or a DFS index containing those banks with its matching `.000` alongside it. The five playable chapters use `DX_CHDW_PC`, `DX_CH01_PC`, `DX_CH02_PC`, `DX_CH02A_PC`, `DX_CH04_PC` and one line from `DX_CH08_PC`. You can specify executable paths with `--dotnet` and `--ffmpeg`.

For subtitles, use a PC data directory that includes the English and Russian tables under `Common/SUBTITLES/ENG` and `Common/SUBTITLES/RUS`.

```sh
python tools/import_english_voices.py --english "/path/to/English/COMMON/AUDIO" --decoder "/path/to/HMCT/tools/Audiopkg Manager/audiopkg.dll" --project GodotPrototype
python tools/import_subtitles.py "/path/to/The Hobbit" --project GodotPrototype
```

The first command writes 404 audio clips and mouth-animation data for 14 lines to `GodotPrototype/localization/en/`. The second creates `GodotPrototype/localization/en_subtitles.json`. To transfer prepared assets to another machine, use the manifest-based import below.

After preparing the assets, check first launch and language persistence with `python tools/test_languages.py --godot godot`.

## Run your checkout with an existing build of the port

```sh
python tools/build_from_pack.py "/path/to/Hobbiton-Coop-Shire.exe" --godot godot
godot --main-pack build/local.pck
```

A matching `Hobbiton-Coop-Debug.exe` also works. If you have the original 2003 game, start with the converters above. The tool checks the required asset names before each build and stops at the first missing file. The resulting Godot PCK contains the GDScript, scenes, shaders, and settings **from your checkout**. Run the build command again after editing them. The imported binary assets from the EXE or PCK can be used to play the game. To reimport models or edit images, use the source assets.

To smoke-test the menu after building, run

```sh
godot --headless --main-pack build/local.pck --quit-after 120
```

## Open the editor and export from a prepared directory

```sh
python tools/prepare_assets.py --from-prepared "/path/to/prepared/GodotPrototype"
python tools/prepare_assets.py
godot --headless --path GodotPrototype --import
godot --editor --path GodotPrototype
```

The asset check reports how many source assets it found and lists the first missing paths. Copying begins once every source file is present. The tool copies only the files in the manifest and their local import settings. If you have files from multiple releases, use assets from the same revision as the code.

Install the standard Godot 4.7.2 export templates. Create the output directory and supply the absolute path for each EXE. The second preset enables character switching from the inventory for debugging.

```sh
godot --headless --path GodotPrototype --export-release "Hobbiton Windows" "/path/to/build/Hobbiton-Coop-Shire.exe"
godot --headless --path GodotPrototype --export-release "Hobbiton Windows Debug Wardrobe" "/path/to/build/Hobbiton-Coop-Debug.exe"
```

Keep generated EXE and PCK files, game assets, and the import cache in your local workspace. Submit changes to code and tools along with your own tests in a pull request.

For the original models of the three dwarves and their in-game animations, see the [asset conversion guide](docs/conversion.en.md).
