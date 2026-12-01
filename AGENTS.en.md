# Working on OpenHobbitCoop

**English** · [Русский](AGENTS.md)

This project ports the 2003 PC campaign to Godot and adds co-op. Start by reproducing the action in the game. Find the code that decides its outcome, then check what happens for each player.

## Where to look

| Task | Entry points |
| --- | --- |
| Main menu and campaign selection | `campaign/front_end.tscn`, `campaign/campaign.gd` |
| Hobbiton story, accepting and turning in quests | `chapter.gd`, `ch01_quests.gd` |
| Story events in other chapters | The chapter script listed in `SCRIPTS` in `campaign/campaign.gd` |
| Joining a session, host migration, and world snapshots | `campaign/expedition_room.gd`, `campaign/party_continuity.gd`, `campaign/chapter_connection.gd` |
| Playable roles, skeletons, attacks, and weapons | `chapter_player.gd`, `chapter_melee.gd`, `chapter_ranged.gd`, `ch01_actor_motion.gd`, `party_arms/` |
| Wardrobe, saved outfits, and the inventory preview | `campaign/party_fitting.gd`, `campaign/interface/wardrobe.gd`, `campaign/interface/satchel.gd` |
| Geometry and animations from local PC game files | `work/reverse/`, `tools/import_dwarves.py`, [conversion guide](docs/conversion.en.md) |

Gameplay paths in this table are relative to `GodotPrototype/`. The conversion tools are relative to the repository root.

## Gameplay rules

- The client requests an action. The host decides whether to award an item, deal damage, or complete a quest. A duplicate request must grant the reward only once. A player joining mid-session must restore the same quest and world flags from the snapshot.
- Saves and network messages store role IDs. In older files, `dwarf` is Balin, `gardener` is Kili’s slot, and `miller` is Fili’s slot. Check the name shown in the UI, the bone that carries the weapon, and loading an older save as separate cases.
- Watch the character model in the game when you change an animation. At the moment damage registers, check the position of the blade’s edge or the arrow against the contact point. Repeat while moving, while crouched, and from the guest’s point of view. In cutscenes, show the outfit equipped by the character on screen.
- In the PR, explain how you tested. Playing a route with the keyboard, placing a character at test coordinates, inspecting a snapshot, and reading the script each establish different things. When comparing against the original game, identify the scene, item, or source animation track. Flag any detail you could not verify.
- For a new level, make the local import reproducible, register the mission in the campaign controller and lobby, connect the transitions, and verify that the level loads. Update the campaign coverage in the README once the new chapter meets the criteria in `tools/check_campaign.py`.

Start by [preparing the assets](BUILDING.en.md). For networking changes, run the [two-process co-op check](CONTRIBUTING.en.md). In your report, list the actions you tested and anything that still needs a manual check. Keep retail assets and personal user data out of Git.
