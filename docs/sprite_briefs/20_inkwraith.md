# SYNDICATE — Inkwraith sprite brief

You are generating **production 2D fighting-game animation cels**, not concept art and not a comic page. This game is a **3D arena fighter** (Power Stone movement, Mortal Kombat links, Tenkaichi flash) that draws each fighter as a **camera-facing 2D sprite**. The sprite must read as a living graffiti mural spirit from a **side-view fighting-game camera**.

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
- **Teleport / parry / buff** — no opponent in the art. Show only Inkwraith and contained FX.

Do **not** draw the opponent, hit sparks on a victim, blood, text, HUD, floor, or a background. Hurtboxes are authored later from the PNG alpha. It is not a robot and not a painted human. No machinery. No ordinary skin in any cel.

## Hard production rules

| Rule | Value |
| --- | --- |
| Canvas | **512×512 PNG**, real transparent alpha |
| Feet origin | **x = 256, y = 430** (ground line). Do not recenter per pose |
| Standing height | Crown sits near **idle_top 320**. The fighter does not grow or shrink |
| Facing | **Always face RIGHT** |
| Style | Premium crisp **cel-shaded anime game** art. Same identity, same costume, every cel |
| FX palette | Black ink / UV purple / torn-poster wheatpaste. No neon rainbow soup |
| Hair / silhouette | No human hair. Drips and letter-shapes are the silhouette |
| Spacing | Whole body + costume + FX stay inside the cell. ~15% empty margin. No cropped soles |
| Cel quality | Every extra frame is a **new solid pose**. No optical-flow morphs, no ghost doubles, no motion-blur smears as a substitute for a pose |

**Cel budgets (current engine bible, use these, not the old 4–8 pack counts):**

| Class | Cels | Clips |
| --- | --- | --- |
| Quick | **8** | lights, 2L, j.L, both blocks |
| Medium | **14** | 5M, 5K, 2K, j.M, j.K |
| Long | **20** | heavies, all 6 regular specials, Y-style steps |
| Super / finisher | **24** | Whole Car, Blackbook Riot, Last Piece |
| System | **16** | Chase, Crash Grab, Exchange, Reflect, Surge |

## Character lock — Inkwraith

- **Identity:** Nonhuman living graffiti entity. Living-mural trapper. No ordinary human skin.
- **Stats:** STR 2 / SPD 4 / DEF 3 / TECH 5. Living-Mural Trapper
- **Face:** Constantly redrawn mask-like face of dripping calligraphy. Not a human portrait.
- **Costume:** Body of black liquid ink, ultraviolet spray paint, torn poster layers, animated wildstyle lettering.
- **Idle:** Wet-paint guard. Drips never quite fall off-canvas. Mask redraws.
- **Reference:** No ground ref in `tools/ai_ground/` yet. The identity lock below is law until you attach one.
- Wildstyle letters stay abstract — no readable words or real tags.

---

# CURRENT LIVE MOVESET

Notation: `5` stand, `2` crouch, `j` jump, `6` forward, `4` back, `66` dash. `L M H K` = light / medium / heavy / kick. `236` QCF, `214` QCB, `623` DP. Numbers are **startup / active / recovery** from the live fighter JSON. Copy them. Do not invent, round, or rewrite those ticks.

## Stance / locomotion (already have art; regenerate only if asked)

| Clip | Cels now | Pose |
| --- | --- | --- |
| `idle` | 6 | Wet-paint guard loop; drip, mask redraw |
| `select` | 8 | Character-select showcase loop. Same fighter, slightly more posed for the camera than idle. |
| `walk_forward` | 6 | Peeling walk right, poster layers shift |
| `walk_backward` | 6 | Guarded retreat, still facing right |
| `run` | 6 | Smear-run, drips trailing |
| `crouch` | 1 | Puddle-low crouch, mask still reads |
| `jump` | 6 | Crouch, peel-rise, land, guard. **Exactly 6 cels:** 1 crouch load, 2 takeoff, 3 apex, 4 descend, 5 landing compression, 6 recover. The engine plays cels 5-6 on touchdown, so they must be planted-feet poses. |
| `jump_forward` | 14 | Forward jump (up + forward). Rise body-forward with legs trailing, tuck, **drawn** full front flip at the apex (four ~90° poses — never rotate the PNG), open out, braking landing (legs forward, torso back), recover. **14 cels.** Face RIGHT. See ANIMATION_BIBLE § Jump arcs. |
| `jump_backward` | 14 | Back jump (up + back). Rise body-back with legs forward while still facing the opponent, tuck, **drawn** full backflip at the apex (four ~90° poses), open out, settling landing, recover. **14 cels.** Face RIGHT every cel. See ANIMATION_BIBLE § Jump arcs. |
| `dash` | 3 | Low ink dash, recover |
| `charge` | 6 | Forward tag-pressure lean |
| `teleport` | 4 | Generic wall-flatten vanish (system; not Wallfade) |
| `counter_parry` | 2 | Generic wet-coat brace (system; Fresh-Coat Counter is the named version) |

Generate missing or short locomotion to a readable loop. Do not change its scale.

## Normals — unique button families

| Input | Clip | Frames | Level | Pose the art must show |
| --- | --- | --- | --- | --- |
| **5L** | `light_quick` | 4/3/10 · **8 cels** | mid | Short wet-paint jab. |
| **5L2** | `light_b` | 4/3/10 · **8 cels** | mid | Opposite-shoulder cross. Other smear, other hip. |
| **5L3** | `light_c` | 5/4/12 · **8 cels** | mid | Wide hook ender. Bigger swing than 5L/5L2. |
| **5M** | `elbow` | 5/4/10 · **14 cels** | mid | Rising close ink elbow. |
| **5K** | `heavy_b` | 7/4/14 · **14 cels** | mid | Hip-driven kick. This is a kick, never a punch. |
| **5H** | `heavy_normal` | 10/5/16 · **20 cels** | mid | Committed heavy paint-blade smash. |
| **2L** | `crouch_light` | 4/3/10 · **8 cels** | **low** | Low jab from crouch. |
| **2K** | `low_sweep` | 8/4/16 · **14 cels** | **low** | Grounded trip / sweep along the floor line. |
| **2H** | `crouch_heavy` | 10/4/18 · **20 cels** | mid | Low rising heavy from crouch. Launcher-ish, not a sweep. |
| **2M / Down+Y** | `uppercut` | 7/4/18 · **20 cels** | mid | Wet-paint rise: pool, ink-fist uppercut, hang in the splash so it can keep the air drip. |
| **j.L** | `air_l` | 4/6/8 · **8 cels** | high | Air jab. Distinct from the other three air attacks. |
| **j.M** | `air_m` | 6/6/10 · **14 cels** | high | Air cross / medium. |
| **j.H** | `air_h` | 8/8/10 · **20 cels** | high | Air heavy. Biggest air swing. |
| **j.K** | `air_k` | 6/6/10 · **14 cels** | high | Air kick. Hip/leg driven, not a punch. |
| *(legacy)* | `aerial_attack` | 4 cels now | high | Old pack air strike. Keep as reference; live buttons are the four air clips. |

## Blocks / reactions / system

| Clip | Cels | Pose |
| --- | --- | --- |
| `stand_block` | **8**, loop | High guard, slight lean back. Not a freeze of idle |
| `crouch_block` | **8**, loop | Compact low guard from crouch. **Do not reuse stand-block frames** |
| `light_hit_reaction` | 3 now / generate **8** | Small flinch, half step, regain guard |
| `heavy_hit_reaction` | 3 now / generate **14** | Strong stagger, catch balance, guard |
| `air_hit_light` | **8** | Airborne light pop. Limbs loose and folding, feet off the ground line. Not a stand-flinch. Not knockout. |
| `air_hit_heavy` | **14** | Launched crumple. Body folds at hips and shoulders, ragdoll arc. Never a stiff horizontal board. |
| `air_tumble` | **14**, loop | Falling ragdoll loop. Arms, legs, and head flop out of phase. Face RIGHT. Do not reuse knockout. |
| `knockout` | 1 now / generate **16** | Grounded fall and settle only. Airborne hits use air_hit_* / air_tumble. No getup |
| `chase` | **16** | Homing approach dash after a launcher |
| `crash` | **16** | Crash Grab — committed grab lunge |
| `exchange` | **16** | Guard-cancel vanish / swap |
| `reflect` | **16** | Projectile turn / reflect gesture |
| `surge` | **16** | Comeback flash, glow, power-up pose |
| `intro` | **6** | Round-start pose / taunt. Kit taunt0 or a custom mix in Sprite Studio |
| `air_parry` | **8** | Airborne coat-brace, knees tucked, catch, reset. No opponent. |
| `throw` | **16** | Coat-wrap clinch, smear-roll, toss them the stick way. No opponent body. Input **L+K / X+A**. Stick aims left / right / up. |
| `grabbed` | **14** | Hauled by the wet coat, drips hanging, startled mural. |
| `thrown` | **14** | Ink-trail tumble, facing right. |
| `thrown_up` | **14** | Lofted like a flung splash. |
| `parry_stun` | **8** | Hands open, paint-shock, not dizzy. |

## Regular specials (6)

| Move | Command | Clip | Kind | Frames | Damage | What to draw |
| --- | --- | --- | --- | --- | --- | --- |
| **Tag Slash** | `236L` | `tag_slash` | strike | 6/5/16 · **20 cels** | — | One arm redraws into a long wet-paint blade. |
| **Drip Trip** | `214K` | `drip_trip` | strike | 6/5/16 · **20 cels** | — | Crawling ink puddle along the floor for a low knockdown. |
| **Paste-Up Pounce** | `236K` | `paste_up_pounce` | divekick | 6/5/16 · **20 cels** | — | Folds into a paper poster, glides, unfolds into an overhead strike. |
| **Wildstyle Rise** | `623H` | `wildstyle_rise` | rising | 7/8/20 · **20 cels** | — | Erupts upward as interlocking graffiti letters — no readable words. |
| **Wallfade** | `22M` | `wallfade` | teleport | 8/0/16 · **20 cels** | — | Flattens into a surface and emerges from another painted mark. Same root. |
| **Fresh-Coat Counter** | `214M` | `fresh_coat_counter` | parry | 1/12/18 · **20 cels** | — | Absorbs a strike into wet paint. No opponent. |

**Style super steps (Wildstyle, 500 meter):** Tag Slash → Wallfade → Wildstyle Rise. Those steps must stay visually distinct so a chained style reads as different actions.

## Supers + finisher

| Move | Command | Clip | Kind | Frames | Damage | What to draw |
| --- | --- | --- | --- | --- | --- | --- |
| **Whole Car** | `236236L` | `whole_car` | projectile super | 12/8/22 · **24 cels** | — | Spectral graffiti subway car. No passengers. |
| **Blackbook Riot** | `214214L` | `blackbook_riot` | projectile super | 12/8/22 · **24 cels** | — | Animated wall/floor sketches as hazards. Abstract only. |
| **Last Piece** | `236236H` | `last_piece` | strike finisher | 32/12/10 · **24 cels** | — | Arena becomes a living mural, then rips open. No victim portrait. |

## Separate FX (not on the character sheet)

No separate FX clips are authored in the live fighter JSON. Keep projectile / aura / finisher effects contained in the character cels, or generate them later as their own transparent sheets.

---

# How to generate each move

Master prompt (prepend to every clip):

```text
Use case: stylized-concept. Production 2D fighting-game sprite cels for INKWRAITH.
The attached image is the exact character identity and costume; preserve face and all design features.
Subject is the SAME nonhuman living graffiti spirit: black liquid ink, ultraviolet spray, torn poster layers, dripping calligraphy, constantly redrawn mask-like face. No machinery, no robot parts, no ordinary human skin.
Premium crisp detailed cel-shaded anime game artwork. Face RIGHT. 512x512 feel, feet on a fixed ground line
(origin x=50% width, ground ~82% height). Same body scale in every cel. Transparent alpha, no background,
no floor, no shadow, no text, no opponent, no extra solid people. Whole figure + costume + FX fully inside
the cell. Every cel is a new solid pose, not a blur or crossfade.
```

Then append **one** ACTION line:

Shared system standby (generate these too):
- **2M / uppercut (20):** `Wet-paint rise: pool, ink-fist uppercut, hang in the splash so it can keep the air drip.`
- **Throw / throw (16):** `Coat-wrap clinch, smear-roll, toss them the stick way. No opponent body.`
- **grabbed (14):** `Hauled by the wet coat, drips hanging, startled mural.`
- **thrown (14):** `Ink-trail tumble, facing right.`
- **thrown_up (14):** `Lofted like a flung splash.`
- **air_hit_light (8):** `Airborne light pop. Ink-trail tumble, facing right. Limbs loose and folding. Not a stand-flinch. Not knockout.`
- **air_hit_heavy (14):** `Launched crumple. Ink-trail tumble, facing right. Body folds; ragdoll arc; never a stiff horizontal board.`
- **air_tumble (14):** `Falling ragdoll loop. Ink-trail tumble, facing right. Limbs flop out of phase. Do not reuse knockout.`
- **air_parry (8):** `Airborne coat-brace, knees tucked, catch, reset. No opponent.`
- **parry_stun (8):** `Hands open, paint-shock, not dizzy.`
- **jump_forward (14):** `Crouch, peel-rise, land, guard. Diagonal forward jump per ANIMATION_BIBLE Jump arcs: crouch takeoff leaning forward with legs trailing, tuck, draw a full 360° front somersault at the apex in four distinct poses (the game never rotates the PNG), open out, fall, land with legs forward and torso leaning back, compress, recover to guard. Costume, hair, weapons, and props trail the flip. Face RIGHT every cel.`
- **jump_backward (14):** `Crouch, peel-rise, land, guard. Diagonal back jump per ANIMATION_BIBLE Jump arcs: takeoff leaning back with legs thrown forward while still facing right at the opponent, tuck, draw a full 360° backflip at the apex in four distinct poses, open out, fall, skid-brace landing, recover. Never turn to face left.`

Existing kit:

- **5L / light_quick (8):** `short wet-paint jab.`
- **5L2 / light_b (8):** `opposite-shoulder cross. Different smear and hip.`
- **5L3 / light_c (8):** `wide hook ender. Bigger swing, not a jab copy.`
- **5M / elbow (14):** `rising close ink elbow.`
- **5K / heavy_b (14):** `hip-driven standing kick. This is a kick, never a punch.`
- **5H / heavy_normal (20):** `committed heavy paint-blade smash.`
- **2L (8):** `crouch light: low ink jab.`
- **2K (14):** `grounded trip sweep along the floor line.`
- **2H (20):** `crouch heavy: low rising smear that lifts, not a sweep.`
- **j.L / j.M / j.H / j.K:** `four different airborne painted poses. j.K is a kick. Still not human skin.`
- **Tag Slash (20):** `arm redraws into a long wet-paint blade.`
- **Drip Trip (20):** `crawling floor ink puddle.`
- **Paste-Up Pounce (20):** `fold into a poster, glide, unfold overhead.`
- **Wildstyle Rise (20):** `erupt as interlocking letters; no readable words.`
- **Wallfade (20):** `flatten into a surface and emerge; one body per cel.`
- **Fresh-Coat Counter (20):** `absorb into wet paint. No opponent.`
- **Whole Car (24):** `spectral graffiti subway car; no passengers.`
- **Blackbook Riot (24):** `animated wall/floor sketches; abstract only.`
- **Last Piece (24):** `living mural rips open; no victim portrait.`

---

# Combo context (why some poses must look cancelable)

These are its live named routes. Art does not need to show the combo, but recoveries should return to a stance that can dash or cancel:

1. Wet-Ink Starter — `2L > 5L > 5H xx [Tag Slash]`
2. Dripline Knockdown — `[Drip Trip] > 66 > 2L > 5H`
3. Paste-Up Overhead — `2L > 5H xx [Paste-Up Pounce] > j.H`
4. Wildstyle Launcher — `2H xx [Wildstyle Rise] > j.H > [Tag Slash]`
5. Wallfade Cross-Mural — `j.H > 5L xx [Wallfade] > 6L > [Drip Trip]`
6. Fresh-Coat Reversal — `[Fresh-Coat Counter] > 5H xx [Tag Slash]`
7. Paper-and-Paint Relay — `[Paste-Up Pounce] (hit) > 2L xx [Drip Trip] > 66 > 5H`
8. Whole-Car Collision — `5L > 5H xx SP-[Whole Car]`
9. Blackbook Setup — `2L > 5H xx SP-[Blackbook Riot]`
10. Last Piece Finale — `[Wallfade] > 6L > 5H xx ULT-[Last Piece]`
11. Uppercut Climb — `2M (Down+Y) > jump-cancel > j.L > j.H`

---

# Do not generate

- Human anatomy with painted skin
- Robot parts or machinery
- Readable tags or English words
- Sharing one punch sheet across 5L / 5L2 / 5L3 / 5M / air lights
- Colored backdrop, ground plane, drop shadow, watermark, labels, grid lines
