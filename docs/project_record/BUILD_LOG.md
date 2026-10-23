# Build log

Written October 23, 2026, from file dates on this PC and from the work that produced the game. Times are local.

The playable game is **Slopboxers Syndicate**, a Godot 4.7 2D fighter. One scene file exists. Menus, stages, and the match are created in code. Fighter pictures and move lists are data files written by Python tools.

## When it happened

**Friday, October 17, 2026, 11:09 PM.** The project folder exists. Within the hour: the first Byte Brawler idle drawings, the neon fighter-select picture, `updated-character_roster_blueprint.md`, and `3d_arena_fighter_brief.md`. Sprite-pack zips for Iron Bastion, Commodious Spells, Sauce Boss, and Silent Verse land before midnight.

The first plan was a **3D arena fighter in Blender**, driven from Cursor. That plan is the 3D brief. It was dropped the next morning.

**Saturday, October 18, about 2:13 AM.** The game request: one original fighter, using other games only as feel (arena-brawler structure, hit impact, speed, street stages). `GAME_DESIGN_BIBLE.md` is created at 2:19 AM. Around 3:13 AM the blocky 3D meshes are rejected and the project switches to **2D sprites on a painted stage**. The bible’s top banner records that switch. The roster blueprint stays the source for names, moves, stats, and combo routes.

**October 18, 3:17–3:33 AM.** The Godot game appears.

- `tools/import_packs.py` turns the extracted sprite packs into game files.
- `game/project.godot` is the Godot project.
- `game/scripts/sim/fighter.gd`, `match_sim.gd`, and `cpu_brain.gd` are the fight.
- `game/scenes/main.tscn` and `fight_scene.gd` are the screen you play.

CPU opponents are in that first playable build. They were rewritten many times after. The latest `cpu_brain.gd` edit in this log is October 23, 5:46 AM.

**October 18, morning.** Feet locked to one floor line, hits that connect, hold-back to block, air attacks, sprint, a USB pad, and an Android export. Python’s image tools (Pillow and NumPy) live in `tools/.venv` from 4:06 AM. The Android JDK and SDK show up around 12:22 PM. Pink-background cleanup is that afternoon.

**October 19, about 1:19–6:40 AM.** Animation rules, frame budgets, voices, and one written brief per fighter so another drawing pass can follow the same canvas. `docs/ANIMATION_BIBLE.md` and `docs/sprite_briefs/` come out of that. Sprite Studio, a local page for dropping cels and pushing them into the game, starts around 4:05 AM (`tools/sprite_studio/`). The phone note for opening that page on the same Wi-Fi is 10:42 AM.

**October 19, 11:15 PM.** ill Mask, including the Fire form.

**October 20.** Slipnote (a stick-figure fighter built as its own poses). In the evening, **Forge**: make a fighter from inside the game. The factory binds to this PC only. The game asks it for a finished character and never sees the account key.

**October 21, 3:12 PM.** The four stages: Civic Plaza, Campus Court, Waffle House, Syndicate Warehouse. Photos under `game/assets/stages/` are references. The picture in a match is painted by `stage.gd`. That evening, online play: a link two people can join (`tools/netplay/`).

**October 22.** Sprite Studio save folders for the roster. Outside drawing scripts (crop tools, a separate HTML menu experiment) land in the folder. They are not the fight.

**October 23, after midnight.** A meter-combo check, a training dummy that copies how you play (`style_ghost.gd`, about 4:47 AM), and a platform-party mode that was added and then removed the same morning. Git is initialized at 5:42 AM. As of this log, `main` has **no commits**. The tree is still untracked.

`README.md` was last edited October 19 and still says online play, extra stages, Mudjaw, and real audio are missing. Those pieces are in the tree now. Trust this log and the files it names when the README disagrees.

## What was used

| Piece | Role |
|---|---|
| Cursor | Where the game was written, starting October 18. |
| Godot 4.7.2 stable | The engine. Windows build. Features in `project.godot`: 4.7, Forward Plus, GL Compatibility. |
| GDScript | All gameplay and all drawing. |
| Python | Importers, cel generators, Sprite Studio, Forge, the online relay. |
| Pillow and NumPy | Cut, scale, ground, and measure sprites. |
| The roster blueprint | Character names, moves, four stats (STR / SPD / DEF / TECH), combo routes. |
| Seven sprite packs in `Characters/Extracted` | Byte Brawler, Iron Bastion, Sauce Boss, Nocturne, Silent Verse, Tidal Captain, Commodious Spells. Godot does not load this folder. The importer copies finished art into `game/`. |
| Later drawing passes | The rest of the roster, air attacks, jumps, hits, grabs. Briefs in `docs/sprite_briefs/`. |
| Sprite Studio | Local page, port **8765**. Push writes `game/assets/fighters` and `game/data/fighters`. |
| Forge | Local factory, port **8766**. Plans a character, draws cels, seals a kit. Combat numbers stay in the game’s own tables. |
| Kenney particles | A third-party effect pack under `game/assets/vfx/kenney_particles/`. |
| Blender | The October 17 plan only. No shipped 3D fighters. |

Feel targets named in `GAME_DESIGN_BIBLE.md` were for pace and structure. No code, models, textures, music, or levels were taken from those games.

Account keys and this PC’s install paths are in `docs/private/KEEP_FOR_ME.md`.

## How a match is assembled

```
keyboard, pad, or touch
  → game/scripts/sim/inp.gd          one integer per player, one bit per button
  → game/scripts/fight_scene.gd      human, CPU, or the online pair
  → game/scripts/sim/match_sim.gd    one step per 1/60 second
  → game/scripts/sim/fighter.gd      states, motions, the move that started
  → game/data/fighters/<id>.json     clips, commands, timing
  → game/scripts/sim/fighter_def.gd  loads that JSON and applies the shared damage table
  → game/scripts/view/fighter_view.gd  draws the PNG
  → game/scripts/view/stage.gd       paints the arena behind them
  → HUD, hit sparks, voices, music
```

There is one Godot scene: `game/scenes/main.tscn`. It only attaches `main.gd`. Every other screen is created in code and added as a child.

`main.gd` boots input, sound, Sprite Studio’s watcher, Forge, and online play, then shows the brand intro and the title. Title choices are Arcade, Versus, Training, Online, Move List, Settings, and Quit. After both fighters lock, the stage select appears, then `FightScene`.

## What each important file builds

### The fight (logic)

| File | What it builds |
|---|---|
| `game/scripts/sim/match_sim.gd` | The round. 60 steps a second. Intro, fight, KO, first to 2. Walls at ±1500 for every stage. Hit clashes, projectiles, pushes. Comment in the file: everything the picture needs comes out as events. |
| `game/scripts/sim/fighter.gd` | One fighter. Position is stored in hundredths of a pixel. Floor is y = 0, up is positive. States: stand, jump, dash, run, attack, hit, block, wake, KO, and the rest. Motions such as quarter-circle forward are read here. |
| `game/scripts/sim/inp.gd` | The only input the sim understands. Thirteen bits: up, down, left, right, Light, Medium, Heavy, Kick, Dash, Parry, Style (Y), Charge, Backdash. Keyboard defaults are in this file. |
| `game/scripts/sim/input_buffer.gd` | The last 96 frames, so a motion can finish a few frames before the button. |
| `game/scripts/input_hub.gd` | Pads, the remap prompt, and the phone stick. It still only feeds `inp.gd`. |
| `game/scripts/sim/fighter_def.gd` | Reads `game/data/fighters/<id>.json`. Shared damage, hitstun, and chain rank live in `NORMAL_PROPS` in this file, so a JSON edit does not silently change how hard a jab hits. |
| `game/scripts/sim/class_kit.gd` | Scales health, speed, grab range, and similar by play style: Rushdown, Rekka, Mixup, Counter, Zoner, Trapper, Grappler, Juggernaut, Sentinel, Pressure, Copy, Predictive, Install. |
| `game/scripts/sim/cpu_brain.gd` | The CPU. It outputs the same button mask a person would. It blocks, anti-airs, pokes, and changes plan by class. It does not call moves by name from outside the parser. |
| `game/scripts/sim/style_ghost.gd` | Training memory. Bins what you did by distance and both fighters’ states. Saves under the game’s user folder as `user://style/<character>.json`. Online matches are not recorded. |
| `game/scripts/fight_scene.gd` | Puts the sim, the stage, both fighters, the camera, the HUD, and effects on screen. Camera frames the midpoint and zooms with distance. |
| `game/scripts/net_play.gd` | Delay-based 1v1, 3 frames of delay, port 7777 on a LAN. Both sides run the same `step`. This is delay, not rollback. Rollback was the long-term plan in the bible and is not what shipped. |
| `game/tests/*.gd` | Headless checks: soak, features, every move, every command, combo routes. |

The logic came from the design bible’s combat section (fixed 60 Hz tick, input buffer, hits bound to the cel that connects) and from the roster blueprint’s commands (`236`, `214`, `623`, `22`, `66`, supers). The first night’s code made that a side-view fighter: hold back to block, chains, parry, meter, chase. Later sessions added Exchange, Surge, crash grab, reflect, the class kits, and the style-learning dummy. Each of those lives in `fighter.gd` and `match_sim.gd`, with the button added in `inp.gd` when it needed a new bit.

### The stages (maps)

Stages are **not maps, tile sets, or scene files**. Each arena is a list of colors plus a set of paint functions.

| File | What it builds |
|---|---|
| `game/scripts/sim/stage_catalog.gd` | The list. Four rows: `civic_plaza`, `campus_court`, `waffle_night`, `warehouse`. Each row has the name, a short tag, ambient / key / rim colors, and whether it is night. Those colors light the fighters. |
| `game/scripts/view/stage.gd` | The picture. `configure()` picks `_build_civic`, `_build_campus`, `_build_waffle`, or `_build_warehouse`. Each builder stacks layers (sky, buildings, crowd, floor, foreground). Layers parallax when the camera moves. The floor is a painted gradient and perspective lines. Warehouse adds neon beams. A hit calls `punch()` and the crowd jumps. |
| `game/scripts/stage_select_screen.gd` | One small live preview per stage. It reads the catalog, so a new catalog row shows up here on its own. |
| `game/assets/stages/` | Reference photos for Civic Plaza, Campus Court, and Waffle House. Warehouse has no photo. The game does not draw these files. |

How the four looks came about: the bible asked for street stages (crowd, neon, weather). On October 21 they were painted as four places instead of one warehouse. Civic Plaza is the default: day, open court. Campus Court is golden hour and a glass lobby. Waffle House is rain on a neon lot. Syndicate Warehouse is the night club with ropes and light beams.

The fight floor is the same width on every stage (`STAGE_HALF` in `match_sim.gd`). A new stage changes the painting and the light colors. It does not change the walls unless that constant changes too.

### The roster (pictures and data)

| File or folder | What it builds |
|---|---|
| `updated-character_roster_blueprint.md` | The cast, the four stats, the move names, the combo routes. |
| `docs/ANIMATION_BIBLE.md` | How many drawings a quick move gets versus a long one, and the rule that the game does not rotate a PNG to fake a tumble. |
| `docs/sprite_briefs/` | One brief per fighter for a drawing pass. 22 selectable fighters, 23 briefs, because ill Mask has a Fire form. |
| `Characters/Extracted/` | Source packs for the original seven. |
| `tools/import_packs.py` | Grounds every cel to one floor, pins the horizontal anchor so the body does not slide, scales standing height to 320 px, fills missing clips, measures hit boxes from the opaque pixels, writes `game/data/fighters/<id>.json` and `game/assets/fighters/<id>/`. |
| `tools/build_missing_roster.py` | JSON and a portrait for roster slots that had no pack. |
| `tools/generate_move_cels.py` | More unique cels per button, then remeasures boxes. |
| `tools/generate_jump_arcs.py` | Forward and back jumps, including the flip. The flip is in the PNG. |
| `tools/generate_hit_tumble.py` | Hit, daze, and tumble poses, drawn, not spun. |
| `tools/generate_grabbed.py` | The “held in a grab” pose. |
| `tools/generate_voices.py` | The voice bank: pitch, grit, lines. |
| `tools/build_slipnote.py`, `install_ill_mask.py`, `apply_commodious_chatgpt.py` | One-character installs. |
| `tools/sprite_studio/` | The cel editor. `server.py` is the page. `engine.py` edits and pushes. `catalog.py` merges the bible, the JSON, and the briefs. |
| `tools/forge/` | The in-game character factory. `worker.py` runs one job. `director.py` plans. `pack.py` seals the kit. |
| `game/data/roster.json` | The select-screen index. 28 names as of this log. |
| `game/data/fighters/*.json` | One file per installed fighter. 25 files as of this log. Pencil man, Wally, and pOO are roster rows whose fighter file is not in that folder yet. |
| `game/assets/fighters/` | The PNGs. 512×512, feet at pixel (256, 430). |
| `game/shaders/fighter.gdshader` | Palette swaps and the stage light on the sprite. |

Hit boxes started as measurements. `import_packs.py` stores, per cel, the full opaque shape, the body near the feet, the limb in front, and the pixels above the head. At runtime `fighter_def.gd` turns the front limb of the active cels into one rectangle. If that rectangle would start at the glove and miss the space between the fighters, the code uses a body-to-fist box instead. That comment is in `_hitbox_for`.

### Menus, sound, phone

| File | What it builds |
|---|---|
| `game/scripts/main.gd` | Boot, title flow, arcade ladder, the handoff into a fight. |
| `game/scripts/start_menu.gd` | The title items. |
| `game/scripts/select_screen.gd` | The roster grid. |
| `game/scripts/view/hud.gd` | Health, meter, timer, the round. |
| `game/scripts/view/sfx.gd` | Hits and UI blips synthesized in code, plus the music tracks in `game/assets/music/`. |
| `game/scripts/view/voice.gd` | Grunts and the occasional spoken line from `game/data/voice_bank.json`. |
| `game/scripts/view/audio_mix.gd` | Master / Music / Voices / FX. Saved in `user://audio.cfg`. Voices default off. |
| `game/scripts/view/ui_kit.gd`, `palettes.gd` | Shared menu look and alt colors. |
| `game/export_presets.cfg` | Windows exe, Android apk (`com.syndicate.arena`), and a web build. |
| `tools/netplay/serve.py` | One process for the join page, the web build, and the match relay. Port 8787. |
| `game/play.cfg` | Optional public http and relay addresses. Empty means the local play server. |

## Roster names in the index

Byte Brawler, Iron Bastion, Sauce Boss, Nocturne, Silent Verse, Tidal Captain, Commodious Spells, Mudjaw, Chrome Fang, Ampstorm, Gold Jackal, Redline, Pink Noir, Candy Crash, Bass Knuckle, Iron Empress, Razor Veil, Bass Riot, Algorithm, Inkwraith, ill Mask, ill Mask (Fire), Slipnote, Homie 6B04F8, Pencil man, Wally, pOO, Memo The Stick.

## What you would open to change one thing

| You want to change | Open this |
|---|---|
| How a stage looks | `stage_catalog.gd` for the name and the light, `stage.gd` for the painting. |
| How hard a normal hits | `fighter_def.gd`, the `NORMAL_PROPS` table. |
| A special’s motion or startup | `game/data/fighters/<id>.json`, then reload. |
| A new button | `inp.gd`, then the state in `fighter.gd`. |
| How the CPU plays | `cpu_brain.gd`. |
| A new screen | A new script created from `main.gd`. There is no second scene to copy. |
| A drawing | Sprite Studio, or replace the PNGs and remeasure with the importer. |
