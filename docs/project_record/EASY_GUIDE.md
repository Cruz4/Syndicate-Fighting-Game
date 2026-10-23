# Easy guide

Slopboxers Syndicate is the game in the `game` folder. Open that folder in Godot 4.7 and press F5.

Everything you see is drawn by scripts. There is one scene file. Stages are paintings. Fighters are pictures plus a JSON file. The rules run 60 times a second and do not use Godot’s physics.

## Play

- Versus, Arcade, or Training from the title.
- Player 1: WASD to move, J K L ; to attack, U dash, I parry, O signature, P charge.
- Hold back to block.
- Start rematches. Esc leaves. Tab opens the move list.

A controller works. If the game does not recognize it, it asks you to press each button. F8 opens that again.

## Change a stage

Stages today: Civic Plaza, Campus Court, Waffle House, Syndicate Warehouse.

1. Open `game/scripts/sim/stage_catalog.gd`.
2. Copy one block inside the list. Change `id`, `name`, `tag`, and the three colors.
3. Open `game/scripts/view/stage.gd`.
4. Copy a `_build_` function. Point `configure()` at it for your new id.
5. Run the game. The stage select picks up the new row by itself.

You are editing colors, rectangles, and crowd lines. You are not editing a map file. Photos in `game/assets/stages` are references for you. The game does not draw them.

The walls of the fight are the same on every stage. They live in `game/scripts/sim/match_sim.gd` as `STAGE_HALF`.

## Change a move

- How a special comes out (the motion, the startup): `game/data/fighters/<the fighter>.json`.
- How hard a normal punch hits: `game/scripts/sim/fighter_def.gd`, the table named `NORMAL_PROPS`.
- A brand new rule (a new button or a new state): `game/scripts/sim/inp.gd` for the button, `game/scripts/sim/fighter.gd` for when it happens, `game/scripts/sim/match_sim.gd` if it has to hit someone.

## Change a drawing

Run `Start Sprite Studio.bat`. Drop the new cels on the matching clip. Push.

Pictures are 512 by 512. The feet sit on pixel (256, 430). Draw the jump and the tumble. The game will not spin a standing picture to fake them.

The written pose list for each character is `docs/sprite_briefs/`.

## Change the CPU

`game/scripts/sim/cpu_brain.gd`. It presses buttons. It does not skip the move list.

In training, the dummy can copy what you did. That memory is `game/scripts/sim/style_ghost.gd`. It saves next to the game’s user data, not in this folder.

## Add a fighter the way the first seven were added

1. Put the sprite pack in `Characters/Extracted`.
2. Add the pack to `tools/import_packs.py`.
3. Run `tools\.venv\Scripts\python.exe tools\import_packs.py --only <id>`.

That makes the JSON, the PNGs, and the hit boxes.

## Check that you did not break a match

```
godot --headless --path game --script res://tests/feature_test.gd
```

## Where to read more

| Question | File |
|---|---|
| When was this made, and what file builds what? | [BUILD_LOG.md](BUILD_LOG.md) |
| The full steps, including online and a from-scratch rebuild | [GUIDE.md](GUIDE.md) |
| Something to post | [EXAMPLE_POST.md](EXAMPLE_POST.md) |
| This PC’s paths and the files you do not post | `docs/private/KEEP_FOR_ME.md` |
