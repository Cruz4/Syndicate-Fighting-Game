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
| B / 5H | Heavy blow | `heavy_normal` | Big wind-up |
| A / 5K | Kick | `heavy_b` | Hip-driven kick — not a punch |
| 2L | Crouch jab | `crouch_light` | Low straight |
| 2K | Sweep | `low_sweep` | Grounded trip |
| 2H | Crouch heavy | `crouch_heavy` | Low rising |
| 2M / Down+Y | Uppercut | `uppercut` | Unique rising uppercut. Top face button (Y / Triangle). Jump-cancel into air attacks |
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
| System | Chase, Crash Grab, Throw, Exchange, Reflect, Surge, grabbed / thrown / air tumble | **13–18** |

Never pad with optical-flow, crossfades, or `_ib` ghost cels. Extra frames are **new solid poses** of that fighter’s own art (hard alpha). A fade-blend is not a frame.

Sprite briefs use the production targets **8 / 14 / 20 / 24 / 16**, which sit inside the ranges above.

## Cels vs ticks

Cel count is **how many drawings**. `startup / active / recovery` is **how long the move is** in the live fighter JSON.

- Do not add or drop cels to change speed, safety, landing lag, or counter windows.
- The engine maps the clip onto the existing tick counts. More PNGs does not slow the move. Fewer PNGs does not make it a better counter.
- Neutral `jump` may include a landing-compression pose. `jump_forward` and `jump_backward` are 14-cel drawn arcs (lean, true flip at the apex, braking landing). Parry clips may include a brace. Those are drawings. Landing lag and counter-hit stay engine rules.
- `light_hit_reaction` / `heavy_hit_reaction` are **grounded** staggers. `knockout` is the **floor** settle. Airborne hits must use `air_hit_light`, `air_hit_heavy`, or looping `air_tumble` — a prone knockout cel floating in the air is wrong. The engine maps those drawings onto existing hitstun / juggle ticks; more cels do not change stun length.
- The fight view **never rotates** a fighter sprite on hit, daze, launch, or tumble. Each of those clips is a sequence of drawings of the person looking hit (impact snap, fold, limp, recover). Do not deliver a still cel meant to be spun.
- Do not rewrite fighter JSON or sim logic to match a generated sheet.
- Blood is drawn by the engine (impact spray, mist, dripping wounds, floor stains and pools; power, direction and combo length drive it). Do not paint blood, splatter, or red particles into hit-reaction cels.

## Throws (engine rules, not art jobs)

- Input is **X+A** (Light+Kick). If you are too far, the fighter runs in, then the 5-frame grab starts.
- Grounded and air throws both use the `throw` clip and a **5-frame** startup. Stick aims up, forward, or back.
- Throws cannot be blocked. A plain ground throw cannot grab someone who is still flying from the last throw; an air throw (jump at them, X+A) can, and so can a grab out of a dash chase. Air throw has **10** landing-lag ticks. An air grab freezes both fighters in mid-air for about a quarter second, then tosses in the stick direction: forward, back, up, or **down** (slams the victim to the floor).
- A miss keeps the existing throw recovery. Do not add cels to make a whiff safer or worse.
- Throw break: press X+A during the opponent's **normal throw startup**. Both separate back to neutral. An air break keeps both locked until they land. Command grabs (Crash, character specials, frame-1 supers) are not broken this way.
- Throw chain: at most **2** throws on one victim before they touch neutral. The second only comes from a chase (dash after the toss, then X+A) or an air grab on a victim who missed their chance to recover. Ground mashing cannot re-grab a flying victim.
- Recover from a throw (victim, in the air, from tick 10): any attack button, dash, the parry button, or a down-back double tap. That locks the juggle and ends the chain.
- Parry input has three ways in so no device is required: the parry button (R3 or View on a pad, I on keys) or a down-back, down-back double tap. View/Create/minus no longer opens the move list in a live fight; use Menu -> Move List.
- Character command grabs stay on their live JSON timings. Light command grabs stay slower than the system throw. Do not encode that into cel count.

## Uniqueness rule

For every attack and both block sets, the signature of the **first three written PNGs** plus cel count must be unique on that fighter. The loader (`_clip_sig`) uses that signature. Import must not copy `light_quick` onto `light_b` / `light_c` / `elbow` / air / crouch lights.

## Block sets

- **Stand block:** 8 looping cels. From idle, guard high, slight lean back.
- **Crouch block:** 8 looping cels. From crouch, compact guard. Must not share stand-block frames.

## System clips

| Clip | Use |
| --- | --- |
| `chase` | Approach / homing dash |
| `crash` | Crash Grab (L+H / X+B). Heavier system command grab |
| `throw` | Unique close grab (L+K / X+A). Stick aims the toss left, right, or up. Same clip for air throw |
| `grabbed` | Victim hold while being thrown |
| `thrown` | Victim tumble after a toss |
| `thrown_up` | Optional straight-up victim launch |
| `air_hit_light` | Airborne light hit. Loose limbs, not a stand-flinch |
| `air_hit_heavy` | Airborne heavy / launch crumple. Body folds; never a stiff horizontal board |
| `air_tumble` | Looping ragdoll fall. Limbs flop out of phase. Not `knockout`. Drawn poses — the view does not rotate the sprite |
| `air_parry` | Airborne parry brace (Parry button in the air) |
| `parry_stun` | Hands-open surprise when your strike is parried |
| `exchange` | Swap / guard-cancel vanish |
| `reflect` | Projectile turn |
| `surge` | Comeback flash |
| `intro` | Round-start / taunt animation. Game holds idle if empty |
| `select` | Character-select showcase loop on the big figures. Idle if empty. Roster tiles stay still |
| `jump` | Neutral jump, **6 cels**: 1 crouch load, 2 takeoff, 3 apex, 4 descend, 5 landing compression, 6 recover. The engine plays cels 5-6 on touchdown, so those two are planted-feet poses |
| `jump_forward` | Forward jump (up + forward diagonal). Body forward, legs trailing; a real front flip at the apex; braking landing. **14 cels**, see Jump arcs below |
| `jump_backward` | Back jump (up + back diagonal). Body back, legs forward, still facing the opponent; a real backflip at the apex; settling landing. **14 cels**, see Jump arcs below |

### Jump arcs (`jump_forward`, `jump_backward`): 14 cels, one phase per cel

Diagonal jumps are NOT a tilted copy of the idle or the neutral jump. They are their own drawn clips. The engine picks the cel from where the body is on the arc, so the flip always happens at the top of the jump. More cels never change jump timing or distance.

Every cel faces RIGHT, feet and body are drawn on the same ground line as the other clips, and the character is always facing the opponent, even in the backflip.

**`jump_forward` (up + forward). Body forward, legs behind.**

| Cels | Phase | Drawing |
|---|---|---|
| 0-2 | Takeoff and rise | Crouch springs open. Torso and head lean FORWARD over the front foot, arms forward, back leg and trailing foot kicked up BEHIND the body, knees bent. Each cel climbs a little higher and leans a little more |
| 3 | Tuck | Knees pulled to the chest, chin down, arms hugging in. The apex starts here |
| 4-7 | Front flip | A full 360 degree forward somersault drawn in four poses (about 90 degrees apart): head dives forward and down, upside-down tuck, back up the far side, almost upright. The body rotates FORWARD (clockwise when facing right). Real drawn limbs, not a rotated sticker |
| 8 | Open out | Flip finished. Body unfolds, legs swing down and forward ready to land |
| 9-10 | Descent | Falling, body still leaning forward, legs reaching down, arms out for balance |
| 11 | Land: contact | Feet touch. Legs extended slightly FORWARD of the body, torso leaning slightly BACK to brake |
| 12 | Land: compress | Knees bent deep, weight low, torso still back |
| 13 | Land: recover | Rising back to the idle stance |

**`jump_backward` (up + back). Body back, legs forward, still facing the opponent.**

| Cels | Phase | Drawing |
|---|---|---|
| 0-2 | Takeoff and rise | Crouch springs open. Torso and head lean BACK, away from the opponent, hips pushed back, legs and feet thrown out FORWARD in front of the body. The character keeps looking at the opponent. Each cel climbs and leans a little more |
| 3 | Tuck | Knees to the chest, arms in. The apex starts here |
| 4-7 | Backflip | A full 360 degree backward somersault in four poses (about 90 degrees apart): head goes back and down, upside-down tuck, back up the far side, almost upright. The body rotates BACKWARD (counter-clockwise when facing right). Real drawn limbs, not a rotated sticker |
| 8 | Open out | Flip finished, facing the opponent again, body unfolds, legs reach down |
| 9-10 | Descent | Falling, torso still leaning back, legs forward and reaching down |
| 11 | Land: contact | Feet touch. Legs forward, torso back, a skid-and-brace look |
| 12 | Land: compress | Knees bent deep, weight low |
| 13 | Land: recover | Rising back to the idle stance |

Rules for both:
- Cels 0-8 are the air arc. The last three cels (11-13) are the landing and are played when the character touches down after that jump. If you draw fewer than 12 cels the engine falls back to the last two as the landing.
- The flip is DRAWN. The game never rotates a sprite. Redraw the limbs at every flip angle with correct overlap, hair, cloth and weapon.
- Weapons, hair and cloth trail the motion (they drag behind the rotation).
- Hit boxes and timings are not part of the art. Landing lag and air actions stay engine rules.

## Voice (same pass)

Voices live in `assets/voice/<id>/`. They stay **quiet and sparse**:

- Light hits: short grunt, low chance, cooldown.
- Heavy / special hits: slightly grit-ier grunt, still not every connect.
- Attacker: effort on heavies; spoken move / taunt on specials, Y, supers, Chase, Crash, Exchange, Surge.
- Never talk over every light in a chain.

See `tools/generate_voices.py` and `game/scripts/view/voice.gd`.

## ill Mask (slot 21)

One select slot, two Sprite Studio IDs: `ill_mask` and `ill_mask_fire`. Clip names collide, so each form is its own fighter JSON. Shared root `(256,430)` and 320 px idle height. Extra clips: `throw_left` / `throw_up`, command-grab left/up branches, `fever_break`, `revert_to_base`, `last_ember`. See `docs/ILL_MASK_TRANSFORMATION.md`.
