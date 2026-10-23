# SYNDICATE — Nocturne sprite brief

You are generating **production 2D fighting-game animation cels**, not concept art and not a comic page. This game is a **3D arena fighter** (Power Stone movement, Mortal Kombat links, Tenkaichi flash) that draws each fighter as a **camera-facing 2D sprite**. The sprite must read as a slender Black male vampire rushdown from a **side-view fighting-game camera**.

Do **one clip per generation**. Never mash multiple moves onto one sheet unless the user asks for that exact clip.

## Fighting system the sprites must serve

Combat is **60 Hz**. A move has three visible phases the cels must show, in order:

1. **Startup** — wind-up / gather. No contact yet.
2. **Active** — the hit pose. The attacking limb, weapon, or effect is fully extended.
3. **Recovery** — retract and return to a guarded stance.

**Cels are drawings. Ticks are gameplay. Do not mix them.**

- The startup / active / recovery numbers later in this brief are **live fighter JSON**. Copy them. Do not invent new timings, do not speed a move up, and do not add extra recovery to make it more punishable.
- Cel budgets (8 / 14 / 20 / 24 / 16) are how many **PNGs** to draw. The engine maps those cels onto the existing tick counts. More drawings does not make the move slower. Fewer drawings does not make it safer, faster, or a better counter.
- Landing and counter-hit are **engine rules**, not art jobs. Jump clips may include a landing-compression pose. Air attacks recover to guard in the drawing. Parry clips show a brace. Do not encode land-lag, plus-frames, counter windows, or parry length into the cel count.

Normals **link** (`>`) and **special-cancel** (`xx`) on hit. That means every attack needs a **unique silhouette**. The first three cels of `5L` must not look like `5L2`, `5L3`, `5M`, crouch lights, or air lights. A fade, blur, or reused punch is not a new move.

Hit levels the pose must communicate:

- **Mid** — standing strikes. Block standing.
- **Low** — crouch jab / sweep. Must read as attacking the legs / floor line.
- **High** — jump attacks. Body off the ground.
- **Projectile** — fighter stays put; a separate effect travels or stays in the world.
- **Teleport / parry / buff** — no opponent in the art. Show only Nocturne and contained FX.

Do **not** draw the opponent, hit sparks on a victim, blood, text, HUD, floor, or a background. Hurtboxes are authored later from the PNG alpha. He is male. Never generate as a woman. Cape and locs stay on in every cel, including hitstun and knockout.

## Hard production rules

| Rule | Value |
| --- | --- |
| Canvas | **512×512 PNG**, real transparent alpha |
| Feet origin | **x = 256, y = 430** (ground line). Do not recenter per pose |
| Standing height | Crown sits near **idle_top 320**. The fighter does not grow or shrink |
| Facing | **Always face RIGHT** |
| Style | Premium crisp **cel-shaded anime game** art. Same identity, same costume, every cel |
| FX palette | Crimson / black / cold moonlight. No neon rainbow soup |
| Hair / silhouette | Long black locs never detach. They trail in dashes and whip on heavies |
| Spacing | Whole body + costume + FX stay inside the cell. ~15% empty margin. No cropped soles |
| Cel quality | Every extra frame is a **new solid pose**. No optical-flow morphs, no ghost doubles, no motion-blur smears as a substitute for a pose |

**Cel budgets (current engine bible, use these, not the old 4–8 pack counts):**

| Class | Cels | Clips |
| --- | --- | --- |
| Quick | **8** | lights, 2L, j.L, both blocks |
| Medium | **14** | 5M, 5K, 2K, j.M, j.K |
| Long | **20** | heavies, all 6 regular specials, Y-style steps |
| Super / finisher | **24** | Rage Subgenre, Crimson Stage, The Narcissist |
| System | **16** | Chase, Crash Grab, Exchange, Reflect, Surge |

## Character lock — Nocturne

- **Identity:** Black male vampire. Slender high-mobility rushdown. Unmistakably male.
- **Stats:** STR 3 / SPD 5 / DEF 2 / TECH 3. High-mobility rushdown
- **Face:** Deep-brown skin, long black locs, glowing crimson eyes, sharp masculine face.
- **Costume:** Tattered crimson velvet cape, sleeveless black gothic vest, shredded black denim, spiked high boots.
- **Idle:** Elegant night-guard. Cape breathes. Locs hang then drift. Crimson eyes hold the camera.
- **Reference:** `tools/ai_ground/nocturne.jpg` (plus air/crouch refs if attached). If a reference image is attached, that face and costume win.
- Bats and mist are contained FX. One real body per cel.

---

# CURRENT LIVE MOVESET

Notation: `5` stand, `2` crouch, `j` jump, `6` forward, `4` back, `66` dash. `L M H K` = light / medium / heavy / kick. `236` QCF, `214` QCB, `623` DP. Numbers are **startup / active / recovery** from the live fighter JSON. Copy them. Do not invent, round, or rewrite those ticks.

## Stance / locomotion (already have art; regenerate only if asked)

| Clip | Cels now | Pose |
| --- | --- | --- |
| `idle` | 8 | Elegant night-guard loop; cape breath, loc drift |
| `select` | 8 | Character-select showcase loop. Same fighter, slightly more posed for the camera than idle. |
| `walk_forward` | 8 | Predatory walk right, cape and locs lag |
| `walk_backward` | 8 | Gliding retreat, still facing right |
| `run` | 8 | Fast cape-streaming run |
| `crouch` | 4 | Low gothic crouch, cape pools, locs stay off the floor |
| `jump` | 6 | Crouch, rise, cape flare at apex, descend, land, guard. **Exactly 6 cels:** 1 crouch load, 2 takeoff, 3 apex, 4 descend, 5 landing compression, 6 recover. The engine plays cels 5-6 on touchdown, so they must be planted-feet poses. |
| `jump_forward` | 14 | Forward jump (up + forward). Rise body-forward with legs trailing, tuck, **drawn** full front flip at the apex (four ~90° poses — never rotate the PNG), open out, braking landing (legs forward, torso back), recover. **14 cels.** Face RIGHT. See ANIMATION_BIBLE § Jump arcs. |
| `jump_backward` | 14 | Back jump (up + back). Rise body-back with legs forward while still facing the opponent, tuck, **drawn** full backflip at the apex (four ~90° poses), open out, settling landing, recover. **14 cels.** Face RIGHT every cel. See ANIMATION_BIBLE § Jump arcs. |
| `dash` | 6 | Low shadow dash, cape stream, brake, recover |
| `charge` | 6 | Forward fang-pressure lean |
| `teleport` | 6 | Generic bat-mist vanish (system; not Shadow Step / Mist Displace) |
| `counter_parry` | 6 | Generic claw-guard (system; named tools are the specials) |

Generate missing or short locomotion to a readable loop. Do not change his scale.

## Normals — unique button families

| Input | Clip | Frames | Level | Pose the art must show |
| --- | --- | --- | --- | --- |
| **5L** | `light_quick` | 5/2/8 · **8 cels** | mid | Quick claw jab. Red trail, short straight. |
| **5L2** | `light_b` | 3/4/8 · **8 cels** | mid | Opposite-shoulder claw cross. Other hand, other hip. |
| **5L3** | `light_c` | 6/4/11 · **8 cels** | mid | Wide hook / claw arc. Chain ender. |
| **5M** | `elbow` | — · **14 cels** | mid | Rising close elbow / knee-in. |
| **5K** | `heavy_b` | 9/5/12 · **14 cels** | mid | Hip-driven kick. This is a kick, never a punch. |
| **5H** | `heavy_normal` | 9/6/13 · **20 cels** | mid | Committed heavy claw with cape and loc whip. |
| **2L** | `crouch_light` | 3/4/8 · **8 cels** | **low** | Low claw jab from crouch. |
| **2K** | `low_sweep` | 9/5/11 · **14 cels** | **low** | Grounded trip / sweep along the floor line. |
| **2H** | `crouch_heavy` | 9/6/15 · **20 cels** | mid | Low rising heavy from crouch. Launcher-ish, not a sweep. |
| **2M / Down+Y** | `uppercut` | 7/4/18 · **20 cels** | mid | Vampire rise: crouch, claw-fist tears upward through violet air, hang so he can keep the air chain. |
| **j.L** | `air_l` | 3/9/8 · **8 cels** | high | Air jab. Distinct from the other three air attacks. |
| **j.M** | `air_m` | 9/9/12 · **14 cels** | high | Air cross / medium. |
| **j.H** | `air_h` | 9/9/18 · **20 cels** | high | Air heavy. Biggest air swing. |
| **j.K** | `air_k` | 6/9/16 · **14 cels** | high | Air kick. Hip/leg driven, not a punch. |
| *(legacy)* | `aerial_attack` | 6 cels now | high | Old pack air strike. Keep as reference; live buttons are the four air clips. |

## Blocks / reactions / system

| Clip | Cels | Pose |
| --- | --- | --- |
| `stand_block` | **8**, loop | High guard, slight lean back. Not a freeze of idle |
| `crouch_block` | **8**, loop | Compact low guard from crouch. **Do not reuse stand-block frames** |
| `light_hit_reaction` | 4 now / generate **8** | Small flinch, half step, regain guard |
| `heavy_hit_reaction` | 6 now / generate **14** | Strong stagger, catch balance, guard |
| `air_hit_light` | **8** | Airborne light pop. Limbs loose and folding, feet off the ground line. Not a stand-flinch. Not knockout. |
| `air_hit_heavy` | **14** | Launched crumple. Body folds at hips and shoulders, ragdoll arc. Never a stiff horizontal board. |
| `air_tumble` | **14**, loop | Falling ragdoll loop. Arms, legs, and head flop out of phase. Face RIGHT. Do not reuse knockout. |
| `knockout` | 8 now / generate **16** | Grounded only. Fall and settle. No getup |
| `chase` | **16** | Homing approach dash after a launcher |
| `crash` | **16** | Crash Grab — committed grab lunge |
| `exchange` | **16** | Guard-cancel vanish / swap |
| `reflect` | **16** | Projectile turn / reflect gesture |
| `surge` | **16** | Comeback flash, glow, power-up pose |
| `intro` | **6** | Round-start pose / taunt. Kit taunt0 or a custom mix in Sprite Studio |
| `air_parry` | **8** | Airborne cape-brace, knees tucked, catch, reset. No opponent. |
| `throw` | **16** | Cape-wrap clinch, one spin, toss them the stick way like a discarded coat. No opponent body. Input **L+K / X+A**. Stick aims left / right / up. |
| `grabbed` | **14** | Cape pinned, feet off the ground, fangs bared in the hold. |
| `thrown` | **14** | Cape-tangled tumble, facing right. |
| `thrown_up` | **14** | Launched like a bat startled from a steeple. |
| `parry_stun` | **8** | Claws snap open, cape flares, startled hiss — not dizzy. |

## Regular specials (6)

| Move | Command | Clip | Kind | Frames | Damage | What to draw |
| --- | --- | --- | --- | --- | --- | --- |
| **Fang Slash** | `236L` | `fang_slash` | strike | 6/3/12 · **20 cels** | 80 | Quick forward claw swipe with red trail marks. |
| **Shadow Step** | `236M` | `shadow_step` | teleport | 7/7/12 · **20 cels** | 58 | Fast dash that passes through; silver-black afterimage only. No opponent. |
| **Vamp Kick** | `214K` | `vamp_kick` | divekick | 8/6/16 · **20 cels** | 80 | Diving downward kick from mid-air. |
| **Goth Uppercut** | `623H` | `goth_uppercut` | rising | 7/5/23 · **20 cels** | 90 | Upward leap enveloped in dark energy. |
| **Mist Displace** | `22M` | `mist_displace` | teleport | 6/7/14 · **20 cels** | 58 | Aerial teleport turning into a contained cloud of bats, then reform. One body. |
| **Low Spikes** | `214L` | `low_spikes` | projectile | 14/12/18 · **20 cels** | 70 | Summons a short row of dark crystals along the ground. |

**Style super steps (Crimson Waltz, 500 meter):** Shadow Step → Fang Slash → Goth Uppercut. Those steps must stay visually distinct so a chained style reads as different actions.

## Supers + finisher

| Move | Command | Clip | Kind | Frames | Damage | What to draw |
| --- | --- | --- | --- | --- | --- | --- |
| **Rage Subgenre** | `236236L` | `rage_subgenre` | buff super | 16/0/20 · **24 cels** | 0 | Speed/leech aura wrap. No hit on a victim. |
| **Crimson Stage** | `214214L` | `crimson_stage` | projectile super | 18/12/28 · **24 cels** | 230 | Compressed dark-energy wave fired horizontally. |
| **The Narcissist** | `236236H` | `the_narcissist` | strike finisher | 24/4/40 · **24 cels** | 420 | Gothic cathedral portal and a storm of flying vinyl. No victim, no gore. |

## Separate FX (not on the character sheet)

- **low_spikes** — Short row of dark ground crystals.
- **crimson_stage_wave** — Horizontal compressed crimson wave.
- **cathedral_portal** — Tall gothic portal for the finisher.
- **vinyl_storm** — Sharp flying vinyl discs. No body.

---

# How to generate each move

Master prompt (prepend to every clip):

```text
Use case: stylized-concept. Production 2D fighting-game sprite cels for NOCTURNE.
The attached image is the exact character identity and costume; preserve face and all design features.
Subject is the SAME slender Black male gothic vampire: deep-brown skin, long black locs, glowing crimson eyes, masculine face, tattered crimson velvet cape, sleeveless black gothic vest, shredded black denim, spiked high boots.
Premium crisp detailed cel-shaded anime game artwork. Face RIGHT. 512x512 feel, feet on a fixed ground line
(origin x=50% width, ground ~82% height). Same body scale in every cel. Transparent alpha, no background,
no floor, no shadow, no text, no opponent, no extra solid people. Whole figure + costume + FX fully inside
the cell. Every cel is a new solid pose, not a blur or crossfade.
```

Then append **one** ACTION line:

Shared system standby (generate these too):
- **2M / uppercut (20):** `Vampire rise: crouch, claw-fist tears upward through violet air, hang so he can keep the air chain.`
- **Throw / throw (16):** `Cape-wrap clinch, one spin, toss them the stick way like a discarded coat. No opponent body.`
- **grabbed (14):** `Cape pinned, feet off the ground, fangs bared in the hold.`
- **thrown (14):** `Cape-tangled tumble, facing right.`
- **thrown_up (14):** `Launched like a bat startled from a steeple.`
- **air_hit_light (8):** `Airborne light pop. Cape-tangled tumble, facing right. Limbs loose and folding. Not a stand-flinch. Not knockout.`
- **air_hit_heavy (14):** `Launched crumple. Cape-tangled tumble, facing right. Body folds; ragdoll arc; never a stiff horizontal board.`
- **air_tumble (14):** `Falling ragdoll loop. Cape-tangled tumble, facing right. Limbs flop out of phase. Do not reuse knockout.`
- **air_parry (8):** `Airborne cape-brace, knees tucked, catch, reset. No opponent.`
- **parry_stun (8):** `Claws snap open, cape flares, startled hiss — not dizzy.`
- **jump_forward (14):** `Crouch, rise, cape flare at apex, descend, land, guard. Diagonal forward jump per ANIMATION_BIBLE Jump arcs: crouch takeoff leaning forward with legs trailing, tuck, draw a full 360° front somersault at the apex in four distinct poses (the game never rotates the PNG), open out, fall, land with legs forward and torso leaning back, compress, recover to guard. Costume, hair, weapons, and props trail the flip. Face RIGHT every cel.`
- **jump_backward (14):** `Crouch, rise, cape flare at apex, descend, land, guard. Diagonal back jump per ANIMATION_BIBLE Jump arcs: takeoff leaning back with legs thrown forward while still facing right at the opponent, tuck, draw a full 360° backflip at the apex in four distinct poses, open out, fall, skid-brace landing, recover. Never turn to face left.`

Existing kit:

- **5L / light_quick (8):** `quick claw jab with a short red trail.`
- **5L2 / light_b (8):** `opposite-shoulder claw cross. Different hand and hip.`
- **5L3 / light_c (8):** `wide claw-hook ender. Bigger swing, not a jab copy.`
- **5M / elbow (14):** `rising close elbow. Compact in-fighting.`
- **5K / heavy_b (14):** `hip-driven standing kick. This is a kick, never a punch.`
- **5H / heavy_normal (20):** `committed heavy claw; cape and locs whip.`
- **2L (8):** `crouch light: low claw jab.`
- **2K (14):** `grounded trip sweep along the floor line.`
- **2H (20):** `crouch heavy: low rising claw that lifts, not a sweep.`
- **j.L / j.M / j.H / j.K:** `four different airborne poses. j.K is a kick. Cape trails.`
- **Fang Slash (20):** `forward claw swipe, red trail, recover.`
- **Shadow Step (20):** `dash through a black-silver afterimage; no opponent.`
- **Vamp Kick (20):** `diving downward kick from mid-air.`
- **Goth Uppercut (20):** `upward leap in dark energy, land, guard.`
- **Mist Displace (20):** `bat-cloud vanish and reform; one body per cel.`
- **Low Spikes (20):** `summon a short row of dark ground crystals.`
- **Rage Subgenre (24):** `speed/leech aura wrap. No victim.`
- **Crimson Stage (24):** `fire a horizontal compressed dark-energy wave.`
- **The Narcissist (24):** `gothic portal plus vinyl storm; no victim, no gore.`

---

# Combo context (why some poses must look cancelable)

These are his live named routes. Art does not need to show the combo, but recoveries should return to a stance that can dash or cancel:

1. Crimson Opening — `j.H > 5L > 5H xx [Fang Slash]`
2. Bat-Through Crossup — `66 > 6L xx [Shadow Step] > 5L > 5H`
3. Gothic Launch — `2H xx [Goth Uppercut] > j.H > [Vamp Kick]`
4. Nightfall Trap — `2L > 5H xx [Low Spikes] > 66 > 2L`
5. Mist Reversal — `[Mist Displace] > j.L > j.H > 5L`
6. Raven Rush — `j.H > 2L > 5H xx [Shadow Step] > 6H`
7. Fang-and-Flight — `5L > 5L > 5H xx [Goth Uppercut] > j.H`
8. Rage Crescendo — `j.H > 5L > 5H xx SP-[Rage Subgenre]`
9. Crimson Stage Dive — `[Goth Uppercut] > j.H > SP-[Crimson Stage]`
10. Narcissist's Finale — `2L > 5H xx ULT-[The Narcissist]`
11. Uppercut Climb — `2M (Down+Y) > jump-cancel > j.L > j.H`

---

# Do not generate

- Generating him as a woman
- Detached floating locs
- Dropping the cape or the crimson eyes
- Sharing one punch sheet across 5L / 5L2 / 5L3 / 5M / air lights
- Colored backdrop, ground plane, drop shadow, watermark, labels, grid lines
