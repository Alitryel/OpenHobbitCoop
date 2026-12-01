# Contributing to OpenHobbitCoop

**English** · [Русский](CONTRIBUTING.md)

1. Describe the issue you observed or pick an existing issue to work on. For a gameplay bug, include the chapter, character, whether you were playing solo or in co-op, and the steps to reproduce it. For a quest, say who accepted it and who turned it in.
2. Fork the repository, clone your fork, and create a branch, for example with `git switch -c fix/guest-bridge`. Prepare your local game data using the [build instructions](BUILDING.en.md).
3. Make one change that can be tested from start to finish. For a new chapter, a good first PR is a short route that someone else can follow, from entering the area and taking an action to earning the reward and reloading the save. For an animation change, compare the poses just before contact, at contact, and just after, using the same camera angle.
4. Choose a test that exercises the change. For a shared door, item, or quest, run a host and a guest. Repeat with the players’ roles reversed. Check that both quest journals update, the party receives the reward once, and a player who joins later sees the same result.
5. Commit your source changes and push the branch to your fork with `git push -u origin fix/guest-bridge`. Open a pull request against `main` in `Alitryel/OpenHobbitCoop`. Include the commands you ran and what happened. If you changed how something moves on screen, attach a short clip.

## Running the checks

Run these commands from the repository root.

```sh
python tools/check_campaign.py --check
python tools/test_coop.py --godot godot --pack build/local.pck
```

The first command runs on a clean clone with Python installed. The second uses a local game pack and starts two independent processes on a local UDP port. The host works on the bridge mechanism. A guest joins the chapter in progress and crosses the repaired bridge. Together they get past the troll and open the door. Look for `CH04 NET host errors 0` and `CH04 NET guest errors 0` in the output. If you have already prepared assets in the Godot project, you can omit `--pack`.

When porting an asset, submit the converter, the relative path of the source file, and the steps to reproduce the conversion locally. Keep extracted game assets, built EXE or PCK files, personal saves, and debug dumps on your own machine. Credit the author and give the license for any original artwork, audio, or models you contribute. Code contributions use the [project license](LICENSE).
