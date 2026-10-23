# Guide

Use this when you want to run Slopboxers Syndicate, change it, or build the same kind of game again. The short version is [EASY_GUIDE.md](EASY_GUIDE.md). The file-by-file history is [BUILD_LOG.md](BUILD_LOG.md). Paths that only exist on this PC are in `docs/private/KEEP_FOR_ME.md`.

## 1. What you are opening

The Godot project is the `game` folder, not the folder that contains this file.

- Engine: Godot 4.7. Open `game/project.godot`, or press F5 once that folder is open.
- The only scene is `game/scenes/main.tscn`. It runs `game/scripts/main.gd`.
- Fight rules live in `game/scripts/sim/`.
- Pictures live in `game/scripts/view/`.
- Fighter numbers and clip names live in `game/data/fighters/`.
- Fighter PNGs live in `game/assets/fighters/`.

From a terminal, with Godot on your PATH:

```
godot --path game
```

A headless test:

```
godot --headless --path game --script res://tests/sim_test.gd
```

Other tests in `game/tests/`: `feature_test`, `move_audit`, `command_audit`, `combo_verify`. Combo check for one fighter:

```
godot --headless --path game --script res://tests/combo_verify.gd -- --only=byte_brawler
```

## 2. Play a match

Title → Versus, Arcade, or Training.

| Action | Player 1 | Player 2 | Pad (Xbox labels) |
|---|---|---|---|
| Move | WASD | Arrows | Stick or D-pad |
| Light / Medium / Heavy / Kick | J K L ; | Numpad 1 2 3 0 | X Y B A |
| Dash (hold to sprint) | U | Numpad 4 | RB |
| Parry | I | Numpad 5 | LB |
| Signature (Y) | O | Numpad 6 | Right trigger |
| Charge meter | P | Numpad 9 | Left trigger |

Hold back to block. Down-back also blocks lows and jump-ins. A connected normal can chain into the next button, or cancel into a special, within a short window. Parry during your own hitstun spends two bars for Surge, once a round. Light+Medium spends one bar for Exchange. Dash on a stunned opponent starts Chase.

Motions, numpad notation: `236` quarter-circle forward, `214` back, `623` dragon punch, `22` down down, `66` dash, `236236` super.

An unknown pad asks you to map the buttons. F8 remaps later. Binds save to `user://controls.cfg` (Godot’s user data folder, not the project folder).

Phone builds use a landscape stick. The overlay hides when a real pad is player 1. F9 forces it on desktop.

## 3. How the logic is wired

Every sixtieth of a second, `fight_scene.gd` asks for two input masks and calls `MatchSim.step`.

A mask is one integer. `inp.gd` defines the bits. The CPU in `cpu_brain.gd` returns a mask too, so a CPU special goes through the same motion reader as a human one.

`Fighter.step` updates state, then moves. `MatchSim` then checks whether an attack box overlaps a hurt box, steps projectiles, and separates the bodies.

Move timing (startup, active, recovery, command, clip name) is in the fighter JSON. Damage and hitstun for the shared normal slots are in `fighter_def.gd` (`NORMAL_PROPS`). Class multipliers are in `class_kit.gd`.

If you add a system move:

1. Add a bit in `inp.gd` if it needs a new button, and register the key and the pad button in `Inp.setup`.
2. Detect it in `fighter.gd` (the state machine around `Fighter.step` and `_try_start_move`).
3. If it hits, resolves a clash, or spawns a shot, do that in `match_sim.gd`.
4. Draw the result from the events `MatchSim` already emits, in `fight_scene.gd` and `game/scripts/view/`.
5. Add a headless check under `game/tests/` that feeds the button mask and asserts the state.

Do not put gameplay in a `_process` drawing script. The view reads the sim. The sim does not read the screen.

## 4. How a stage is made

A stage is two edits.

**The row** in `game/scripts/sim/stage_catalog.gd`:

- `id` — short, lowercase, used in code.
- `name` and `tag` — what the select card says.
- `ambient`, `key`, `rim` — colors that light the fighters. Values above 1.0 read as bright neon.
- `night` and `crowd` — flags the painters can branch on.

**The painting** in `game/scripts/view/stage.gd`:

1. Add a branch in `configure()` that calls a new `_build_<id>()`.
2. In that builder, add layers back to front: sky, far buildings, the place itself, crowd, floor, foreground.
3. Each layer is a node whose `_draw` paints rectangles, polygons, and lines. Store a parallax factor so far layers move less than the floor.
4. Give the floor its own paint function. The fight line is y = 0. The stage’s world uses +y down, which is the opposite of the sim. The view flips the fighter’s y when it draws.
5. Optionally drop a reference photo in `game/assets/stages/<id>/`. Nothing in the game samples it. It is there so the next painting pass can look at it.

The stage select builds one live preview per catalog id. You do not edit the select screen to list a new stage.

Walls are shared. `MatchSim.STAGE_HALF` is 1500. Fighters spawn at x = ±330. Changing a stage’s paint does not widen the floor.

Camera code is `_update_camera` in `fight_scene.gd`. It aims at the midpoint, zooms from how far apart they are, and then calls `stage.update_camera`.

## 5. How a fighter is made

Canvas for every cel: **512×512**, right-facing, feet at **(256, 430)**, standing height about **320 px**. The game flips the sprite when the fighter faces left. It does not rotate the sprite for jumps, hits, or tumbles. Those poses are separate PNGs.

Three ways a fighter gets into the game:

**A. A sprite pack (the original seven).**

1. Put the pack under `Characters/Extracted` in the shape the others use.
2. Add it to the `PACKS` list in `tools/import_packs.py`.
3. Run the project Python:

```
tools\.venv\Scripts\python.exe tools\import_packs.py --only <id>
```

That writes the JSON and the PNGs, grounds the feet, and measures boxes from the opaque pixels.

**B. Sprite Studio (drawings you already have).**

1. Run `Start Sprite Studio.bat` at the project root.
2. Open the local page (port 8765).
3. Drop cels on the clip slots. The briefs in `docs/sprite_briefs/` name every slot.
4. Push. The push writes `game/assets/fighters/<id>/` and `game/data/fighters/<id>.json`, and bumps `game/data/studio_live.json`.
5. A running game watches that stamp (`StudioBackend`) and reloads the fighter.

Set the studio password from inside the game before opening the page from a phone on the same Wi-Fi. The password is not stored in this guide.

**C. Forge (a new character from inside the match flow).**

The title can open the creator. Forge listens on 127.0.0.1 port 8766. The game polls a character job and drops the fighter into the roster when the job is playable. Combat numbers are sealed by the game’s tables. The drawing step is allowed to change frames, not damage.

A fighter file needs an id that matches the folder name, stats, the clip map, normals, specials (clip, command, startup, active, recovery, kind), and the style string. Look at `game/data/fighters/byte_brawler.json` as the shape, then look at `fighter_def.gd` for the slot names (`5L`, `5H`, `jL`, and the rest).

After new art, run a command audit so every printed motion actually starts:

```
godot --headless --path game --script res://tests/command_audit.gd
```

## 6. Sound

`game/scripts/view/sfx.gd` synthesizes hits and plays the OGG tracks in `game/assets/music/`. `voice.gd` plays files named by `game/data/voice_bank.json`. New voice files go in `game/assets/voice/`. The mix sliders save to `user://audio.cfg`.

## 7. Online

Title → Online.

- LAN uses ENet on port 7777 (`net_play.gd`). Inputs are sent a few frames ahead. If a packet is missing, the last mask repeats. Both players step the same sim.
- A link uses `tools/netplay/serve.py` on port 8787. That process serves the join page, an optional web export in `build/web`, and the relay.
- `game/play.cfg` can name a public http address and relay. Leave it empty to stay on the local server.
- Remote Play on the title is a stream hint (Parsec or Steam Remote Play). It is not the netcode.

This build is delay-based. The design bible’s rollback plan is the reason the sim is a pure function of the two masks. Rollback itself is not implemented.

## 8. Export

Presets are in `game/export_presets.cfg`.

- Windows: `build/syndicate.exe`
- Android: `build/syndicate.apk`, package display name Syndicate, landscape
- Web: the preset plus `tools/export_web.bat`

`build/` is gitignored. Exports are rebuilt, not stored as the source of truth.

## 9. Rebuild the same kind of project from empty

1. Write the roster on paper first: names, four stats, one archetype each, and the command list. That file outlived the 3D plan. In this project it is `updated-character_roster_blueprint.md`.
2. Install Godot 4.7 and make a project whose main scene is one node with one script.
3. Write the sim before the art: integer positions, one `step(inputs)` per tick, events out, no physics engine in the rules.
4. Lock a sprite canvas (size, feet pixel, height) and write the importer before drawing the tenth character. This project’s lock is 512, origin (256, 430), height 320.
5. Paint stages in code from a small catalog, and keep the collision floor separate from the painting.
6. Drive the CPU with the same input mask as a human.
7. Keep damage tables in code if the art pipeline rewrites JSON often. That is why `NORMAL_PROPS` exists.
8. Add a headless test for every rule you care about before you restyle the menus.

## 10. Files to leave out when you show this to someone

Listed in `docs/private/KEEP_FOR_ME.md`. Short version: do not send `tools/forge/secrets.env`, `tools/forge/config.local.json`, `docs/private/`, or a studio password.
