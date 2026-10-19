# Syndicate Fighting Game (2D vertical slice)

Godot 4.7 project in `game/`. Fighters come from the sprite packs in `Characters/Extracted`.

## Run

- Open `game/` in Godot and press F5, or run:
  `<godot console exe> --path game` (path saved in `tools/godot_path.txt`).

## Controls

| Action | P1 keyboard | P2 keyboard | Pad (Xbox layout, remappable) |
|---|---|---|---|
| Move / jump / crouch | WASD | Arrow keys | D-pad or left stick |
| Light / Medium / Heavy / Kick | J / K / L / ; | Numpad 1 / 2 / 3 / 0 | X / Y / B / A |
| Dash (hold = sprint) | U | Numpad 4 | RB |
| Parry | I | Numpad 5 | LB |
| Y: signature move | O | Numpad 6 | Right trigger (or R3) |
| Blink | Back + K (medium) | Back + Numpad 2 | Back + Y |
| Charge the super meter | P | Numpad 9 | Left trigger (or L3) |
| Exchange (1 bar) | J+K | Numpad 1+2 | X+Y |
| Chase | Dash while they are in hitstun | same | RB |
| Surge break (2 bars, once / round) | I during hitstun | Numpad 5 | LB |
| Surge buff (1 bar) | P+I | Numpad 9+5 | LT+LB |
| High jump | S then W | Down then Up | Down then Up |

Plug in a USB / Bluetooth pad: Xbox / PlayStation / Switch layouts in Godot's database are **recognized** as P1 (second pad as P2). An unknown pad opens a **remap prompt** — press each action, tap **Use defaults** to keep Xbox binds, Skip, or Cancel. **F8** remaps anytime. Binds save to `user://controls.cfg`.

Phone / Android: landscape, on-screen stick + **A** (confirm) / **B** (back) / L / M / H / Dash / Parry / Y / Charge (hidden when a Bluetooth pad is P1). Character select: stick moves cursor, **A** locks, **B** undo, tap a tile twice to lock, **START** locks then starts the fight. **F9** toggles the overlay on desktop.

**Android APK:** For your phone, use **[GitHub Releases](https://github.com/Cruz4/Syndicate-Fighting-Game/releases)** — download `syndicate.apk` there (~500MB+). Do **not** use the repo file browser link for `build/syndicate.apk`; that is Git LFS and often saves a tiny invalid file, which Android rejects. See `build/INSTALL_ANDROID.txt`. Developers: `git lfs pull` or `tools/build_android_apk.bat` / `tools/build_android_apk.sh` (keystore `tools/android-debug.keystore`, password `android`).

Character select: stick / D-pad / WASD move on the roster grid, X/Y cycle colour, A lock, B undo, **Start** begins the match, Tab / Select toggles P2 human/CPU.

**Settings → Combo / move list prompts:** Auto, Controller, or Keyboard. The in-fight list (Start or Tab) prints your real binds — if Light is A, Pixel Pop starts `↓+A  >  A  >  …` instead of `2L > 5L`.

Fight: Start rematch on KO, B / Esc back to select, Tab move list, F1 boxes, F2 dummy.

## Combat rules

- Hold back to block (standing block pose). Down+back is crouch block: also stops lows and jump-ins.
- After 3 frames of blockstun you can **attack out of block** (guard punish). Exchange still works from block too.
- A successful **parry** frees you and puts the attacker in long hitstun so you can launch a combo. Do not mash parry as a get-up: it opens *them*, not you.
- Two strikes that meet at the same time **clash**: no damage, both bounce, and either side can act again after a few frames.
- After a connected normal, the next button is a **follow-up** (L>L>L auto, or L then H/K/M uses that button's combo pose, not the isolated one). Mash during hitstun shortens stun; parry still Surges out.
- Aerial attacks beat a standing guard; crouch block stops them.
- Normals chain: tap L again for L, L, L (3 variants), then K / H, or stance-swap (2L into 5L). Any connected normal can
  also cancel into a special, Y move or super within about 18 frames, or dash-cancel. Chain depth is capped.
- Four air normals per fighter (jL / jM / jH / jK), two air actions per jump.
- Double-tap forward (or Dash) and keep holding forward to sprint.
- Dash in the air spends an air action (forward or back).
- Dash while the opponent is in hitstun starts **Chase**: a homing strike that tracks them.
  **M+H** starts the same Chase from anywhere (neutral, air, dash) as a homing approach.
  Two Chases that meet **clash**.
- L+M spends one bar for **Exchange**: invincible side-swap. Works from block as a guard cancel.
- L+K is **Crash Grab**: a universal command grab. The first one in a combo can **wall bounce**.
- Hold back and tap K when a shot is incoming to **Reflect** it.
- Parry during your own hitstun spends two bars for **Surge** (once per round) and knocks the attacker off.
- Charge+Parry from neutral spends one bar for a timed Surge buff.
- Crouch, then jump, for a high jump.
- Special cancels from a confirmed hit are guaranteed (the target stays in hitstun until the special's first active frame).
- Motions: `236` quarter-circle forward, `214` back, `623` dragon punch, `22` double down, `66` dash, `236236` super (1000 meter),
  `236236H` finisher (3000 meter).

## Tests

All run headless: `godot --headless --path game --script res://tests/<name>.gd`

- `sim_test` CPU-vs-CPU soak and invariants.
- `feature_test` blocking, sprint, charge, chains, air normals, Y moves.
- `move_audit` forces every move against a dummy at many distances (no dead damaging moves).
- `command_audit` feeds every move's command as real button presses and checks it starts.
- `combo_verify` plays the blueprint's combo routes (`updated-character_roster_blueprint.md`) with real inputs.
  Pass `-- --only=<fighter_id>` for one fighter. Routes that need a parry/counter catch are reported as `SETUP`.

## Pipeline

`tools/import_packs.py` reads each sprite pack, grounds every cel to a shared floor line, pins the x anchor to stop sliding,
scales each fighter to a common height, derives filler clips (chain variants, air normals, run, charge), measures
hit/hurt boxes from sprite alpha, and writes `game/data/fighters/<id>.json` plus textures.
`tools/.venv` has pillow and numpy; re-run after changing a pack:

`tools\.venv\Scripts\python.exe tools\import_packs.py [--only <id>]`

## Layout

- `game/scripts/sim/`: deterministic, fixed-point simulation (a pure function of input masks, so rollback-ready).
- `game/scripts/view/`: stage, FX, HUD, audio, fighter drawing, `ui_kit.gd` (shared UI look), `palettes.gd` (alt colours).
- `game/scripts/fight_scene.gd`, `select_screen.gd`, `main.gd`: scenes and CLI automation
  (`--demo=a,b --alt0=N --alt1=N --shots=60,150 --shotdir=<path without spaces> --moves --meter --quit=<tick>`).

## Not built yet

Online rollback netcode, 3v3 / tag, items and weapons, more stages, remaining roster (Mudjaw), real audio, hand-made art for
the derived air / charge / chain-variant clips, frame-data and balance tuning.
