# SYNDICATE — Slipnote sprite brief

You are generating **production 2D fighting-game animation cels**, not concept art and not a comic page. This game is a **3D arena fighter** (Power Stone movement, Mortal Kombat links, Tenkaichi flash) that draws each fighter as a **camera-facing 2D sprite**. The sprite must read as an ink stick-figure paper trickster from a **side-view fighting-game camera**.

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
- **Teleport / parry / buff** — no opponent in the art. Show only Slipnote and contained FX.

Do **not** draw the opponent, hit sparks on a victim, blood, text, HUD, floor, or a background. Hurtboxes are authored later from the PNG alpha. The red bandana stays on in every cel, including hitstun and knockout.

## Hard production rules

| Rule | Value |
| --- | --- |
| Canvas | **512×512 PNG**, real transparent alpha |
| Feet origin | **x = 256, y = 430** (ground line). Do not recenter per pose |
| Standing height | Crown sits near **idle_top 320**. The fighter does not grow or shrink |
| Facing | **Always face RIGHT** |
| Style | Clean **ink stick-figure** game art. Same identity, same bandana, every cel |
| FX palette | Off-white paper, ink black, bandana red `#c41c30`. No rainbow soup |
| Bandana | Cowboy-style wrap over nose and mouth, knot at the back, two tails. **He is not a cowboy** — no hat, holster, star, spurs, lasso, or boots |
| Spacing | Whole body + bandana + paper stay inside the cell. ~15% empty margin. No cropped soles |
| Cel quality | Every extra frame is a **new solid pose**. No optical-flow morphs, no ghost doubles, no motion-blur smears as a substitute for a pose |

**Cel budgets (current engine bible, use these, not the old 4–8 pack counts):**

| Class | Cels | Clips |
| --- | --- | --- |
| Quick | **8** | lights, 2L, j.L, both blocks |
| Medium | **14** | 5M, 5K, 2K, j.M, j.K |
| Long | **20** | heavies, all 6 regular specials, Y steps |
| Super / finisher | **24** | Paper Storm, Manila Bind, Thousand Folds |
| System | **16** | Chase, Crash Grab, Exchange, Reflect, Surge, Throw |

## Character lock — Slipnote

- **Identity:** Ink-black stick-figure man. Anonymous paper trickster.
- **Stats:** STR 2 / SPD 5 / DEF 2 / TECH 5. Paper Trickster / Mixup Zoner
- **Face:** Round ink head. Pair of white slit eyes. Red bandana covering the nose and mouth like a cowboy wrap, tied behind the skull with two hanging tails. No other facial features.
- **Costume:** None. Bare stick limbs. Small dark oval feet. Always carrying at least one sheet of paper.
- **Idle:** Guarded stick stance, one sheet in the lead hand, one sheet tucked at the hip. Bandana tails drift.
- **Reference:** `tools/ai_ground/slipnote.png`. If a reference image is attached, that silhouette and bandana win.
- Paper stays contained. No readable writing on the sheets. No cowboy props.

---

# CURRENT LIVE MOVESET

Notation: `5` stand, `2` crouch, `j` jump, `6` forward, `4` back, `66` dash. `L M H K` = light / medium / heavy / kick. `236` QCF, `214` QCB, `623` DP. Numbers are **startup / active / recovery** from the live fighter JSON. Copy them. Do not invent, round, or rewrite those ticks.

## Stance / locomotion

| Clip | Cels now | Pose |
| --- | --- | --- |
| `idle` | 8 | Guarded stick loop; bandana tails; paper in both hands |
| `select` | 8 | Showcase loop. Same fighter, paper airplane flourish for the camera |
| `walk_forward` | 6 | In-place forward walk, facing right, paper ticking with the lead hand |
| `walk_backward` | 6 | Retreat left, still facing right, paper held as a small shield |
| `run` | 6 | Faster sprint cycle, same facing, sheets streaming |
| `crouch` | 8 | Compact crouch, paper low, bandana still covering the face |
| `jump` | 6 | Crouch, spring, apex, descend, land, guard. Paper airplane at apex. **Exactly 6 cels:** 1 crouch load, 2 takeoff, 3 apex, 4 descend, 5 landing compression, 6 recover. The engine plays cels 5-6 on touchdown, so they must be planted-feet poses. |
| `jump_forward` | 14 | Forward jump (up + forward). Rise body-forward with legs trailing, tuck, **drawn** full front flip at the apex (four ~90° poses — never rotate the PNG), open out, braking landing (legs forward, torso back), recover. **14 cels.** Face RIGHT. See ANIMATION_BIBLE § Jump arcs. |
| `jump_backward` | 14 | Back jump (up + back). Rise body-back with legs forward while still facing the opponent, tuck, **drawn** full backflip at the apex (four ~90° poses), open out, settling landing, recover. **14 cels.** Face RIGHT every cel. See ANIMATION_BIBLE § Jump arcs. |
| `dash` | 6 | Forward burst wrapped in a sheet, brake, recover |
| `charge` | 6 | Papers orbit the body while he leans in |
| `teleport` | 6 | Flatten into a page and step forward (system blink; not Page Skip) |
| `counter_parry` | 6 | Paper-fan guard brace. No opponent |
| `air_parry` | 8 | Airborne paper-fan brace, knees tucked. No opponent |
| `intro` | 6 | Crouch, stand, toss a paper airplane. Bandana on |

## Normals — unique button families

| Input | Clip | Frames | Level | Pose the art must show |
| --- | --- | --- | --- | --- |
| **5L** | `light_quick` | 3/2/9 · **8 cels** | mid | Short straight paper-edge jab. Lead (right) arm. |
| **5L2** | `light_b` | 5/4/8 · **8 cels** | mid | Opposite-shoulder cross with the back hand and a sheet. Not the jab. |
| **5L3** | `light_c` | 6/3/11 · **8 cels** | mid | Wide hook, paper slashing a long arc. Bigger than 5L/5L2. |
| **5M** | `elbow` | 6/4/12 · **14 cels** | mid | Rising close elbow, paper fan opening at the joint. |
| **5K** | `heavy_b` | 9/5/14 · **14 cels** | mid | Hip-driven kick. A sheet tags the shin. This is a kick, never a punch. |
| **5H** | `heavy_normal` | 9/6/14 · **20 cels** | mid | Committed heavy: wind the sheet back, full-body ink blow. |
| **2L** | `crouch_light` | 3/2/9 · **8 cels** | **low** | Low paper jab from crouch along the thigh line. |
| **2K** | `low_sweep` | 6/5/11 · **14 cels** | **low** | Grounded trip; sheets scrape the floor line. |
| **2H** | `crouch_heavy` | 9/6/17 · **20 cels** | mid | Low rising heavy from crouch. Launcher-ish, not a sweep. |
| **2M / Down+Y** | `uppercut` | 7/4/18 · **20 cels** | mid | Crouch, paper-blade skyward, apex hover so he can jump-cancel into air buttons. |
| **j.L** | `air_l` | 3/9/9 · **8 cels** | high | Air paper jab. Distinct from the other three air attacks. |
| **j.M** | `air_m` | 6/9/17 · **14 cels** | high | Air cross / medium with the other hand. |
| **j.H** | `air_h` | 9/9/13 · **20 cels** | high | Biggest air paper swing. |
| **j.K** | `air_k` | 6/9/11 · **14 cels** | high | Air kick. Hip/leg driven, sheet on the shin. |

## Blocks / reactions / system

| Clip | Cels | Pose |
| --- | --- | --- |
| `stand_block` | **8**, loop | High paper-fan guard, slight lean back. Not a freeze of idle |
| `crouch_block` | **8**, loop | Compact low paper-fan from crouch. **Do not reuse stand-block frames** |
| `light_hit_reaction` | **8** | Small flinch, half step, regain guard |
| `heavy_hit_reaction` | **14** | Strong stagger, catch balance, guard |
| `air_hit_light` | **8** | Airborne light pop. Limbs loose and folding, feet off the ground line. Not a stand-flinch. Not knockout. |
| `air_hit_heavy` | **14** | Launched crumple. Body folds at hips and shoulders, ragdoll arc. Never a stiff horizontal board. |
| `air_tumble` | **14**, loop | Falling ragdoll loop. Arms, legs, and head flop out of phase. Face RIGHT. Do not reuse knockout. |
| `knockout` | **16** | Grounded fall and settle only. Airborne hits use air_hit_* / air_tumble. Bandana stays on. No getup |
| `chase` | **16** | Homing approach, paper airplane lead |
| `crash` | **16** | Crash Grab — committed sheet-lunge |
| `exchange` | **16** | Fold into a page and swap sides |
| `reflect` | **16** | Paper-fan turn / reflect gesture |
| `surge` | **16** | Comeback flash, orbiting sheets, power-up pose |
| `throw` | **16** | Collar-tilt with a folded page, toss the way the stick points. No opponent body. Input **L+K / X+A** |
| `grabbed` | **14** | Bandana yanked taut, feet leaving the floor, hands reaching |
| `thrown` | **14** | Tumble, limbs loose, facing right, loose sheets |
| `thrown_up` | **14** | Launched straight up, compact then stretch |
| `parry_stun` | **8** | Hands pop open, sheets drop, half-step surprise. Not a dizzy swirl |

## Regular specials (6)

| Move | Command | Clip | Kind | Frames | Damage | What to draw |
| --- | --- | --- | --- | --- | --- | --- |
| **Paper Cut** | `236L` | `paper_cut` | strike | 6/5/18 · **20 cels** | 75 | Wide paper-edge slash. Sheet is a blade, body stays whole. |
| **Sheet Dash** | `66M` | `sheet_dash` | dash | 5/8/15 · **20 cels** | 61 | Forward slide wrapped in a page. Low profile. |
| **Fold Guard** | `214M` | `fold_guard` | parry | 5/12/18 · **20 cels** | 0 | Opening paper fan. No opponent. |
| **Origami Rise** | `623H` | `origami_rise` | rising | 7/7/22 · **20 cels** | 84 | Crouch, folded crane / blade skyward, launch. |
| **Page Skip** | `22M` | `page_skip` | teleport | 10/7/28 · **20 cels** | 54 | Flatten into a sheet and reform a step forward. One body per cel. |
| **Ream Sweep** | `214K` | `ream_sweep` | strike | 8/6/24 · **20 cels** | 75 | Low fan of pages along the floor line. |

**Style super steps (Page Storm, 500 meter):** Page Skip → Paper Cut → Origami Rise. Those steps must stay visually distinct so a chained style reads as different actions.

## Supers + finisher

| Move | Command | Clip | Kind | Frames | Damage | What to draw |
| --- | --- | --- | --- | --- | --- | --- |
| **Paper Storm** | `236236L` | `paper_storm` | projectile super | 12/6/23 · **24 cels** | 216 | Both arms out; a storm of blank sheets. No victim. |
| **Manila Bind** | `214214L` | `manila_bind` | projectile super | 20/6/21 · **24 cels** | 216 | Giant folder snaps shut in front of him. No victim. |
| **Thousand Folds** | `236236H` | `thousand_folds` | strike finisher | 38/12/9 · **24 cels** | 394 | Body haloed in folding pages that collapse inward. No opponent trapped in the art. |

## Separate FX (not on the character sheet)

- **paper_projectile** — Single flying sheet / paper airplane, 8 cels. No body.
- **paper_cut_slash** — Thin paper-edge slash, 8 cels.
- **origami_crane** — Small folded crane, 8 cels.
- **folder_snap** — Manila folder closing, 8 cels.
- **paper_storm_burst** — Burst of loose pages, 8 cels.

---

# How to generate each move

Master prompt (prepend to every clip):

```text
Use case: stylized-concept. Production 2D fighting-game sprite cels for SLIPNOTE.
The attached image is the exact character identity; preserve the stick body, red bandana wrap, and paper sheets.
Subject is the SAME ink-black stick-figure man: round head, white slit eyes, red bandana covering nose and mouth with a back knot and two tails, bare stick limbs, small dark oval feet, off-white paper sheets.
He is NOT a cowboy. No hat, holster, star, spurs, lasso, or boots.
Clean crisp stick-figure game artwork. Face RIGHT. 512x512 feel, feet on a fixed ground line
(origin x=50% width, ground ~82% height). Same body scale in every cel. Transparent alpha, no background,
no floor, no shadow, no text, no opponent, no extra solid people. Whole figure + bandana + paper fully inside
the cell. Every cel is a new solid pose, not a blur or crossfade.
```

Then append **one** ACTION line:

Shared system standby (generate these too):
- **2M / uppercut (20):** `Crouch, paper-blade skyward, apex hover so he can jump-cancel into air buttons.`
- **Throw / throw (16):** `Collar-tilt with a folded page, toss the way the stick points. No opponent body.`
- **grabbed (14):** `Bandana yanked taut, feet leaving the floor, hands reaching.`
- **thrown (14):** `Tumble, limbs loose, facing right, loose sheets.`
- **thrown_up (14):** `Launched straight up, compact then stretch.`
- **air_hit_light (8):** `Airborne light pop. Tumble, limbs loose, facing right, loose sheets. Limbs loose and folding. Not a stand-flinch. Not knockout.`
- **air_hit_heavy (14):** `Launched crumple. Tumble, limbs loose, facing right, loose sheets. Body folds; ragdoll arc; never a stiff horizontal board.`
- **air_tumble (14):** `Falling ragdoll loop. Tumble, limbs loose, facing right, loose sheets. Limbs flop out of phase. Do not reuse knockout.`
- **air_parry (8):** `Airborne paper-fan brace, knees tucked, catch, reset. No opponent.`
- **parry_stun (8):** `Hands pop open, sheets drop, half-step surprise. Not a dizzy swirl.`
- **jump_forward (14):** `Crouch, spring, apex, descend, land, guard. Diagonal forward jump per ANIMATION_BIBLE Jump arcs: crouch takeoff leaning forward with legs trailing, tuck, draw a full 360° front somersault at the apex in four distinct poses (the game never rotates the PNG), open out, fall, land with legs forward and torso leaning back, compress, recover to guard. Costume, hair, weapons, and props trail the flip. Face RIGHT every cel.`
- **jump_backward (14):** `Crouch, spring, apex, descend, land, guard. Diagonal back jump per ANIMATION_BIBLE Jump arcs: takeoff leaning back with legs thrown forward while still facing right at the opponent, tuck, draw a full 360° backflip at the apex in four distinct poses, open out, fall, skid-brace landing, recover. Never turn to face left.`

Existing kit:

- **5L / light_quick (8):** `fast paper-edge jab: guard, extend, contact, retract; short straight.`
- **5L2 / light_b (8):** `opposite-shoulder cross with a sheet. Different hand and hip from the jab.`
- **5L3 / light_c (8):** `wide arc hook, paper slashing. Bigger swing, not a jab copy.`
- **5M / elbow (14):** `rising close elbow, paper fan at the joint.`
- **5K / heavy_b (14):** `hip-driven standing kick with a sheet on the shin. This is a kick, never a punch.`
- **5H / heavy_normal (20):** `committed heavy: wind the sheet back, full-body ink blow.`
- **2L (8):** `crouch light: low paper jab from a compact crouch.`
- **2K (14):** `grounded trip sweep, sheets along the floor line.`
- **2H (20):** `crouch heavy: low rising blow that lifts, not a sweep.`
- **j.L / j.M / j.H / j.K:** `four different airborne poses. j.K is a kick. j.H is the biggest.`
- **Paper Cut (20):** `wide paper-edge slash; recover to guard.`
- **Sheet Dash (20):** `low forward slide wrapped in a page, brake, recover.`
- **Fold Guard (20):** `opening paper fan, catch, reset. No opponent.`
- **Origami Rise (20):** `crouch, folded blade skyward, fully extended, land, guard.`
- **Page Skip (20):** `flatten into a sheet and reform a short step forward; one body per cel.`
- **Ream Sweep (20):** `low fan of pages along the floor line.`
- **Paper Storm (24):** `arms out, storm of blank sheets; no victim.`
- **Manila Bind (24):** `giant folder snaps shut; no victim.`
- **Thousand Folds (24):** `halo of folding pages collapsing inward; no opponent, no readable text.`

---

# Combo context (why some poses must look cancelable)

These are his live named routes. Art does not need to show the combo, but recoveries should return to a stance that can dash or cancel:

1. Paper Pop — `2L > 5L > 5H xx [Paper Cut]`
2. Fold Skip — `66 > 6L > 5H xx [Sheet Dash] > 2L xx [Ream Sweep]`
3. Fan Buffer — `[Fold Guard] > 66 > 5H xx [Origami Rise]`
4. Crane Launcher — `2H xx [Origami Rise] > j.H > j.L`
5. Page Cross — `j.H > 5L > 5H xx [Page Skip] > 2L`
6. Floor Ream — `44 > 2L > 5L xx [Ream Sweep] > 66 > 5H`
7. Slide Cut — `[Sheet Dash] > 5L > 5H xx [Paper Cut]`
8. Storm Payload — `2L > 5H xx SP-[Paper Storm]`
9. Bind Screen — `j.L > 5L > 5H xx SP-[Manila Bind]`
10. Thousand Fold Lock — `2L > 5L > 5H xx ULT-[Thousand Folds]`
11. Uppercut Climb — `2M (Down+Y) > jump-cancel > j.L > j.H`

---

# Do not generate

- A cowboy, outlaw, or western gunfighter
- Removing the bandana, or generating a detailed human face
- A hat, holster, sheriff star, spurs, lasso, or cowboy boots
- Readable writing, stamps, or logos on the paper
- Sharing one punch sheet across 5L / 5L2 / 5L3 / 5M / air lights
- Colored backdrop, ground plane, drop shadow, watermark, labels, grid lines
