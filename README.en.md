# OpenHobbitCoop

[Русский](README.md) · **English**

A fan-made co-op port of **The Hobbit** (PC, 2003) built with **Godot 4.7.2**. Up to four players travel together as Bilbo, Balin, Kili and Fili. The port brings across the original level geometry, character animations and scripted scenes. Shared quests, combat, saves and host migration are implemented in Godot.

**Five of the original twelve chapters are playable — 5/12 (41.7%).** A chapter counts when it has a Godot implementation and can be selected in the lobby. The prologue counts as one chapter. The table below describes the playtests separately, including what the host and guest actually did. [Chapter list and original PC directories](docs/chapters.json)

## Play the Windows prototype

Download **Hobbiton-Coop-Shire.exe** for the campaign or **Hobbiton-Coop-Debug.exe** to switch characters from the inventory. Run either EXE directly on 64-bit Windows. Before the first movie, choose Russian or English voices and independently select Russian, English or no subtitles. Menus and the journal are in Russian. You can change languages from Settings, the Esc pause menu or directly with F10 during dialogue. Each co-op player has their own settings. [Download the Windows builds](https://github.com/Alitryel/OpenHobbitCoop/releases/latest)

For solo play, choose **Новая игра** (New Game). For co-op, open **Совместная игра** (Co-op). The host chooses **Создать лобби** (Host a lobby), picks a chapter or save, and starts with **Начать путешествие** (Start the journey). Guests choose **Подключиться** (Join) and enter the host's address. The default port is **UDP 40100**.

## Playable chapters

| Chapter | What's in the port | What we checked in game |
| --- | --- | --- |
| Dream World | The battle at the gate, the ladder, Bolg and Bilbo waking up | Regaining control after cutscenes, attacks and the transition to Bag End |
| An Unexpected Party | Bag End, Hobbiton, the walking stick, the mill, village errands and the meeting at the Green Dragon | The shared journal, one player accepting a quest and another turning it in, chapter results and the merchant |
| Roast Mutton | Kili's errand, the sluice gates, the trolls' campfire and the stolen purse | A party of three got caught, returned to the start of the stealth section and stole the purse together on their next attempt |
| Troll-hole | Glóin, Lianna, the crystals, the door and the discovery of Sting | The host and guest completed all four quests and received matching journal entries |
| Over Hill and Under Hill | Bridge mechanisms, wolves, the cave troll and the meeting with Gandalf | Twenty quests checked. In a separate co-op run, the guest crossed the bridge and lured the troll into three pillars. The host picked up the key and the guest opened the door. |

Seven chapters remain, from *Riddles in the Dark* through the Battle of Five Armies. Work on the first five continues, especially comparing movement against the original. Reports are particularly welcome for a character standing in the wrong spot during a cutscene, damage landing early or late, or the host and guest seeing different results.

## What co-op adds

- **One party and one shared adventure.** The host selects a chapter or save in the lobby. Players can join in progress. When the host leaves, another player takes over and the party can continue.
- **Four playable characters.** Bilbo carries his walking stick and Sting, which glows near orcs. Balin can chain three axe strikes, Fili fights with an axe, and Kili carries a shortbow. In Debug, press **I** to open the inventory and take an unoccupied role. For Kili, **3** equips the bow, **F** toggles aiming, the left mouse button fires, and the right mouse button locks on to a target. Older saves map the gardener's slot to Kili and the miller's to Fili.
- **More to do in Hobbiton.** Pass the mailbag to another player, compete at stone skipping, play golf or take part in a pony race. Back at Bag End, visit the family portraits, inspect a letter or turn the pages of a book.
- **Clothing and display.** Outfits and hats appear in the inventory preview and during in-game scenes. Press **F11** to toggle fullscreen.

## Build from source

The repository contains the port's source code, shaders, conversion tools and tests. Models, textures, music, voices and level data for a source build come from local files.

| What you have | Where to start |
| --- | --- |
| A prepared directory of port assets | Copy the assets listed in the manifest, import the project in Godot and run the main scene. [Build instructions](BUILDING.en.md) |
| A compatible co-op EXE or PCK | Combine its assets with the code from your branch to build a local pack. [Building from a pack](BUILDING.en.md) |
| The original PC game | Extract the three dwarf models, open them in the standalone Godot viewer, choose animations and rotate each model. The pipeline for rebuilding all five chapters directly from a retail installation is still in development. [Importing models and levels](docs/conversion.en.md) |

## Contribute

A first contribution can cover a single scene. For an animation fix, load a save that reproduces the problem and record the same camera angle before and after the change. For a new chapter, a good first milestone is a playable route from the entrance through the first quest. [How to send a pull request](CONTRIBUTING.en.md) · [Guide for AI coding agents](AGENTS.en.md)

OpenBFME inspired the way we document engine progress, the data needed to run the project and the results of playtests. OpenHobbitCoop is an independent project. [OpenBFME for Godot](https://github.com/Open-BFME/openbfme-godot)

The port's source code is available under the MIT license. The original game's names and assets belong to their respective owners. [License](LICENSE)
