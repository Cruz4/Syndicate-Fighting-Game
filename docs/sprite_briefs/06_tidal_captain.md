# SYNDICATE — Tidal Captain sprite brief

You are generating **production 2D fighting-game animation cels**, not concept art and not a comic page. This game is a **3D arena fighter** (Power Stone movement, Mortal Kombat links, Tenkaichi flash) that draws each fighter as a **camera-facing 2D sprite**. The sprite must read as an eccentric toy-sea-captain zoner from a **side-view fighting-game camera**.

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
- **Teleport / parry / buff** — no opponent in the art. Show only Tidal Captain and contained FX.

Do **not** draw the opponent, hit sparks on a victim, blood, text, HUD, floor, or a background. Hurtboxes are authored later from the PNG alpha. Glasses, captain hat, mismatched orange boots, and the toy wheel stay in every cel unless a move explicitly throws a toy.

## Hard production rules

| Rule | Value |
| --- | --- |
| Canvas | **512×512 PNG**, real transparent alpha |
| Feet origin | **x = 256, y = 430** (ground line). Do not recenter per pose |
| Standing height | Crown sits near **idle_top 320**. The fighter does not grow or shrink |
| Facing | **Always face RIGHT** |
| Style | Premium crisp **cel-shaded anime game** art. Same identity, same costume, every cel |
| FX palette | Hot red / aqua / orange / toy-plastic shine. Saturated but not random rainbow soup |
| Hair / silhouette | Gold-tied locs never detach. Hat and glasses stay on |
| Spacing | Whole body + costume + FX stay inside the cell. ~15% empty margin. No cropped soles |
| Cel quality | Every extra frame is a **new solid pose**. No optical-flow morphs, no ghost doubles, no motion-blur smears as a substitute for a pose |

**Cel budgets (current engine bible, use these, not the old 4–8 pack counts):**

| Class | Cels | Clips |
| --- | --- | --- |
| Quick | **8** | lights, 2L, j.L, both blocks |
| Medium | **14** | 5M, 5K, 2K, j.M, j.K |
| Long | **20** | heavies, all 6 regular specials, Y-style steps |
| Super / finisher | **24** | The Yacht Party, Neon Aquarium, Deep Dive |
| System | **16** | Chase, Crash Grab, Exchange, Reflect, Surge |

## Character lock — Tidal Captain

- **Identity:** Black male eccentric sea captain. Playful zoner / trapper.
- **Stats:** STR 2 / SPD 4 / DEF 2 / TECH 5. Playful Zoner / Trapper
- **Face:** Dark-brown skin, long gold-tied locs, salt-and-pepper beard, blue round glasses, white anchor captain hat.
- **Costume:** Bright red rubber raincoat, striped sailor shirt, black rolled trousers, mismatched orange rain boots, glowing translucent aqua toy steering wheel.
- **Idle:** Playful deck-guard. Wheel in hand. Coat wet-shiny. Locs and hat stay put.
- **Reference:** `tools/ai_ground/tidal_captain.jpg` (plus air/crouch refs if attached). If a reference image is attached, that face and costume win.
- Toys and bubbles are contained. No opponent on Harpoon Hook.

---

# CURRENT LIVE MOVESET

Notation: `5` stand, `2` crouch, `j` jump, `6` forward, `4` back, `66` dash. `L M H K` = light / medium / heavy / kick. `236` QCF, `214` QCB, `623` DP. Numbers are **startup / active / recovery** from the live fighter JSON. Copy them. Do not invent, round, or rewrite those ticks.

## Stance / locomotion (already have art; regenerate only if asked)

| Clip | Cels now | Pose |
| --- | --- | --- |
| `idle` | 8 | Playful deck-guard loop; wheel twirl, coat shine |
| `select` | 8 | Character-select showcase loop. Same fighter, slightly more posed for the camera than idle. |
| `walk_forward` | 6 | Bouncy captain walk right, wheel in hand, locs lag |
| `walk_backward` | 6 | Slippery retreat, still facing right |
| `run` | 6 | Flapping-coat run, boots slapping |
| `crouch` | 4 | Compact raincoat crouch, wheel tucked, locs off the floor |
| `jump` | 6 | Crouch, splash-rise, apex, descend, soft land, guard. **Exactly 6 cels:** 1 crouch load, 2 takeoff, 3 apex, 4 descend, 5 landing compression, 6 recover. The engine plays cels 5-6 on touchdown, so they must be planted-feet poses. |
| `jump_forward` | 14 | Forward jump (up + forward). Rise body-forward with legs trailing, tuck, **drawn** full front flip at the apex (four ~90° poses — never rotate the PNG), open out, braking landing (legs forward, torso back), recover. **14 cels.** Face RIGHT. See ANIMATION_BIBLE § Jump arcs. |
| `jump_backward` | 14 | Back jump (up + back). Rise body-back with legs forward while still facing the opponent, tuck, **drawn** full backflip at the apex (four ~90° poses), open out, settling landing, recover. **14 cels.** Face RIGHT every cel. See ANIMATION_BIBLE § Jump arcs. |
| `dash` | 6 | Low wet dash, coat stream, brake, recover |
| `charge` | 6 | Forward deck-pressure lean |
| `teleport` | 6 | Generic bubble vanish (system; not Bubble Warp) |
| `counter_parry` | 6 | Generic wheel-guard (system; named tools are the specials) |

Generate missing or short locomotion to a readable loop. Do not change his scale.

## Normals — unique button families

| Input | Clip | Frames | Level | Pose the art must show |
| --- | --- | --- | --- | --- |
| **5L** | `light_quick` | 5/2/8 · **8 cels** | mid | Short wheel-assisted jab / palm. |
| **5L2** | `light_b` | 5/2/8 · **8 cels** | mid | Opposite-shoulder cross. Other hand, other hip. |
| **5L3** | `light_c` | 6/3/11 · **8 cels** | mid | Wide hook ender. Bigger swing than 5L/5L2. |
| **5M** | `elbow` | — · **14 cels** | mid | Rising close elbow. |
| **5K** | `heavy_b` | 9/5/14 · **14 cels** | mid | Hip-driven kick. This is a kick, never a punch. |
| **5H** | `heavy_normal` | 9/6/14 · **20 cels** | mid | Committed heavy swing with the raincoat flaring. |
| **2L** | `crouch_light` | 5/2/8 · **8 cels** | **low** | Low jab from crouch. |
| **2K** | `low_sweep` | 6/3/14 · **14 cels** | **low** | Grounded trip / sweep along the floor line. |
| **2H** | `crouch_heavy` | 9/6/13 · **20 cels** | mid | Low rising heavy from crouch. Launcher-ish, not a sweep. |
| **2M / Down+Y** | `uppercut` | 7/4/18 · **20 cels** | mid | Deck-rise hook: crouch, harpoon-arm uppercut, hang like a wave crest so he can keep attacking up. |
| **j.L** | `air_l` | 5/9/8 · **8 cels** | high | Air jab. Distinct from the other three air attacks. |
| **j.M** | `air_m` | 9/9/12 · **14 cels** | high | Air cross / medium. |
| **j.H** | `air_h` | 9/9/13 · **20 cels** | high | Air heavy. Biggest air swing. |
| **j.K** | `air_k` | 6/9/11 · **14 cels** | high | Air kick. Hip/leg driven, not a punch. |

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
| `air_parry` | **8** | Airborne coat-brace, knees tucked, catch, reset. No opponent. |
| `throw` | **16** | Heave-ho clinch, barrel-roll over the rail, toss them the stick way. No opponent body. Input **L+K / X+A**. Stick aims left / right / up. |
| `grabbed` | **14** | Lifted by the coat, boots off the deck, startled captain. |
| `thrown` | **14** | Overboard tumble, coat flapping, facing right. |
| `thrown_up` | **14** | Lofted like a flare, arms wide. |
| `parry_stun` | **8** | Hands fly off the wheel, hat tilt, one-second surprise. |

## Regular specials (6)

| Move | Command | Clip | Kind | Frames | Damage | What to draw |
| --- | --- | --- | --- | --- | --- | --- |
| **Anchor Kick** | `214K` | `anchor_kick` | strike | 10/7/18 · **20 cels** | 75 | Heavy spinning kick with big knockback read. |
| **Slide Deck** | `236K` | `slide_deck` | dash | 6/12/14 · **20 cels** | 61 | Slippery low slide that travels a long way. |
| **Toy Toss** | `236L` | `toy_toss` | projectile | 10/4/20 · **20 cels** | 65 | Throws a bouncy rubber boat on an erratic arc. |
| **Rising Wave** | `623H` | `rising_wave` | rising | 7/8/22 · **20 cels** | 84 | Simple anti-air vertical jump kick. |
| **Bubble Warp** | `22M` | `bubble_warp` | teleport | 12/7/25 · **20 cels** | 54 | Pops out of a giant soap bubble. Same root. |
| **Harpoon Hook** | `236H` | `harpoon_hook` | grab | 11/5/20 · **20 cels** | 112 | Mid-range command-grab pull pose. No opponent body. |

**Style super steps (Anchors Aweigh, 500 meter):** Slide Deck → Anchor Kick → Rising Wave. Those steps must stay visually distinct so a chained style reads as different actions.

## Supers + finisher

| Move | Command | Clip | Kind | Frames | Damage | What to draw |
| --- | --- | --- | --- | --- | --- | --- |
| **The Yacht Party** | `236236L` | `the_yacht_party` | projectile super | 20/6/21 · **24 cels** | 216 | Massive slow pink toy submarine. No victim. |
| **Neon Aquarium** | `214214L` | `neon_aquarium` | projectile super | 18/6/23 · **24 cels** | 216 | Neon oil-slick spill across the floor line. |
| **Deep Dive** | `236236H` | `deep_dive` | strike finisher | 38/12/18 · **24 cels** | 394 | Giant neon-pink lava-lamp trap, then sonic shatter. No victim. |

## Separate FX (not on the character sheet)

- **rubber_boat** — Bouncy rubber boat projectile.
- **harpoon_line** — Harpoon line. No body on the hook.
- **bubble_warp_shell** — Giant soap-bubble shell.
- **pink_submarine** — Slow pink toy submarine.
- **neon_oil_slick** — Neon floor slick. No text.
- **deep_dive_lamp** — Neon-pink lava lamp trap.
- **sonic_shatter** — Lamp shatter burst.

---

# How to generate each move

Master prompt (prepend to every clip):

```text
Use case: stylized-concept. Production 2D fighting-game sprite cels for TIDAL CAPTAIN.
The attached image is the exact character identity and costume; preserve face and all design features.
Subject is the SAME Black male eccentric sea captain: dark-brown skin, gold-tied locs, salt-and-pepper beard, blue round glasses, white anchor captain hat, bright red rubber raincoat, striped sailor shirt, black rolled trousers, mismatched orange rain boots, glowing aqua toy steering wheel.
Premium crisp detailed cel-shaded anime game artwork. Face RIGHT. 512x512 feel, feet on a fixed ground line
(origin x=50% width, ground ~82% height). Same body scale in every cel. Transparent alpha, no background,
no floor, no shadow, no text, no opponent, no extra solid people. Whole figure + costume + FX fully inside
the cell. Every cel is a new solid pose, not a blur or crossfade.
```

Then append **one** ACTION line:

Shared system standby (generate these too):
- **2M / uppercut (20):** `Deck-rise hook: crouch, harpoon-arm uppercut, hang like a wave crest so he can keep attacking up.`
- **Throw / throw (16):** `Heave-ho clinch, barrel-roll over the rail, toss them the stick way. No opponent body.`
- **grabbed (14):** `Lifted by the coat, boots off the deck, startled captain.`
- **thrown (14):** `Overboard tumble, coat flapping, facing right.`
- **thrown_up (14):** `Lofted like a flare, arms wide.`
- **air_hit_light (8):** `Airborne light pop. Overboard tumble, coat flapping, facing right. Limbs loose and folding. Not a stand-flinch. Not knockout.`
- **air_hit_heavy (14):** `Launched crumple. Overboard tumble, coat flapping, facing right. Body folds; ragdoll arc; never a stiff horizontal board.`
- **air_tumble (14):** `Falling ragdoll loop. Overboard tumble, coat flapping, facing right. Limbs flop out of phase. Do not reuse knockout.`
- **air_parry (8):** `Airborne coat-brace, knees tucked, catch, reset. No opponent.`
- **parry_stun (8):** `Hands fly off the wheel, hat tilt, one-second surprise.`
- **jump_forward (14):** `Crouch, splash-rise, apex, descend, soft land, guard. Diagonal forward jump per ANIMATION_BIBLE Jump arcs: crouch takeoff leaning forward with legs trailing, tuck, draw a full 360° front somersault at the apex in four distinct poses (the game never rotates the PNG), open out, fall, land with legs forward and torso leaning back, compress, recover to guard. Costume, hair, weapons, and props trail the flip. Face RIGHT every cel.`
- **jump_backward (14):** `Crouch, splash-rise, apex, descend, soft land, guard. Diagonal back jump per ANIMATION_BIBLE Jump arcs: takeoff leaning back with legs thrown forward while still facing right at the opponent, tuck, draw a full 360° backflip at the apex in four distinct poses, open out, fall, skid-brace landing, recover. Never turn to face left.`

Existing kit:

- **5L / light_quick (8):** `short wheel-assisted jab.`
- **5L2 / light_b (8):** `opposite-shoulder cross. Different hand and hip.`
- **5L3 / light_c (8):** `wide hook ender. Bigger swing, not a jab copy.`
- **5M / elbow (14):** `rising close elbow. Compact in-fighting.`
- **5K / heavy_b (14):** `hip-driven standing kick. This is a kick, never a punch.`
- **5H / heavy_normal (20):** `committed heavy swing; raincoat flares.`
- **2L (8):** `crouch light: low jab. Mismatched orange boots.`
- **2K (14):** `grounded trip sweep along the floor line.`
- **2H (20):** `crouch heavy: low rising hit that lifts, not a sweep.`
- **j.L / j.M / j.H / j.K:** `four different airborne poses. j.K is a kick. Hat and glasses stay on.`
- **Anchor Kick (20):** `heavy spinning kick, recover.`
- **Slide Deck (20):** `long slippery low slide, recover.`
- **Toy Toss (20):** `throw a bouncy rubber boat; no text.`
- **Rising Wave (20):** `vertical jump-kick anti-air.`
- **Bubble Warp (20):** `pop out of a giant soap bubble; one body per cel.`
- **Harpoon Hook (20):** `mid-range grab pose; no opponent body.`
- **The Yacht Party (24):** `slow pink toy submarine; no victim.`
- **Neon Aquarium (24):** `neon oil-slick spill; no victim.`
- **Deep Dive (24):** `neon-pink lava lamp trap then shatter; no victim.`

---

# Combo context (why some poses must look cancelable)

These are his live named routes. Art does not need to show the combo, but recoveries should return to a stance that can dash or cancel:

1. Deckhand Low Tide — `2L > 5L > 5H xx [Slide Deck]`
2. Rubber Boat Bounce — `[Toy Toss] > 66 > 5H > [Anchor Kick]`
3. Wavebreaker — `j.H > 5L > 5H xx [Rising Wave]`
4. Bubble Pop Cross — `[Bubble Warp] > 6L > 5H xx [Anchor Kick]`
5. Harpoon Reel-In — `[Harpoon Hook] > 5L > 5H xx [Slide Deck]`
6. Slippery Harbor — `66 > 2L > 2H xx [Slide Deck] > 5L`
7. Anchor from Above — `j.L > j.H > 5L xx [Harpoon Hook]`
8. Yacht Party Wake — `5L > 5H xx SP-[The Yacht Party]`
9. Neon Slick Spill — `2L > 5H xx SP-[Neon Aquarium]`
10. Deep Dive Descent — `[Toy Toss] (bounce confirm) > 5H xx ULT-[Deep Dive]`
11. Uppercut Climb — `2M (Down+Y) > jump-cancel > j.L > j.H`

---

# Do not generate

- Losing the toy wheel, glasses, or mismatched orange boots
- Matching the rain boots to each other
- Drawing a victim on the harpoon
- Sharing one punch sheet across 5L / 5L2 / 5L3 / 5M / air lights
- Colored backdrop, ground plane, drop shadow, watermark, labels, grid lines
