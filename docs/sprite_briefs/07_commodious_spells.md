# SYNDICATE — Commodious Spells sprite brief

You are generating **production 2D fighting-game animation cels**, not concept art and not a comic page. This game is a **3D arena fighter** (Power Stone movement, Mortal Kombat links, Tenkaichi flash) that draws each fighter as a **camera-facing 2D sprite**. The sprite must read as a street-mage brawler from a **side-view fighting-game camera**.

Do **one clip per generation**. Never mash multiple moves onto one sheet unless the user asks for that exact clip.

## Fighting system the sprites must serve

Combat is **60 Hz**. A move has three visible phases the cels must show, in order:

1. **Startup** — wind-up / gather. No contact yet.
2. **Active** — the hit pose. The attacking limb, loc whip, palm, or sigil is fully extended.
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
- **Teleport / parry / buff** — no opponent in the art. Show only Commodious and contained FX.

Do **not** draw the opponent, hit sparks on a victim, blood, text, HUD, floor, or a background. Hurtboxes are authored later from the PNG alpha. Glasses stay on in every cel, including hitstun and knockout.

## Hard production rules

| Rule | Value |
| --- | --- |
| Canvas | **512×512 PNG**, real transparent alpha |
| Feet origin | **x = 256, y = 430** (ground line). Do not recenter per pose |
| Standing height | Crown sits near **idle_top 320**. He does not grow or shrink |
| Facing | **Always face RIGHT** |
| Style | Premium crisp **cel-shaded anime game** art. Same man, same costume, every cel |
| FX palette | Violet / silver / gold. No neon rainbow soup |
| Hair | Long locs **never detach**. Dread Lash and Dread Constellation whip them; they stay rooted to the scalp |
| Spacing | Whole body + locs + coat + FX stay inside the cell. ~15% empty margin. No cropped soles |
| Cel quality | Every extra frame is a **new solid pose**. No optical-flow morphs, no ghost doubles, no motion-blur smears as a substitute for a pose |

**Cel budgets (current engine bible, use these, not the old 4–8 pack counts):**

| Class | Cels | Clips |
| --- | --- | --- |
| Quick | **8** | lights, 2L, j.L, both blocks |
| Medium | **14** | 5M, 5K, 2K, j.M, j.K |
| Long | **20** | heavies, all 6 regular specials, Y-style steps |
| Super / finisher | **24** | Borrowed Face, Dread Constellation, House of Many Faces |
| System | **16** | Chase, Crash Grab, Exchange, Reflect, Surge |

## Character lock — Commodious Spells

- **Identity:** Black adult man. Slim athletic street mage.
- **Stats:** STR 3 / SPD 4 / DEF 3 / TECH 5. Identity mage / adaptive copy fighter.
- **Face:** Warm medium-brown skin, long face, oval gold-wire glasses, dark patterned head wrap, long brown-black locs, full dark beard with a silver-gray chin patch.
- **Costume:** Black / violet split coat with fine gold trim, black pants, rune-lined black/violet high-top sneakers, silver pendant.
- **Idle:** Confident arcane guard. Fingers trace tiny circles. Shoulders breathe. Loc tips float. Coat tails sway. Planted feet.
- **Reference:** `tools/ai_ground/commodious_spells.jpg` (plus air/crouch refs if attached). If a reference image is attached, that face and costume win. Do not invent a different mage.

---

# CURRENT LIVE MOVESET

Notation: `5` stand, `2` crouch, `j` jump, `6` forward, `4` back, `66` dash. `L M H K` = light / medium / heavy / kick. `236` QCF, `214` QCB, `623` DP. Numbers are **startup / active / recovery** from the live fighter JSON. Copy them. Do not invent, round, or rewrite those ticks.

## Stance / locomotion (already have art; regenerate only if asked)

| Clip | Cels now | Pose |
| --- | --- | --- |
| `idle` | 8 | Arcane guard loop |
| `select` | 8 | Character-select showcase loop. Same fighter, slightly more posed for the camera than idle. |
| `walk_forward` | 8 | Controlled walk right, open spellcasting hands, locs lag then swing |
| `walk_backward` | 8 | Retreat left, still facing right |
| `run` | 8 | Faster than walk, same facing |
| `crouch` | 4 | Compact guarded crouch, hands frame the face, locs coil above the floor |
| `jump` | 6 | Crouch, push, rise, apex, descend, soft land, guard. **Exactly 6 cels:** 1 crouch load, 2 takeoff, 3 apex, 4 descend, 5 landing compression, 6 recover. The engine plays cels 5-6 on touchdown, so they must be planted-feet poses. |
| `jump_forward` | 14 | Forward jump (up + forward). Rise body-forward with legs trailing, tuck, **drawn** full front flip at the apex (four ~90° poses — never rotate the PNG), open out, braking landing (legs forward, torso back), recover. **14 cels.** Face RIGHT. See ANIMATION_BIBLE § Jump arcs. |
| `jump_backward` | 14 | Back jump (up + back). Rise body-back with legs forward while still facing the opponent, tuck, **drawn** full backflip at the apex (four ~90° poses), open out, settling landing, recover. **14 cels.** Face RIGHT every cel. See ANIMATION_BIBLE § Jump arcs. |
| `dash` | 6 | Low explosive dash, locs stream, brake, recover |
| `charge` | 5 | Forward charge / pressure step |
| `teleport` | 8 | Generic short violet reflective vanish (system vanish, not Mirror Step) |
| `counter_parry` | 6 | Generic open-palm parry (system; Identity Guard is the named version) |

Generate missing or short locomotion to a readable loop. Do not change his scale.

## Normals — unique button families

| Input | Clip | Frames | Level | Pose the art must show |
| --- | --- | --- | --- | --- |
| **5L** | `light_quick` | 5/4/8 · **8 cels** | mid | Fast precise **open-hand jab**. Guard → extend → contact → retract. Short straight. Locs barely react |
| **5L2** | `light_b` | 5/4/8 · **8 cels** | mid | **Opposite-shoulder cross**. Not the same jab. Other hand, other hip |
| **5L3** | `light_c` | 6/4/11 · **8 cels** | mid | **Wide hook / arc**. Chain ender. Bigger swing than 5L/5L2 |
| **5M** | `elbow` | 5/4/10 · **14 cels** | mid | **Rising close elbow**. Compact, upward, in-fighting |
| **5K** | `heavy_b` | 9/4/13 · **14 cels** | mid | **Hip-driven kick**. This is a kick, never a punch |
| **5H** | `heavy_normal` | 13/4/13 · **20 cels** | mid | Committed **spinning forearm + palm** to the right. Big wind-up, drive, follow-through, loc whip |
| **2L** | `crouch_light` | 5/4/8 · **8 cels** | **low** | Low straight jab from crouch |
| **2K** | `low_sweep` | 9/5/13 · **14 cels** | **low** | Grounded trip / sweep. Attacking the floor line |
| **2H** | `crouch_heavy` | 13/6/13 · **20 cels** | mid | Low rising heavy from crouch. Launcher-ish body, not a sweep |
| **2M / Down+Y** | `uppercut` | 7/4/18 · **20 cels** | mid | Street-mage rise: gather spark, rising palm-sigil uppercut, hang in the glyph so he can keep the air string. |
| **j.L** | `air_l` | 5/9/8 · **8 cels** | high | Air jab. Distinct from the other three air attacks |
| **j.M** | `air_m` | 9/9/12 · **14 cels** | high | Air cross / medium. Different pose from j.L |
| **j.H** | `air_h` | 9/9/19 · **20 cels** | high | Air heavy. Biggest air swing |
| **j.K** | `air_k` | 7/9/16 · **14 cels** | high | Air kick. Hip/leg driven, not a punch |
| *(legacy)* | `aerial_attack` | 8 cels now | high | Old pack: airborne **diagonal heel strike**. Keep as reference; live buttons are the four air clips |

## Blocks / reactions / system

| Clip | Cels | Pose |
| --- | --- | --- |
| `stand_block` | **8**, loop | High guard, slight lean back. Not a freeze of idle |
| `crouch_block` | **8**, loop | Compact low guard from crouch. **Do not reuse stand-block frames** |
| `light_hit_reaction` | 4 now / generate **8** | Small chest flinch, half step, regain guard. Glasses on |
| `heavy_hit_reaction` | 6 now / generate **14** | Strong stagger, head back, locs fly, catch balance, guard |
| `air_hit_light` | **8** | Airborne light pop. Limbs loose and folding, feet off the ground line. Not a stand-flinch. Not knockout. |
| `air_hit_heavy` | **14** | Launched crumple. Body folds at hips and shoulders, ragdoll arc. Never a stiff horizontal board. |
| `air_tumble` | **14**, loop | Falling ragdoll loop. Arms, legs, and head flop out of phase. Face RIGHT. Do not reuse knockout. |
| `knockout` | 8 now / generate **16** | Grounded only. Knees buckle, fall on side, settle prone. Locs around head. No getup |
| `chase` | **16** | Homing approach dash after a launcher |
| `crash` | **16** | Crash Grab — committed grab lunge |
| `exchange` | **16** | Guard-cancel vanish / swap |
| `reflect` | **16** | Projectile turn / reflect gesture |
| `surge` | **16** | Comeback flash, glow, power-up pose |
| `intro` | **6** | Round-start pose / taunt. Kit taunt0 or a custom mix in Sprite Studio |
| `air_parry` | **8** | Airborne ward-brace, knees tucked, catch, reset. No opponent. |
| `throw` | **16** | Rune-wrap clinch, spin, flick them the stick way like a discarded charm. No opponent body. Input **L+K / X+A**. Stick aims left / right / up. |
| `grabbed` | **14** | Sigils broken, lifted, eyes wide in the hold. |
| `thrown` | **14** | Spark-trail tumble, facing right. |
| `thrown_up` | **14** | Launched up a column of leftover light. |
| `parry_stun` | **8** | Hands pop off the spell, surprised, no dizzy stars. |

## Regular specials (6)

| Move | Command | Clip | Kind | Frames | Damage | What to draw |
| --- | --- | --- | --- | --- | --- | --- |
| **Dread Lash** | `236L` | `dread_lash` | strike | 12/6/18 · **20 cels** | 80 | Mid-range **loc whip**. Head winds up, locs sweep back, lash forward, **tips fully extended**, violet glint on impact, retract, guard. Hair never leaves the scalp. Long reach |
| **Mirror Step** | `236H` | `mirror_step` | teleport | 9/7/15 · **20 cels** | 58 | Side-switch **reflective slide**. Set foot, low lateral step through a silver-violet afterimage, cross the body, emerge, turn, guard. Same root. No opponent |
| **Rune Palm** | `214K` | `rune_palm` | projectile | 12/6/19 · **20 cels** | 70 | Delayed **sigil palm**. Gather violet light, step, palm to the right, imprint a **small floating abstract violet rune** ahead of the hand, pulse, retract, guard. No letters |
| **Crossfade Lift** | `623H` | `crossfade_lift` | rising | 12/6/17 · **20 cels** | 90 | **Anti-air launcher**. Crouch coil, launch upward palm, locs spiral into a helix, rising contact, airborne twist, land, guard |
| **Double Take** | `214L` | `double_take` | teleport | 14/7/25 · **20 cels** | 58 | Cast a mirrored silhouette a short distance right, dissolve into violet shards, reform from the silhouette, step out. **Only one real body per cel.** Reflection is a transparent abstract double |
| **Identity Guard** | `236K` | `identity_guard` | parry | 9/14/18 · **20 cels** | 0 | Timed identity-read parry. Hands frame the face, glasses catch a violet gleam, a **small mirrored rune disc** catches the strike, turn/deflect, counter-palm, guard. No opponent |

**Style super steps (Many Faces, 500 meter):** Mirror Step → Dread Lash → Crossfade Lift. Those three must stay visually distinct so a chained style reads as three different actions.

## Supers + finisher

| Move | Command | Clip | Kind | Frames | Damage | What to draw |
| --- | --- | --- | --- | --- | --- | --- |
| **Borrowed Face Activation** | `236236L` | `borrowed_face_activation` | buff super | 19/0/19 · **24 cels** | 0 | Copy-super startup. Raise the mirrored pendant, violet reflective aura, locs lift, body becomes an **opaque violet mirror outline**, then a **blank faceless silhouette**. Do **not** invent an opponent. Engine swaps to the opponent's sprite bank after this clip |
| **Borrowed Face Reversion** | auto at 15s | `borrowed_face_reversion` | buff end | **20 cels** | — | Reverse of the above. Blank violet silhouette → shards peel → Commodious face, locs, coat return → confident guard. Still no opponent |
| **Dread Constellation** | `214214L` | `dread_constellation` | strike super | 46/16/30 · **24 cels** | 230 | Timed multi-angle **loc-spell barrage**. Charge, locs levitate into a radial constellation, violet star-runes orbit the tips, snap lashes at several angles, flashes, retract, land, guard. One body. Hair stays attached |
| **House Of Many Faces** | `236236H` | `house_of_many_faces` | finisher | 87/31/56 · **24 cels** | 420 | Finisher. Pendant flare, tall narrow **mirrored doorway**, contained shard corridor, faint **faceless** translucent silhouettes swing from mirrors (not extra solid people), several attack flashes, **final palm**, central mirror shatters into violet shards, confident finish pose. One real Commodious per cel. No gore, no text, no opponent portrait |

**Borrowed Face rules the art should not violate:** after activation, gameplay copies the opponent for **900 ticks / 15 seconds**. This pack only draws activation + reversion. Copied gameplay uses the opponent's existing sprites. Lock nested copy and copied finishers. Keep the same ground line when the bank swaps.

## Separate FX (not on the character sheet)

**Rune Palm Sigil** — 6 cels, `fx/rune_palm_sigil`. Spawns at the imprint, **stays in the world** after he walks away. Delayed hit at **18 ticks**. Fifth cel is the burst. Abstract violet rune, no text, no body.

---

# How to generate each move

Master prompt (prepend to every clip):

```text
Use case: stylized-concept. Production 2D fighting-game sprite cels for COMMODIOUS SPELLS.
The attached image is the exact character identity and costume; preserve face and all design features.
Subject is the SAME slim athletic adult Black man: warm medium-brown skin, long face, oval gold-wire glasses,
dark patterned head wrap, long brown-black locs, full dark beard with silver-gray chin patch.
Black/violet split street-mage coat with fine gold trim, black pants, rune-lined high-top sneakers, silver pendant.
Premium crisp detailed cel-shaded anime game artwork. Face RIGHT. 512x512 feel, feet on a fixed ground line
(origin x=50% width, ground ~82% height). Same body scale in every cel. Transparent alpha, no background,
no floor, no shadow, no text, no opponent, no extra solid people. Whole figure + locs + coat + FX fully inside
the cell. Locs never detach. Glasses stay on. Every cel is a new solid pose, not a blur or crossfade.
```

Then append **one** ACTION line:

Shared system standby (generate these too):
- **2M / uppercut (20):** `Street-mage rise: gather spark, rising palm-sigil uppercut, hang in the glyph so he can keep the air string.`
- **Throw / throw (16):** `Rune-wrap clinch, spin, flick them the stick way like a discarded charm. No opponent body.`
- **grabbed (14):** `Sigils broken, lifted, eyes wide in the hold.`
- **thrown (14):** `Spark-trail tumble, facing right.`
- **thrown_up (14):** `Launched up a column of leftover light.`
- **air_hit_light (8):** `Airborne light pop. Spark-trail tumble, facing right. Limbs loose and folding. Not a stand-flinch. Not knockout.`
- **air_hit_heavy (14):** `Launched crumple. Spark-trail tumble, facing right. Body folds; ragdoll arc; never a stiff horizontal board.`
- **air_tumble (14):** `Falling ragdoll loop. Spark-trail tumble, facing right. Limbs flop out of phase. Do not reuse knockout.`
- **air_parry (8):** `Airborne ward-brace, knees tucked, catch, reset. No opponent.`
- **parry_stun (8):** `Hands pop off the spell, surprised, no dizzy stars.`
- **jump_forward (14):** `Crouch, push, rise, apex, descend, soft land, guard. Diagonal forward jump per ANIMATION_BIBLE Jump arcs: crouch takeoff leaning forward with legs trailing, tuck, draw a full 360° front somersault at the apex in four distinct poses (the game never rotates the PNG), open out, fall, land with legs forward and torso leaning back, compress, recover to guard. Costume, hair, weapons, and props trail the flip. Face RIGHT every cel.`
- **jump_backward (14):** `Crouch, push, rise, apex, descend, soft land, guard. Diagonal back jump per ANIMATION_BIBLE Jump arcs: takeoff leaning back with legs thrown forward while still facing right at the opponent, tuck, draw a full 360° backflip at the apex in four distinct poses, open out, fall, skid-brace landing, recover. Never turn to face left.`

Existing kit:

- **5L / light_quick (8):** `fast precise open-hand jab: guard, extend, contact, retract; locs react subtly. Short straight punch family.`
- **5L2 / light_b (8):** `opposite-shoulder cross. Different hand and hip from the jab. Still standing mid.`
- **5L3 / light_c (8):** `wide arc hook ender. Bigger swing, more rotation, not a jab copy.`
- **5M / elbow (14):** `rising close elbow. Compact in-fighting, elbow drives upward-forward.`
- **5K / heavy_b (14):** `hip-driven standing kick. This is a kick, never a punch.`
- **5H / heavy_normal (20):** `committed spinning forearm-and-palm heavy strike to the right: windup, turn shoulder, drive palm, follow through, recover; long locs whip in an arc.`
- **2L (8):** `crouch light: low straight jab from a compact crouch.`
- **2K (14):** `grounded trip sweep along the floor line.`
- **2H (20):** `crouch heavy: low rising palm/forearm that lifts, not a sweep.`
- **j.L / j.M / j.H / j.K:** four **different** airborne poses. j.K is a kick. j.H is the biggest. Body off the ground in active cels.
- **Dread Lash (20):** `snap long animated locs forward as a coherent mid-range hair whip: head windup, locs sweep back, forward lash, fully extended loc tips, violet glint, retract, settle, guard; never detach hair.`
- **Mirror Step (20):** `side-changing reflective slide: set foot, low lateral step through silver-violet afterimage, cross body, emerge and turn guard right, recover; same local root, no opponent.`
- **Rune Palm (20):** `delayed sigil palm: gather violet light, step palm forward, strike right, imprint a small floating abstract violet sigil ahead of the hand, pulse, retract, guard; no text.`
- **Crossfade Lift (20):** `rising spiral anti-air: crouch coil, launch upward palm, locs spiral into a helix, rising strike, airborne twist, descend, land, guard.`
- **Double Take (20):** `cast a mirrored silhouette a short distance right, dissolve into violet shards, empty mirrored silhouette, reform from it, step out; only ONE actual body per cel.`
- **Identity Guard (20):** `timed identity-reading parry: frame face with open hands, glasses catch violet gleam, small mirrored rune disc, turn and deflect, counter palm, guard; no opponent.`
- **Borrowed Face Activation (24):** `raise mirrored pendant, violet reflective aura, locs lift, body becomes an opaque violet mirror outline, then a blank faceless full-body silhouette. Do not invent an opponent.`
- **Borrowed Face Reversion (20):** `blank violet silhouette, shards peel away, Commodious face and locs return, coat returns, confident guard. No opponent.`
- **Dread Constellation (24):** `super loc-spell barrage: charge, locs levitate into a radial constellation, violet star-runes orbit tips, snap lashes at several angles, flashes, retract, guard. One body. Hair attached.`
- **House Of Many Faces (24):** `finisher: pendant flare, tall narrow mirrored doorway, contained shard corridor, faint faceless translucent silhouettes in mirrors (not solid extra characters), attack flashes, final palm, mirror shatters into violet shards, finishing pose. One real body per cel.`
- **Rune Palm Sigil FX (6):** `tiny floating abstract violet rune, pulse, then burst on cel 5. No body, no text, transparent background.`

---

# Combo context (why some poses must look cancelable)

These are his live named routes. Art does not need to show the combo, but recoveries should return to a stance that can dash or cancel:

1. Loc-Line Opening — `2L > 5L > 5H xx [Dread Lash]`
2. Mirror-Side Script — `66 > 6L xx [Mirror Step] > 5L > 5H`
3. Sigil Delay — `[Rune Palm] > 44 > 5H > delayed rune hit > [Dread Lash]`
4. Crossfade Crown — `2H xx [Crossfade Lift] > j.H > j.L`
5. Double-Take Ambush — `j.H > 5L xx [Double Take] > 6H > [Rune Palm]`
6. Read-and-Return — `[Identity Guard] > 66 > 5H xx [Dread Lash]`
7. Active-Loc Relay — `[Dread Lash] (tip) > 66 > 2L > 5H xx [Crossfade Lift]`
8. Borrowed Face Window — `5L > 5H xx SP-[Borrowed Face]`
9. Dread Constellation Lock — `[Rune Palm] (delayed) > 5H xx SP-[Dread Constellation]`
10. Many Faces Finale — `j.H > 5L > 5H xx ULT-[House of Many Faces]`
11. Uppercut Climb — `2M (Down+Y) > jump-cancel > j.L > j.H`

---

# Do not generate

- A different character wearing “mage clothes”
- Detached floating locs as a projectile (the whip is still his hair)
- Readable words / letters in runes
- Opponent, victim, or an invented copied face during Borrowed Face
- Sharing one punch sheet across 5L / 5L2 / 5L3 / 5M / air lights
- Colored backdrop, ground plane, drop shadow, watermark, labels, grid lines
