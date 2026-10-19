# Syndicate Animation Bible

One art language for every roster fighter. Cels are generated from **that fighter's own pack / identity art** — never from another character, and never by copying another button's punch.

Locked gameplay size and unique move cels are produced together by `tools/generate_move_cels.py`.

## Locked size

Every fighter stands at the **same on-screen height**.

| Token | Value | Meaning |
| --- | --- | --- |
| `LOCKED_HEIGHT` | **320** world px | Idle feet-to-crown. Written as `idle_top` on every JSON. |
| `scale` | `320 / idle_tex_top` | View draws the 512×512 cel at this scale. |
| Origin | `(256, 430)` | Feet centre on the 512 canvas. |

Do **not** per-cel rescale in the view to “fix” pose height. Crouch and attacks may read shorter; the fighter does not grow or shrink. Hit / hurt boxes are remasured after the lock so they stay in world pixels.

## Button families

Each slot owns a clip. A and B (and every other button) must **not** share a first-three-cel signature.

| Input | Family | Clip | Style |
| --- | --- | --- | --- |
| X / 5L | Light jab | `light_quick` | Short straight |
| X chain / 5L2 | Light cross | `light_b` | Opposite shoulder |
| X ender / 5L3 | Light hook | `light_c` | Wide arc |
| Y / 5M | Medium elbow | `elbow` | Rising close |
| B / 5K | Kick | `heavy_b` | Hip-driven kick — not a punch |
| A / 5H | Heavy blow | `heavy_normal` | Big wind-up |
| 2L | Crouch jab | `crouch_light` | Low straight |
| 2K | Sweep | `low_sweep` | Grounded trip |
| 2H | Crouch heavy | `crouch_heavy` | Low rising |
| j.L / j.M / j.H / j.K | Air family | `air_l` `air_m` `air_h` `air_k` | Four different air poses |
| Hold back | Stand block | `stand_block` | Guard high, looping |
| Down + back | Crouch block | `crouch_block` | Guard low, looping — **not** a freeze of stand block |

## Frame budgets

| Class | Clips | Cels |
| --- | --- | --- |
| Quick | lights, 2L, j.L, both blocks | **7–9** |
| Medium | kicks, mediums, j.M / j.K | **13–16** |
| Long | heavies, specials, Y steps | **18–22** |
| Super / finisher | supers, finishers | **22–25** |
| System | Chase, Crash Grab, Exchange, Reflect, Surge | **13–18** |

Never pad with optical-flow, crossfades, or `_ib` ghost cels. Extra frames are **new solid poses** of that fighter’s own art (hard alpha). A fade-blend is not a frame.

Sprite briefs use the production targets **8 / 14 / 20 / 24 / 16**, which sit inside the ranges above.

## Cels vs ticks

Cel count is **how many drawings**. `startup / active / recovery` is **how long the move is** in the live fighter JSON.

- Do not add or drop cels to change speed, safety, landing lag, or counter windows.
- The engine maps the clip onto the existing tick counts. More PNGs does not slow the move. Fewer PNGs does not make it a better counter.
- Jump clips may include a landing-compression pose. Parry clips may include a brace. Those are drawings. Landing lag and counter-hit stay engine rules.
- Do not rewrite fighter JSON or sim logic to match a generated sheet.

## Uniqueness rule

For every attack and both block sets, the signature of the **first three written PNGs** plus cel count must be unique on that fighter. The loader (`_clip_sig`) uses that signature. Import must not copy `light_quick` onto `light_b` / `light_c` / `elbow` / air / crouch lights.

## Block sets

- **Stand block:** 8 looping cels. From idle, guard high, slight lean back.
- **Crouch block:** 8 looping cels. From crouch, compact guard. Must not share stand-block frames.

## System clips

| Clip | Use |
| --- | --- |
| `chase` | Approach / homing dash |
| `crash` | Crash Grab |
| `exchange` | Swap / guard-cancel vanish |
| `reflect` | Projectile turn |
| `surge` | Comeback flash |
| `intro` | Round-start pose / taunt. Sprite Studio mixes kit `taunt0` or a custom file |

## Voice (same pass)

Voices live in `assets/voice/<id>/`. They stay **quiet and sparse**:

- Light hits: short grunt, low chance, cooldown.
- Heavy / special hits: slightly grit-ier grunt, still not every connect.
- Attacker: effort on heavies; spoken move / taunt on specials, Y, supers, Chase, Crash, Exchange, Surge.
- Never talk over every light in a chain.

See `tools/generate_voices.py` and `game/scripts/view/voice.gd`.
