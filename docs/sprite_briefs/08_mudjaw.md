# SYNDICATE — Mudjaw sprite brief

You are generating **production 2D fighting-game animation cels**, not concept art and not a comic page. This game is a **3D arena fighter** (Power Stone movement, Mortal Kombat links, Tenkaichi flash) that draws each fighter as a **camera-facing 2D sprite**. The sprite must read as a dirty swamp-bandit bruiser from a **side-view fighting-game camera**.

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
- **Teleport / parry / buff** — no opponent in the art. Show only Mudjaw and contained FX.

Do **not** draw the opponent, hit sparks on a victim, blood, text, HUD, floor, or a background. Hurtboxes are authored later from the PNG alpha. Straw hat and dripping neon-green mud stay in every cel, including hitstun and knockout.

## Hard production rules

| Rule | Value |
| --- | --- |
| Canvas | **512×512 PNG**, real transparent alpha |
| Feet origin | **x = 256, y = 430** (ground line). Do not recenter per pose |
| Standing height | Crown sits near **idle_top 320**. The fighter does not grow or shrink |
| Facing | **Always face RIGHT** |
| Style | Premium crisp **cel-shaded anime game** art. Same identity, same costume, every cel |
| FX palette | Camo brown / straw / neon-green mud. No neon rainbow soup |
| Hair / silhouette | Hat stays on. No clean salon haircut |
| Spacing | Whole body + costume + FX stay inside the cell. ~15% empty margin. No cropped soles |
| Cel quality | Every extra frame is a **new solid pose**. No optical-flow morphs, no ghost doubles, no motion-blur smears as a substitute for a pose |

**Cel budgets (current engine bible, use these, not the old 4–8 pack counts):**

| Class | Cels | Clips |
| --- | --- | --- |
| Quick | **8** | lights, 2L, j.L, both blocks |
| Medium | **14** | 5M, 5K, 2K, j.M, j.K |
| Long | **20** | heavies, all 6 regular specials, Y-style steps |
| Super / finisher | **24** | The Tunnel Vision, Bompano Blast, The Everglades |
| System | **16** | Chase, Crash Grab, Exchange, Reflect, Surge |

## Character lock — Mudjaw

- **Identity:** Lean weathered Black swamp bandit. Dirty fighting / bruiser.
- **Stats:** STR 4 / SPD 3 / DEF 2 / TECH 3. Dirty Fighting / Bruiser
- **Face:** Weathered brown skin under a tattered frayed straw sun hat.
- **Costume:** Dark camouflage heavy canvas overalls over a bare chest, heavy work boots dripping neon-green swamp mud.
- **Idle:** Crooked swamp-guard. Hat low. Mud drips off the boots. Hands look unclean on purpose.
- **Reference:** No ground ref in `tools/ai_ground/` yet. The identity lock below is law until you attach one.
- Mud and sickle stay contained. No opponent.

---

# CURRENT LIVE MOVESET

Notation: `5` stand, `2` crouch, `j` jump, `6` forward, `4` back, `66` dash. `L M H K` = light / medium / heavy / kick. `236` QCF, `214` QCB, `623` DP. Numbers are **startup / active / recovery** from the live fighter JSON. Copy them. Do not invent, round, or rewrite those ticks.

## Stance / locomotion (already have art; regenerate only if asked)

| Clip | Cels now | Pose |
| --- | --- | --- |
| `idle` | 6 | Crooked swamp-guard loop; mud drip, hat tilt |
| `select` | 8 | Character-select showcase loop. Same fighter, slightly more posed for the camera than idle. |
| `walk_forward` | 6 | Squelching walk right, boots heavy |
| `walk_backward` | 6 | Guarded retreat, still facing right |
| `run` | 6 | Erratic dirty run |
| `crouch` | 1 | Gator-low crouch, hat brim down |
| `jump` | 6 | Crouch, messy hop, land, guard. **Exactly 6 cels:** 1 crouch load, 2 takeoff, 3 apex, 4 descend, 5 landing compression, 6 recover. The engine plays cels 5-6 on touchdown, so they must be planted-feet poses. |
| `jump_forward` | 14 | Forward jump (up + forward). Rise body-forward with legs trailing, tuck, **drawn** full front flip at the apex (four ~90° poses — never rotate the PNG), open out, braking landing (legs forward, torso back), recover. **14 cels.** Face RIGHT. See ANIMATION_BIBLE § Jump arcs. |
| `jump_backward` | 14 | Back jump (up + back). Rise body-back with legs forward while still facing the opponent, tuck, **drawn** full backflip at the apex (four ~90° poses), open out, settling landing, recover. **14 cels.** Face RIGHT every cel. See ANIMATION_BIBLE § Jump arcs. |
| `dash` | 3 | Low dirty dash, mud spray, recover |
| `charge` | 6 | Forward boot-pressure lean |
| `teleport` | 4 | Generic mud-puddle vanish (system; not Swamp Warp) |
| `counter_parry` | 2 | Generic dirty brace (system; Voodoo Counter is the named version) |

Generate missing or short locomotion to a readable loop. Do not change his scale.

## Normals — unique button families

| Input | Clip | Frames | Level | Pose the art must show |
| --- | --- | --- | --- | --- |
| **5L** | `light_quick` | 4/3/10 · **8 cels** | mid | Dirty short jab / slap. |
| **5L2** | `light_b` | 4/3/10 · **8 cels** | mid | Opposite-shoulder cross. Other hand, other hip. |
| **5L3** | `light_c` | 5/4/12 · **8 cels** | mid | Wide hook ender. Bigger swing than 5L/5L2. |
| **5M** | `elbow` | 5/4/10 · **14 cels** | mid | Rising close elbow. |
| **5K** | `heavy_b` | 7/4/14 · **14 cels** | mid | Hip-driven kick. This is a kick, never a punch. |
| **5H** | `heavy_normal` | 10/5/16 · **20 cels** | mid | Committed heavy boot-assisted smash. |
| **2L** | `crouch_light` | 4/3/10 · **8 cels** | **low** | Low jab from crouch. |
| **2K** | `low_sweep` | 8/4/16 · **14 cels** | **low** | Grounded trip / sweep along the floor line. |
| **2H** | `crouch_heavy` | 10/4/18 · **20 cels** | mid | Low rising heavy from crouch. Launcher-ish, not a sweep. |
| **2M / Down+Y** | `uppercut` | 7/4/18 · **20 cels** | mid | Swamp rise: drop, gator-jaw uppercut from the mud, hang dripping so he can chase them up. |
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
| `air_parry` | **8** | Airborne slouch-brace, knees tucked, catch, reset. No opponent. |
| `throw` | **16** | Dirty clinch, roll in the muck, dump them the stick way. No opponent body. Input **L+K / X+A**. Stick aims left / right / up. |
| `grabbed` | **14** | Hauled up by the vest, boots kicking mud, snarl. |
| `thrown` | **14** | Mud-spray tumble, facing right. |
| `thrown_up` | **14** | Lofted like a caught fish, limbs loose. |
| `parry_stun` | **8** | Hands open, teeth bared in surprise, not dizzy. |

## Regular specials (6)

| Move | Command | Clip | Kind | Frames | Damage | What to draw |
| --- | --- | --- | --- | --- | --- | --- |
| **Mud Slap** | `236L` | `mud_slap` | strike | 6/5/16 · **20 cels** | — | Blinding pocket-sand / mud fling to the face line. |
| **Gator Crawl** | `66M` | `gator_crawl` | dash | 5/10/14 · **20 cels** | — | Belly-low dash that slides under highs. |
| **Heavy Boot** | `236H` | `heavy_boot` | strike | 6/5/16 · **20 cels** | — | High-damage front kick that reads as guard-break. |
| **Rising Sickle** | `623H` | `rising_sickle` | rising | 7/8/20 · **20 cels** | — | Upward slashing tool attack. |
| **Swamp Warp** | `22M` | `swamp_warp` | teleport | 8/0/16 · **20 cels** | — | Sinks into a puddle of black mud and reforms. Same root. |
| **Voodoo Counter** | `214M` | `voodoo_counter` | parry | 1/12/18 · **20 cels** | — | Defensive stance with contained fetish marks. No readable words. No opponent. |

**Style super steps (Swamp Frenzy, 500 meter):** Gator Crawl → Mud Slap → Rising Sickle. Those steps must stay visually distinct so a chained style reads as different actions.

## Supers + finisher

| Move | Command | Clip | Kind | Frames | Damage | What to draw |
| --- | --- | --- | --- | --- | --- | --- |
| **The Tunnel Vision** | `236236L` | `the_tunnel_vision` | dash super | 5/10/14 · **24 cels** | — | Erratic unstoppable multi-hit slashing frenzy. One body. |
| **Bompano Blast** | `214214L` | `bompano_blast` | projectile super | 12/8/22 · **24 cels** | — | Massive continuous neon-green swamp beam. |
| **The Everglades** | `236236H` | `the_everglades` | strike finisher | 32/12/10 · **24 cels** | — | Mechanical gator rising from below. No victim. |

## Separate FX (not on the character sheet)

No separate FX clips are authored in the live fighter JSON. Keep projectile / aura / finisher effects contained in the character cels, or generate them later as their own transparent sheets.

---

# How to generate each move

Master prompt (prepend to every clip):

```text
Use case: stylized-concept. Production 2D fighting-game sprite cels for MUDJAW.
The attached image is the exact character identity and costume; preserve face and all design features.
Subject is the SAME lean weathered Black swamp bandit: camouflage canvas overalls over a bare chest, tattered straw hat, heavy boots dripping neon-green mud.
Premium crisp detailed cel-shaded anime game artwork. Face RIGHT. 512x512 feel, feet on a fixed ground line
(origin x=50% width, ground ~82% height). Same body scale in every cel. Transparent alpha, no background,
no floor, no shadow, no text, no opponent, no extra solid people. Whole figure + costume + FX fully inside
the cell. Every cel is a new solid pose, not a blur or crossfade.
```

Then append **one** ACTION line:

Shared system standby (generate these too):
- **2M / uppercut (20):** `Swamp rise: drop, gator-jaw uppercut from the mud, hang dripping so he can chase them up.`
- **Throw / throw (16):** `Dirty clinch, roll in the muck, dump them the stick way. No opponent body.`
- **grabbed (14):** `Hauled up by the vest, boots kicking mud, snarl.`
- **thrown (14):** `Mud-spray tumble, facing right.`
- **thrown_up (14):** `Lofted like a caught fish, limbs loose.`
- **air_hit_light (8):** `Airborne light pop. Mud-spray tumble, facing right. Limbs loose and folding. Not a stand-flinch. Not knockout.`
- **air_hit_heavy (14):** `Launched crumple. Mud-spray tumble, facing right. Body folds; ragdoll arc; never a stiff horizontal board.`
- **air_tumble (14):** `Falling ragdoll loop. Mud-spray tumble, facing right. Limbs flop out of phase. Do not reuse knockout.`
- **air_parry (8):** `Airborne slouch-brace, knees tucked, catch, reset. No opponent.`
- **parry_stun (8):** `Hands open, teeth bared in surprise, not dizzy.`
- **jump_forward (14):** `Crouch, messy hop, land, guard. Diagonal forward jump per ANIMATION_BIBLE Jump arcs: crouch takeoff leaning forward with legs trailing, tuck, draw a full 360° front somersault at the apex in four distinct poses (the game never rotates the PNG), open out, fall, land with legs forward and torso leaning back, compress, recover to guard. Costume, hair, weapons, and props trail the flip. Face RIGHT every cel.`
- **jump_backward (14):** `Crouch, messy hop, land, guard. Diagonal back jump per ANIMATION_BIBLE Jump arcs: takeoff leaning back with legs thrown forward while still facing right at the opponent, tuck, draw a full 360° backflip at the apex in four distinct poses, open out, fall, skid-brace landing, recover. Never turn to face left.`

Existing kit:

- **5L / light_quick (8):** `dirty short jab/slap.`
- **5L2 / light_b (8):** `opposite-shoulder cross. Different hand and hip.`
- **5L3 / light_c (8):** `wide hook ender. Bigger swing, not a jab copy.`
- **5M / elbow (14):** `rising close elbow. Compact in-fighting.`
- **5K / heavy_b (14):** `hip-driven standing kick. This is a kick, never a punch.`
- **5H / heavy_normal (20):** `committed heavy boot-assisted smash.`
- **2L (8):** `crouch light: low dirty jab.`
- **2K (14):** `grounded trip sweep along the floor line.`
- **2H (20):** `crouch heavy: low rising hit that lifts, not a sweep.`
- **j.L / j.M / j.H / j.K:** `four different airborne poses. j.K is a kick. Hat stays on.`
- **Mud Slap (20):** `pocket-sand / mud fling to the face line.`
- **Gator Crawl (20):** `belly-low slide under highs.`
- **Heavy Boot (20):** `guard-break front kick.`
- **Rising Sickle (20):** `upward tool slash.`
- **Swamp Warp (20):** `sink into black mud and reform; one body per cel.`
- **Voodoo Counter (20):** `dirty parry stance; no readable words; no opponent.`
- **The Tunnel Vision (24):** `erratic multi-hit slash frenzy. One body.`
- **Bompano Blast (24):** `continuous neon-green swamp beam.`
- **The Everglades (24):** `mechanical gator from below; no victim.`

---

# Combo context (why some poses must look cancelable)

These are his live named routes. Art does not need to show the combo, but recoveries should return to a stance that can dash or cancel:

1. Bootleg Opener — `2L > 5L > 5H xx [Heavy Boot]`
2. Gator Undercut — `[Gator Crawl] > 2L > 5H xx [Rising Sickle]`
3. Dirty Lift — `[Mud Slap] (hit confirm) > 6H > [Rising Sickle]`
4. Swamp Switch — `j.H > 5L xx [Swamp Warp] > 2L > [Heavy Boot]`
5. Voodoo Reversal — `[Voodoo Counter] > 5H xx [Heavy Boot]`
6. Sickle-and-Sink — `2H xx [Rising Sickle] > j.H > [Swamp Warp] > 5L`
7. Mudslide Stomp — `66 > 2L > 2H xx [Gator Crawl] > 5L xx [Mud Slap]`
8. Tunnel Frenzy — `5L > 5H xx SP-[The Tunnel Vision]`
9. Bompano Beam Trap — `[Mud Slap] (hit) > 5H xx SP-[Bompano Blast]`
10. Everglades Dragdown — `2L > 5H xx ULT-[The Everglades]`
11. Uppercut Climb — `2M (Down+Y) > jump-cancel > j.L > j.H`

---

# Do not generate

- A clean gentleman swamp look
- Losing the straw hat every cel
- Readable voodoo lettering
- Sharing one punch sheet across 5L / 5L2 / 5L3 / 5M / air lights
- Colored backdrop, ground plane, drop shadow, watermark, labels, grid lines
