# SYNDICATE — Iron Bastion sprite brief

You are generating **production 2D fighting-game animation cels**, not concept art and not a comic page. This game is a **3D arena fighter** (Power Stone movement, Mortal Kombat links, Tenkaichi flash) that draws each fighter as a **camera-facing 2D sprite**. The sprite must read as a heavy armored riot-juggernaut from a **side-view fighting-game camera**.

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
- **Teleport / parry / buff** — no opponent in the art. Show only Iron Bastion and contained FX.

Do **not** draw the opponent, hit sparks on a victim, blood, text, HUD, floor, or a background. Hurtboxes are authored later from the PNG alpha. Helmet and visor stay on in every cel, including hitstun and knockout. Do not expose skin to prove identity.

## Hard production rules

| Rule | Value |
| --- | --- |
| Canvas | **512×512 PNG**, real transparent alpha |
| Feet origin | **x = 256, y = 430** (ground line). Do not recenter per pose |
| Standing height | Crown sits near **idle_top 320**. The fighter does not grow or shrink |
| Facing | **Always face RIGHT** |
| Style | Premium crisp **cel-shaded anime game** art. Same identity, same costume, every cel |
| FX palette | Gunmetal / chrome / hazard yellow accents. No neon rainbow soup |
| Hair / silhouette | No visible hair. Helmet never comes off |
| Spacing | Whole body + costume + FX stay inside the cell. ~15% empty margin. No cropped soles |
| Cel quality | Every extra frame is a **new solid pose**. No optical-flow morphs, no ghost doubles, no motion-blur smears as a substitute for a pose |

**Cel budgets (current engine bible, use these, not the old 4–8 pack counts):**

| Class | Cels | Clips |
| --- | --- | --- |
| Quick | **8** | lights, 2L, j.L, both blocks |
| Medium | **14** | 5M, 5K, 2K, j.M, j.K |
| Long | **20** | heavies, all 6 regular specials, Y-style steps |
| Super / finisher | **24** | Bulletproof, Vanguard Strike, The Gold Mine |
| System | **16** | Chase, Crash Grab, Exchange, Reflect, Surge |

## Character lock — Iron Bastion

- **Identity:** Heavy-built Black male survivalist juggernaut. Face hidden.
- **Stats:** STR 5 / SPD 2 / DEF 5 / TECH 1. Heavy-built Black male survivalist juggernaut. Face hidden.
- **Face:** Completely hidden behind a scratched riot helmet with a blacked-out visor. Do not invent a face.
- **Costume:** Layered military ballistic vest, tactical knee pads, heavy chrome arm guards, thick boots.
- **Idle:** Immovable riot guard. Shield or forearms ready. Helmet visor dead-black. Weight in the heels.
- **Reference:** `tools/ai_ground/iron_bastion.jpg` (plus air/crouch refs if attached). If a reference image is attached, that face and costume win.
- Massive silhouette. He does not slim down in air poses.

---

# CURRENT LIVE MOVESET

Notation: `5` stand, `2` crouch, `j` jump, `6` forward, `4` back, `66` dash. `L M H K` = light / medium / heavy / kick. `236` QCF, `214` QCB, `623` DP. Numbers are **startup / active / recovery** from the live fighter JSON. Copy them. Do not invent, round, or rewrite those ticks.

## Stance / locomotion (already have art; regenerate only if asked)

| Clip | Cels now | Pose |
| --- | --- | --- |
| `idle` | 6 | Immovable riot-guard loop; weight in the heels |
| `select` | 8 | Character-select showcase loop. Same fighter, slightly more posed for the camera than idle. |
| `walk_forward` | 6 | Heavy stomping walk right |
| `walk_backward` | 6 | Guarded retreat, still facing right |
| `run` | 6 | Armor-heavy run, same facing |
| `crouch` | 6 | Compact armored crouch, helmet stays huge |
| `jump` | 6 | Heavy crouch, push, short hop, land like a vault door. **Exactly 6 cels:** 1 crouch load, 2 takeoff, 3 apex, 4 descend, 5 landing compression, 6 recover. The engine plays cels 5-6 on touchdown, so they must be planted-feet poses. |
| `jump_forward` | 14 | Forward jump (up + forward). Rise body-forward with legs trailing, tuck, **drawn** full front flip at the apex (four ~90° poses — never rotate the PNG), open out, braking landing (legs forward, torso back), recover. **14 cels.** Face RIGHT. See ANIMATION_BIBLE § Jump arcs. |
| `jump_backward` | 14 | Back jump (up + back). Rise body-back with legs forward while still facing the opponent, tuck, **drawn** full backflip at the apex (four ~90° poses), open out, settling landing, recover. **14 cels.** Face RIGHT every cel. See ANIMATION_BIBLE § Jump arcs. |
| `dash` | 6 | Shoulder-first armor dash, brake, recover |
| `charge` | 6 | Forward bull-rush lean |
| `teleport` | 6 | Generic bunker-door vanish (system; not Iron Stand) |
| `counter_parry` | 6 | Generic shield brace (system; named tools are Iron Stand / Bulletproof) |

Generate missing or short locomotion to a readable loop. Do not change his scale.

## Normals — unique button families

| Input | Clip | Frames | Level | Pose the art must show |
| --- | --- | --- | --- | --- |
| **5L** | `light_quick` | 6/3/11 · **8 cels** | mid | Short armored jab. Heavy even when light. |
| **5L2** | `light_b` | 6/4/8 · **8 cels** | mid | Opposite-shoulder cross. Other fist, other hip. |
| **5L3** | `light_c` | 9/3/11 · **8 cels** | mid | Wide hook ender. Bigger swing than 5L/5L2. |
| **5M** | `elbow` | — · **14 cels** | mid | Rising close elbow in armor. |
| **5K** | `heavy_b` | 6/5/11 · **14 cels** | mid | Hip-driven kick. This is a kick, never a punch. |
| **5H** | `heavy_normal` | 9/6/13 · **20 cels** | mid | Committed double-axe-handle / haymaker heavy. |
| **2L** | `crouch_light` | 6/3/11 · **8 cels** | **low** | Low armored jab from crouch. |
| **2K** | `low_sweep` | 9/3/11 · **14 cels** | **low** | Grounded trip / sweep along the floor line. |
| **2H** | `crouch_heavy` | 9/6/13 · **20 cels** | mid | Low rising heavy from crouch. Launcher-ish, not a sweep. |
| **2M / Down+Y** | `uppercut` | 7/4/18 · **20 cels** | mid | Shoulder-first bunker rise: plant, drive the armored arm up, hang in the air ready to keep swinging. |
| **j.L** | `air_l` | 6/9/11 · **8 cels** | high | Air jab. Distinct from the other three air attacks. |
| **j.M** | `air_m` | 9/9/12 · **14 cels** | high | Air cross / medium. |
| **j.H** | `air_h` | 9/9/13 · **20 cels** | high | Air heavy. Biggest air swing. |
| **j.K** | `air_k` | 9/9/11 · **14 cels** | high | Air kick. Hip/leg driven, not a punch. |

## Blocks / reactions / system

| Clip | Cels | Pose |
| --- | --- | --- |
| `stand_block` | **8**, loop | High guard, slight lean back. Not a freeze of idle |
| `crouch_block` | **8**, loop | Compact low guard from crouch. **Do not reuse stand-block frames** |
| `light_hit_reaction` | 6 now / generate **8** | Small flinch, half step, regain guard |
| `heavy_hit_reaction` | 6 now / generate **14** | Strong stagger, catch balance, guard |
| `air_hit_light` | **8** | Airborne light pop. Limbs loose and folding, feet off the ground line. Not a stand-flinch. Not knockout. |
| `air_hit_heavy` | **14** | Launched crumple. Body folds at hips and shoulders, ragdoll arc. Never a stiff horizontal board. |
| `air_tumble` | **14**, loop | Falling ragdoll loop. Arms, legs, and head flop out of phase. Face RIGHT. Do not reuse knockout. |
| `knockout` | 6 now / generate **16** | Fall and settle. No getup |
| `chase` | **16** | Homing approach dash after a launcher |
| `crash` | **16** | Crash Grab — committed grab lunge |
| `exchange` | **16** | Guard-cancel vanish / swap |
| `reflect` | **16** | Projectile turn / reflect gesture |
| `surge` | **16** | Comeback flash, glow, power-up pose |
| `intro` | **6** | Round-start pose / taunt. Kit taunt0 or a custom mix in Sprite Studio |
| `air_parry` | **8** | Airborne plate-brace, knees bent, catch, reset. No opponent. |
| `throw` | **16** | Bear-hug clinch, one-spin slam, dump them left, right, or up from the stick. No opponent body. Input **L+K / X+A**. Stick aims left / right / up. |
| `grabbed` | **14** | Armor locked, boots off the dirt, fists still clenched in the hold. |
| `thrown` | **14** | Heavy tumble, plates rattling, facing right. |
| `thrown_up` | **14** | Massive body lofted skyward, arms wide, no floor. |
| `parry_stun` | **8** | Guard splits open, surprised through the mask, hands empty for a beat. |

## Regular specials (6)

| Move | Command | Clip | Kind | Frames | Damage | What to draw |
| --- | --- | --- | --- | --- | --- | --- |
| **Shield Charge** | `236L` | `shield_charge` | dash | 8/4/11 · **20 cels** | 72 | Forward bull-rush, shield up, absorbs a hit. No opponent. |
| **Basement Slam** | `236H` | `basement_slam` | strike | 8/4/11 · **20 cels** | 89 | Overhead double-axe-handle smash. |
| **Club Sweep** | `214K` | `club_sweep` | strike | 8/4/11 · **20 cels** | 89 | Slow heavy low kick that reads as a hard knockdown. |
| **Riot Uppercut** | `623H` | `riot_uppercut` | rising | 8/4/11 · **20 cels** | 100 | Crushing vertical forearm rise. |
| **Iron Stand** | `214L` | `iron_stand` | teleport | 10/7/15 · **20 cels** | 64 | Sinks into a steel bunker door and reforms. Same root. No opponent. |
| **Tactical Stomp** | `236K` | `tactical_stomp` | projectile | 8/4/11 · **20 cels** | 78 | Stomp that sends a short ground shockwave. Wave is contained FX. |

**Style super steps (Wrecking Rush, 500 meter):** Shield Charge → Basement Slam → Riot Uppercut. Those steps must stay visually distinct so a chained style reads as different actions.

## Supers + finisher

| Move | Command | Clip | Kind | Frames | Damage | What to draw |
| --- | --- | --- | --- | --- | --- | --- |
| **Bulletproof** | `236236L` | `bulletproof` | buff super | 20/0/21 · **24 cels** | 0 | Armor flex / projectile-proof glow. No hit pose on a victim. |
| **Vanguard Strike** | `214214L` | `vanguard_strike` | dash super | 20/7/14 · **24 cels** | 257 | Devastating running clothesline. |
| **The Gold Mine** | `236236H` | `the_gold_mine` | strike finisher | 29/10/20 · **24 cels** | 470 | Ground slam, collapsing vault of bullion, final shield bash. No victim. |

## Separate FX (not on the character sheet)

No separate FX clips are authored in the live fighter JSON. Keep projectile / aura / finisher effects contained in the character cels, or generate them later as their own transparent sheets.

---

# How to generate each move

Master prompt (prepend to every clip):

```text
Use case: stylized-concept. Production 2D fighting-game sprite cels for IRON BASTION.
The attached image is the exact character identity and costume; preserve face and all design features.
Subject is the SAME heavy post-apocalyptic survivalist: full riot helmet with blacked visor, ballistic vest, chrome arm guards, tactical pads. No visible face.
Premium crisp detailed cel-shaded anime game artwork. Face RIGHT. 512x512 feel, feet on a fixed ground line
(origin x=50% width, ground ~82% height). Same body scale in every cel. Transparent alpha, no background,
no floor, no shadow, no text, no opponent, no extra solid people. Whole figure + costume + FX fully inside
the cell. Every cel is a new solid pose, not a blur or crossfade.
```

Then append **one** ACTION line:

Shared system standby (generate these too):
- **2M / uppercut (20):** `Shoulder-first bunker rise: plant, drive the armored arm up, hang in the air ready to keep swinging.`
- **Throw / throw (16):** `Bear-hug clinch, one-spin slam, dump them left, right, or up from the stick. No opponent body.`
- **grabbed (14):** `Armor locked, boots off the dirt, fists still clenched in the hold.`
- **thrown (14):** `Heavy tumble, plates rattling, facing right.`
- **thrown_up (14):** `Massive body lofted skyward, arms wide, no floor.`
- **air_hit_light (8):** `Airborne light pop. Heavy tumble, plates rattling, facing right. Limbs loose and folding. Not a stand-flinch. Not knockout.`
- **air_hit_heavy (14):** `Launched crumple. Heavy tumble, plates rattling, facing right. Body folds; ragdoll arc; never a stiff horizontal board.`
- **air_tumble (14):** `Falling ragdoll loop. Heavy tumble, plates rattling, facing right. Limbs flop out of phase. Do not reuse knockout.`
- **air_parry (8):** `Airborne plate-brace, knees bent, catch, reset. No opponent.`
- **parry_stun (8):** `Guard splits open, surprised through the mask, hands empty for a beat.`
- **jump_forward (14):** `Heavy crouch, push, short hop, land like a vault door. Diagonal forward jump per ANIMATION_BIBLE Jump arcs: crouch takeoff leaning forward with legs trailing, tuck, draw a full 360° front somersault at the apex in four distinct poses (the game never rotates the PNG), open out, fall, land with legs forward and torso leaning back, compress, recover to guard. Costume, hair, weapons, and props trail the flip. Face RIGHT every cel.`
- **jump_backward (14):** `Heavy crouch, push, short hop, land like a vault door. Diagonal back jump per ANIMATION_BIBLE Jump arcs: takeoff leaning back with legs thrown forward while still facing right at the opponent, tuck, draw a full 360° backflip at the apex in four distinct poses, open out, fall, skid-brace landing, recover. Never turn to face left.`

Existing kit:

- **5L / light_quick (8):** `short armored jab: guard, extend, contact, retract.`
- **5L2 / light_b (8):** `opposite-shoulder cross. Different fist and hip.`
- **5L3 / light_c (8):** `wide hook ender. Bigger swing, not a jab copy.`
- **5M / elbow (14):** `rising close armored elbow.`
- **5K / heavy_b (14):** `hip-driven standing kick. This is a kick, never a punch.`
- **5H / heavy_normal (20):** `committed haymaker / double-axe-handle heavy.`
- **2L (8):** `crouch light: low armored jab.`
- **2K (14):** `grounded trip sweep along the floor line.`
- **2H (20):** `crouch heavy: low rising smash that lifts, not a sweep.`
- **j.L / j.M / j.H / j.K:** `four different airborne armored poses. j.K is a kick.`
- **Shield Charge (20):** `bull-rush with shield up, absorb, recover. No opponent.`
- **Basement Slam (20):** `overhead double-axe-handle smash.`
- **Club Sweep (20):** `slow heavy low kick, hard-knockdown read.`
- **Riot Uppercut (20):** `crushing vertical forearm rise.`
- **Iron Stand (20):** `sink into a steel bunker door and reform; one body per cel.`
- **Tactical Stomp (20):** `stomp plus contained ground shockwave.`
- **Bulletproof (24):** `armor-flex projectile-proof glow. No victim.`
- **Vanguard Strike (24):** `running clothesline crash.`
- **The Gold Mine (24):** `ground slam, bullion vault collapse, final shield bash. No victim.`

---

# Combo context (why some poses must look cancelable)

These are his live named routes. Art does not need to show the combo, but recoveries should return to a stance that can dash or cancel:

1. Bunker Breaker — `2L > 5H xx [Club Sweep]`
2. Shieldwall Drive — `66 > [Shield Charge] > 5H xx [Basement Slam]`
3. Concrete Lift — `j.H > 5L > 5H xx [Riot Uppercut]`
4. Stomp Quake — `2L > 2H xx [Tactical Stomp] > 5H`
5. Bunker Ambush — `[Iron Stand] > 6L > 5H xx [Riot Uppercut]`
6. Armor Ram — `[Shield Charge] (absorb hit) > 6H > [Basement Slam]`
7. Iron Ceiling — `j.H > 2L > 5H xx [Club Sweep]`
8. Vanguard Wallbreak — `5L > 5H xx SP-[Vanguard Strike]`
9. Bulletproof Advance — `2L > 5H xx SP-[Bulletproof]`
10. Gold Mine Finish — `2L > 5H xx ULT-[The Gold Mine]`
11. Uppercut Climb — `2M (Down+Y) > jump-cancel > j.L > j.H`

---

# Do not generate

- A visible face under the helmet
- Slimming him into a regular-sized brawler
- Exposing skin or hair to prove identity
- Sharing one punch sheet across 5L / 5L2 / 5L3 / 5M / air lights
- Colored backdrop, ground plane, drop shadow, watermark, labels, grid lines
