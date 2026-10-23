# SYNDICATE — Sauce Boss sprite brief

You are generating **production 2D fighting-game animation cels**, not concept art and not a comic page. This game is a **3D arena fighter** (Power Stone movement, Mortal Kombat links, Tenkaichi flash) that draws each fighter as a **camera-facing 2D sprite**. The sprite must read as a mountainous street-chef grappler from a **side-view fighting-game camera**.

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
- **Teleport / parry / buff** — no opponent in the art. Show only Sauce Boss and contained FX.

Do **not** draw the opponent, hit sparks on a victim, blood, text, HUD, floor, or a background. Hurtboxes are authored later from the PNG alpha. Chef hat and stained apron stay on in every cel, including hitstun and knockout.

## Hard production rules

| Rule | Value |
| --- | --- |
| Canvas | **512×512 PNG**, real transparent alpha |
| Feet origin | **x = 256, y = 430** (ground line). Do not recenter per pose |
| Standing height | Crown sits near **idle_top 320**. The fighter does not grow or shrink |
| Facing | **Always face RIGHT** |
| Style | Premium crisp **cel-shaded anime game** art. Same identity, same costume, every cel |
| FX palette | Crimson / cream / sauce-red / iron. No neon rainbow soup |
| Hair / silhouette | Dark wavy hair stays under the chef hat. Hat never flies off |
| Spacing | Whole body + costume + FX stay inside the cell. ~15% empty margin. No cropped soles |
| Cel quality | Every extra frame is a **new solid pose**. No optical-flow morphs, no ghost doubles, no motion-blur smears as a substitute for a pose |

**Cel budgets (current engine bible, use these, not the old 4–8 pack counts):**

| Class | Cels | Clips |
| --- | --- | --- |
| Quick | **8** | lights, 2L, j.L, both blocks |
| Medium | **14** | 5M, 5K, 2K, j.M, j.K |
| Long | **20** | heavies, all 6 regular specials, Y-style steps |
| Super / finisher | **24** | The Feast, Heavy Market, The Masterpiece |
| System | **16** | Chase, Crash Grab, Exchange, Reflect, Surge |

## Character lock — Sauce Boss

- **Identity:** White Italian-American man. Towering heavy grappler.
- **Stats:** STR 4 / SPD 2 / DEF 4 / TECH 3. Heavy grappler
- **Face:** Fair ruddy skin, dark wavy hair, heavy dark beard.
- **Costume:** Tall crimson chef hat, sauce-stained white apron, black shirt, dark pants, heavy brown work boots.
- **Idle:** Wide kitchen-ready guard. Apron hangs. Hat stays tall. Hands look like they just left a prep table.
- **Reference:** `tools/ai_ground/sauce_boss.jpg` (plus air/crouch refs if attached). If a reference image is attached, that face and costume win.
- Huge body. Kitchen props stay contained. No opponent in grabs.

---

# CURRENT LIVE MOVESET

Notation: `5` stand, `2` crouch, `j` jump, `6` forward, `4` back, `66` dash. `L M H K` = light / medium / heavy / kick. `236` QCF, `214` QCB, `623` DP. Numbers are **startup / active / recovery** from the live fighter JSON. Copy them. Do not invent, round, or rewrite those ticks.

## Stance / locomotion (already have art; regenerate only if asked)

| Clip | Cels now | Pose |
| --- | --- | --- |
| `idle` | 6 | Wide kitchen-ready guard; apron hang, hat tall |
| `select` | 8 | Character-select showcase loop. Same fighter, slightly more posed for the camera than idle. |
| `walk_forward` | 8 | Heavy chef walk right, apron swing |
| `walk_backward` | 8 | Guarded retreat, still facing right |
| `run` | 8 | Pounding run, hat stays on |
| `crouch` | 4 | Compact crouch, hat still reads tall |
| `jump` | 6 | Heavy crouch, push, short hop, land, guard. **Exactly 6 cels:** 1 crouch load, 2 takeoff, 3 apex, 4 descend, 5 landing compression, 6 recover. The engine plays cels 5-6 on touchdown, so they must be planted-feet poses. |
| `jump_forward` | 14 | Forward jump (up + forward). Rise body-forward with legs trailing, tuck, **drawn** full front flip at the apex (four ~90° poses — never rotate the PNG), open out, braking landing (legs forward, torso back), recover. **14 cels.** Face RIGHT. See ANIMATION_BIBLE § Jump arcs. |
| `jump_backward` | 14 | Back jump (up + back). Rise body-back with legs forward while still facing the opponent, tuck, **drawn** full backflip at the apex (four ~90° poses), open out, settling landing, recover. **14 cels.** Face RIGHT every cel. See ANIMATION_BIBLE § Jump arcs. |
| `dash` | 6 | Shoulder-first kitchen dash, brake, recover |
| `charge` | 6 | Forward platter-pressure lean |
| `teleport` | 6 | Generic steam vanish (system; not Smoke Screen) |
| `counter_parry` | 6 | Generic catch stance (system; Order Up is the named version) |

Generate missing or short locomotion to a readable loop. Do not change his scale.

## Normals — unique button families

| Input | Clip | Frames | Level | Pose the art must show |
| --- | --- | --- | --- | --- |
| **5L** | `light_quick` | 4/4/8 · **8 cels** | mid | Open-palm kitchen slap. Short and meaty. |
| **5L2** | `light_b` | 4/4/8 · **8 cels** | mid | Opposite-shoulder slap / cross. Other hand, other hip. |
| **5L3** | `light_c` | 6/5/11 · **8 cels** | mid | Wide hook ender. Bigger swing than 5L/5L2. |
| **5M** | `elbow` | — · **14 cels** | mid | Rising close elbow. Compact in-fighting. |
| **5K** | `heavy_b` | 9/5/15 · **14 cels** | mid | Hip-driven kick. This is a kick, never a punch. |
| **5H** | `heavy_normal` | 13/6/13 · **20 cels** | mid | Committed heavy palm / cleaver-arm smash. |
| **2L** | `crouch_light` | 4/4/8 · **8 cels** | **low** | Low slap from crouch. |
| **2K** | `low_sweep` | 9/5/11 · **14 cels** | **low** | Grounded trip / sweep along the floor line. |
| **2H** | `crouch_heavy` | 13/6/13 · **20 cels** | mid | Low rising heavy from crouch. Launcher-ish, not a sweep. |
| **2M / Down+Y** | `uppercut` | 7/4/18 · **20 cels** | mid | Kitchen-rise haymaker: dip, ladle-arm uppercut, hang over the stove-line so he can chase in the air. |
| **j.L** | `air_l` | 4/9/8 · **8 cels** | high | Air jab. Distinct from the other three air attacks. |
| **j.M** | `air_m` | 9/9/12 · **14 cels** | high | Air cross / medium. |
| **j.H** | `air_h` | 9/9/13 · **20 cels** | high | Air heavy. Biggest air swing. |
| **j.K** | `air_k` | 6/9/11 · **14 cels** | high | Air kick. Hip/leg driven, not a punch. |

## Blocks / reactions / system

| Clip | Cels | Pose |
| --- | --- | --- |
| `stand_block` | **8**, loop | High guard, slight lean back. Not a freeze of idle |
| `crouch_block` | **8**, loop | Compact low guard from crouch. **Do not reuse stand-block frames** |
| `light_hit_reaction` | 4 now / generate **8** | Small flinch, half step, regain guard |
| `heavy_hit_reaction` | 8 now / generate **14** | Strong stagger, catch balance, guard |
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
| `air_parry` | **8** | Airborne pan-guard brace, knees tucked, catch, reset. No opponent. |
| `throw` | **16** | Apron-clinch, barrel-roll like a dough toss, dump them the stick way. No opponent body. Input **L+K / X+A**. Stick aims left / right / up. |
| `grabbed` | **14** | Lifted by the apron strings, legs kicking, chef shock. |
| `thrown` | **14** | Flour-dust tumble, limbs loose, facing right. |
| `thrown_up` | **14** | Tossed like pizza dough, arms and legs splayed up. |
| `parry_stun` | **8** | Hands fly off the skillet, mouth open, one-second kitchen surprise. |

## Regular specials (6)

| Move | Command | Clip | Kind | Frames | Damage | What to draw |
| --- | --- | --- | --- | --- | --- | --- |
| **Tenderizer** | `236L` | `tenderizer` | strike | 14/7/19 · **20 cels** | 84 | Rapid open-palm chest slaps. Multiple hit poses, one body. |
| **Platter Slide** | `236H` | `platter_slide` | dash | 10/5/15 · **20 cels** | 68 | Low-profile charge on a giant silver serving tray. |
| **Cleaver Sweep** | `214K` | `cleaver_sweep` | strike | 14/7/19 · **20 cels** | 84 | Heavy low kick / cleaver-low that targets the shins. |
| **Kitchen Rise** | `214L` | `kitchen_rise` | grab | 14/7/19 · **20 cels** | 127 | Lifting choke-slam pose. No opponent body — show the lift. |
| **Smoke Screen** | `236K` | `smoke_screen` | teleport | 16/7/26 · **20 cels** | 61 | Vanish inside a puff of cooking steam. Same root. |
| **Order Up** | `214H` | `order_up` | parry | 10/14/20 · **20 cels** | 0 | Ticket-window catch / counter stance. No opponent. |

**Style super steps (Chef's Special, 500 meter):** Platter Slide → Tenderizer → Cleaver Sweep. Those steps must stay visually distinct so a chained style reads as different actions.

## Supers + finisher

| Move | Command | Clip | Kind | Frames | Damage | What to draw |
| --- | --- | --- | --- | --- | --- | --- |
| **The Feast** | `236236L` | `the_feast` | grab super | 30/10/20 · **24 cels** | 275 | Command-grab into a dining-table slam. Table yes, victim no. |
| **Heavy Market** | `214214L` | `heavy_market` | projectile super | 27/9/19 · **24 cels** | 243 | Enormous cheese wheel rolls as a slow projectile. |
| **The Masterpiece** | `236236H` | `the_masterpiece` | strike finisher | 45/16/29 · **24 cels** | 445 | Giant roaring brick pizza oven erupts. No victim. |

## Separate FX (not on the character sheet)

No separate FX clips are authored in the live fighter JSON. Keep projectile / aura / finisher effects contained in the character cels, or generate them later as their own transparent sheets.

---

# How to generate each move

Master prompt (prepend to every clip):

```text
Use case: stylized-concept. Production 2D fighting-game sprite cels for SAUCE BOSS.
The attached image is the exact character identity and costume; preserve face and all design features.
Subject is the SAME towering white Italian-American male chef: fair ruddy skin, dark wavy hair, heavy dark beard, tall crimson chef hat, sauce-stained white apron, black shirt, dark pants, heavy brown work boots.
Premium crisp detailed cel-shaded anime game artwork. Face RIGHT. 512x512 feel, feet on a fixed ground line
(origin x=50% width, ground ~82% height). Same body scale in every cel. Transparent alpha, no background,
no floor, no shadow, no text, no opponent, no extra solid people. Whole figure + costume + FX fully inside
the cell. Every cel is a new solid pose, not a blur or crossfade.
```

Then append **one** ACTION line:

Shared system standby (generate these too):
- **2M / uppercut (20):** `Kitchen-rise haymaker: dip, ladle-arm uppercut, hang over the stove-line so he can chase in the air.`
- **Throw / throw (16):** `Apron-clinch, barrel-roll like a dough toss, dump them the stick way. No opponent body.`
- **grabbed (14):** `Lifted by the apron strings, legs kicking, chef shock.`
- **thrown (14):** `Flour-dust tumble, limbs loose, facing right.`
- **thrown_up (14):** `Tossed like pizza dough, arms and legs splayed up.`
- **air_hit_light (8):** `Airborne light pop. Flour-dust tumble, limbs loose, facing right. Limbs loose and folding. Not a stand-flinch. Not knockout.`
- **air_hit_heavy (14):** `Launched crumple. Flour-dust tumble, limbs loose, facing right. Body folds; ragdoll arc; never a stiff horizontal board.`
- **air_tumble (14):** `Falling ragdoll loop. Flour-dust tumble, limbs loose, facing right. Limbs flop out of phase. Do not reuse knockout.`
- **air_parry (8):** `Airborne pan-guard brace, knees tucked, catch, reset. No opponent.`
- **parry_stun (8):** `Hands fly off the skillet, mouth open, one-second kitchen surprise.`
- **jump_forward (14):** `Heavy crouch, push, short hop, land, guard. Diagonal forward jump per ANIMATION_BIBLE Jump arcs: crouch takeoff leaning forward with legs trailing, tuck, draw a full 360° front somersault at the apex in four distinct poses (the game never rotates the PNG), open out, fall, land with legs forward and torso leaning back, compress, recover to guard. Costume, hair, weapons, and props trail the flip. Face RIGHT every cel.`
- **jump_backward (14):** `Heavy crouch, push, short hop, land, guard. Diagonal back jump per ANIMATION_BIBLE Jump arcs: takeoff leaning back with legs thrown forward while still facing right at the opponent, tuck, draw a full 360° backflip at the apex in four distinct poses, open out, fall, skid-brace landing, recover. Never turn to face left.`

Existing kit:

- **5L / light_quick (8):** `meaty open-palm slap: guard, extend, contact, retract.`
- **5L2 / light_b (8):** `opposite-shoulder slap/cross. Different hand and hip.`
- **5L3 / light_c (8):** `wide hook ender. Bigger swing, not a slap copy.`
- **5M / elbow (14):** `rising close elbow. Compact in-fighting.`
- **5K / heavy_b (14):** `hip-driven standing kick. This is a kick, never a punch.`
- **5H / heavy_normal (20):** `committed heavy palm / cleaver-arm smash.`
- **2L (8):** `crouch light: low slap from a compact crouch.`
- **2K (14):** `grounded trip sweep along the floor line.`
- **2H (20):** `crouch heavy: low rising smash that lifts, not a sweep.`
- **j.L / j.M / j.H / j.K:** `four different airborne poses. j.K is a kick. Hat stays on.`
- **Tenderizer (20):** `rapid open-palm chest slaps, recover to guard.`
- **Platter Slide (20):** `low charge on a giant silver tray, brake, recover.`
- **Cleaver Sweep (20):** `heavy shin-level kick / cleaver-low.`
- **Kitchen Rise (20):** `lifting choke-slam pose; no opponent body.`
- **Smoke Screen (20):** `vanish in cooking steam and reform; one body per cel.`
- **Order Up (20):** `ticket-window catch stance, reset. No opponent.`
- **The Feast (24):** `command-grab into a dining table; table yes, victim no.`
- **Heavy Market (24):** `roll an enormous cheese wheel; no victim.`
- **The Masterpiece (24):** `brick pizza oven erupts; no victim.`

---

# Combo context (why some poses must look cancelable)

These are his live named routes. Art does not need to show the combo, but recoveries should return to a stance that can dash or cancel:

1. Tenderizer Tasting — `2L > 5L > 5H xx [Tenderizer]`
2. Silver Platter Slide — `66 > [Platter Slide] > 5L > 5H xx [Cleaver Sweep]`
3. Kitchen Lift — `j.H > 5L > 5H xx [Kitchen Rise]`
4. Steam-Cross Special — `2L > 5H xx [Smoke Screen] > 6L > [Cleaver Sweep]`
5. Order Up Punish — `[Order Up] > 6H > [Kitchen Rise]`
6. Cleaver-to-Counter — `2L > 2L xx [Cleaver Sweep] > 66 > 5H`
7. Tray-to-Tenderizer — `j.L > 5L xx [Platter Slide] > 5H xx [Tenderizer]`
8. The Feast Course — `5L > 5H xx SP-[The Feast]`
9. Heavy Market Serve — `[Smoke Screen] > 5L > 5H xx SP-[Heavy Market]`
10. Masterpiece Service — `2L > 5H xx ULT-[The Masterpiece]`
11. Uppercut Climb — `2M (Down+Y) > jump-cancel > j.L > j.H`

---

# Do not generate

- Making him Black (he is the white Italian-American exception)
- A slim pretty-boy chef, or a clean unstained apron as the default
- Losing the crimson hat
- Drawing a victim inside Kitchen Rise / The Feast
- Sharing one punch sheet across 5L / 5L2 / 5L3 / 5M / air lights
- Colored backdrop, ground plane, drop shadow, watermark, labels, grid lines
