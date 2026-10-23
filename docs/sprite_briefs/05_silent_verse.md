# SYNDICATE — Silent Verse sprite brief

You are generating **production 2D fighting-game animation cels**, not concept art and not a comic page. This game is a **3D arena fighter** (Power Stone movement, Mortal Kombat links, Tenkaichi flash) that draws each fighter as a **camera-facing 2D sprite**. The sprite must read as a stoic hooded monk / counter-striker from a **side-view fighting-game camera**.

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
- **Teleport / parry / buff** — no opponent in the art. Show only Silent Verse and contained FX.

Do **not** draw the opponent, hit sparks on a victim, blood, text, HUD, floor, or a background. Hurtboxes are authored later from the PNG alpha. Bare feet, hoodie, and beads stay on in every cel, including hitstun and knockout.

## Hard production rules

| Rule | Value |
| --- | --- |
| Canvas | **512×512 PNG**, real transparent alpha |
| Feet origin | **x = 256, y = 430** (ground line). Do not recenter per pose |
| Standing height | Crown sits near **idle_top 320**. The fighter does not grow or shrink |
| Facing | **Always face RIGHT** |
| Style | Premium crisp **cel-shaded anime game** art. Same identity, same costume, every cel |
| FX palette | Heather grey / cotton white / wood-bead brown / quiet gold. No neon rainbow soup |
| Hair / silhouette | Hood stays up. Beard stays full. No flying hat |
| Spacing | Whole body + costume + FX stay inside the cell. ~15% empty margin. No cropped soles |
| Cel quality | Every extra frame is a **new solid pose**. No optical-flow morphs, no ghost doubles, no motion-blur smears as a substitute for a pose |

**Cel budgets (current engine bible, use these, not the old 4–8 pack counts):**

| Class | Cels | Clips |
| --- | --- | --- |
| Quick | **8** | lights, 2L, j.L, both blocks |
| Medium | **14** | 5M, 5K, 2K, j.M, j.K |
| Long | **20** | heavies, all 6 regular specials, Y-style steps |
| Super / finisher | **24** | The Pulitzer, Control The Narrative, The Masterpiece |
| System | **16** | Chase, Crash Grab, Exchange, Reflect, Surge |

## Character lock — Silent Verse

- **Identity:** Black male martial-arts monk. Footsies / counter-striker.
- **Stats:** STR 3 / SPD 4 / DEF 3 / TECH 4. Footsies / counter-striker
- **Face:** Deep brown skin, full black beard and mustache, strong masculine brow. Hood up.
- **Costume:** Minimalist heather-grey hoodie, wooden prayer beads on neck and wrist, white gi pants, white hand tape, dark ankle wraps, bare feet.
- **Idle:** Still verse-guard. Hood frames the beard. Hands wrapped. Bare feet planted.
- **Reference:** `tools/ai_ground/silent_verse.jpg` (plus air/crouch refs if attached). If a reference image is attached, that face and costume win.
- Golden letter-shapes may appear as abstract glyphs only — no readable English.

---

# CURRENT LIVE MOVESET

Notation: `5` stand, `2` crouch, `j` jump, `6` forward, `4` back, `66` dash. `L M H K` = light / medium / heavy / kick. `236` QCF, `214` QCB, `623` DP. Numbers are **startup / active / recovery** from the live fighter JSON. Copy them. Do not invent, round, or rewrite those ticks.

## Stance / locomotion (already have art; regenerate only if asked)

| Clip | Cels now | Pose |
| --- | --- | --- |
| `idle` | 8 | Still verse-guard loop; breath, bead sway |
| `select` | 8 | Character-select showcase loop. Same fighter, slightly more posed for the camera than idle. |
| `walk_forward` | 6 | Quiet measured walk right, bare feet, hoodie drape |
| `walk_backward` | 6 | Guarded retreat, still facing right |
| `run` | 6 | Sudden monk run, hood stays up |
| `crouch` | 4 | Compact Low-Stance-ready crouch, hands framed |
| `jump` | 6 | Crouch, push, rise, descend, silent land, guard. **Exactly 6 cels:** 1 crouch load, 2 takeoff, 3 apex, 4 descend, 5 landing compression, 6 recover. The engine plays cels 5-6 on touchdown, so they must be planted-feet poses. |
| `jump_forward` | 14 | Forward jump (up + forward). Rise body-forward with legs trailing, tuck, **drawn** full front flip at the apex (four ~90° poses — never rotate the PNG), open out, braking landing (legs forward, torso back), recover. **14 cels.** Face RIGHT. See ANIMATION_BIBLE § Jump arcs. |
| `jump_backward` | 14 | Back jump (up + back). Rise body-back with legs forward while still facing the opponent, tuck, **drawn** full backflip at the apex (four ~90° poses), open out, settling landing, recover. **14 cels.** Face RIGHT every cel. See ANIMATION_BIBLE § Jump arcs. |
| `dash` | 6 | Short linear dash, beads trail, recover |
| `charge` | 6 | Forward pressure step |
| `teleport` | 6 | Generic gold-glyph vanish (system; not Verse Shift) |
| `counter_parry` | 6 | Generic palm parry (system; Focus Guard is the named version) |

Generate missing or short locomotion to a readable loop. Do not change his scale.

## Normals — unique button families

| Input | Clip | Frames | Level | Pose the art must show |
| --- | --- | --- | --- | --- |
| **5L** | `light_quick` | 5/2/8 · **8 cels** | mid | Lightning-fast straight. High-priority jab. |
| **5L2** | `light_b` | 5/2/8 · **8 cels** | mid | Opposite-shoulder cross. Other hand, other hip. |
| **5L3** | `light_c` | 6/3/11 · **8 cels** | mid | Wide hook ender. Bigger swing than 5L/5L2. |
| **5M** | `elbow` | — · **14 cels** | mid | Rising close elbow. |
| **5K** | `heavy_b` | 9/5/14 · **14 cels** | mid | Hip-driven kick. This is a kick, never a punch. |
| **5H** | `heavy_normal` | 9/6/19 · **20 cels** | mid | Committed heavy palm / reverse punch. |
| **2L** | `crouch_light` | 5/2/8 · **8 cels** | **low** | Low straight jab from crouch. |
| **2K** | `low_sweep` | 9/3/12 · **14 cels** | **low** | Grounded trip / sweep along the floor line. |
| **2H** | `crouch_heavy` | 9/6/19 · **20 cels** | mid | Low rising heavy from crouch. Launcher-ish, not a sweep. |
| **2M / Down+Y** | `uppercut` | 7/4/18 · **20 cels** | mid | Monk rising palm: root, drive the heel of the hand skyward, float a beat to continue the form in the air. |
| **j.L** | `air_l` | 5/9/8 · **8 cels** | high | Air jab. Distinct from the other three air attacks. |
| **j.M** | `air_m` | 6/9/18 · **14 cels** | high | Air cross / medium. |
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
| `air_parry` | **8** | Airborne palm-brace, knees tucked, catch, reset. No opponent. |
| `throw` | **16** | Wrist-lock clinch, hip throw / barrel roll, dump them the stick way. No opponent body. Input **L+K / X+A**. Stick aims left / right / up. |
| `grabbed` | **14** | Stance broken, lifted, calm face still, feet dangling. |
| `thrown` | **14** | Controlled tumble, robes trailing, facing right. |
| `thrown_up` | **14** | Straight-up launch, body aligned, palms open. |
| `parry_stun` | **8** | Guard hands pop open, eyes widen, one-breath surprise. |

## Regular specials (6)

| Move | Command | Clip | Kind | Frames | Damage | What to draw |
| --- | --- | --- | --- | --- | --- | --- |
| **Poetic Jab** | `236L` | `poetic_jab` | strike | 4/4/8 · **20 cels** | 80 | Lightning-fast high-priority straight punch. |
| **Low Stance** | `214K` | `low_stance` | dash | 6/9/26 · **20 cels** | 65 | Low crouch that evades highs and can sweep. |
| **Acrobatic Flip** | `623H` | `acrobatic_flip` | rising | 8/8/22 · **20 cels** | 90 | Backwards evasion leap that can become a divekick. |
| **Zen Palm** | `236H` | `zen_palm` | projectile | 8/7/14 · **20 cels** | 70 | Short-range energy blast from the palm. Blast is contained FX. |
| **Verse Shift** | `22M` | `verse_shift` | teleport | 10/7/25 · **20 cels** | 58 | Teleport leaving a mirage of floating golden glyphs — no readable words. |
| **Focus Guard** | `623M` | `focus_guard` | parry | 7/2/15 · **20 cels** | 0 | Tight timed parry. No opponent. |

**Style super steps (Verse Barrage, 500 meter):** Poetic Jab → Verse Shift → Acrobatic Flip. Those steps must stay visually distinct so a chained style reads as different actions.

## Supers + finisher

| Move | Command | Clip | Kind | Frames | Damage | What to draw |
| --- | --- | --- | --- | --- | --- | --- |
| **The Pulitzer** | `236236L` | `the_pulitzer` | strike super | 7/18/17 · **24 cels** | 230 | Fast unblockable-feeling lock-down strike string. One body. |
| **Control The Narrative** | `214214L` | `control_the_narrative` | buff super | 18/0/38 · **24 cels** | 0 | Slow-aura wrap. No hit on a victim. |
| **The Masterpiece** | `236236H` | `the_masterpiece` | strike finisher | 43/12/53 · **24 cels** | 420 | Singular devastating punch with stylized comic bursts. Abstract shapes, not English words. |

## Separate FX (not on the character sheet)

- **zen_palm_blast** — Short palm energy blast. No text.
- **verse_shift_letters** — Floating golden glyphs. No readable words.
- **focus_guard_flash** — Parry flash.
- **narrative_slow_aura** — Slow-time aura. No HUD.
- **masterpiece_impact_words** — Stylized comic bursts. Prefer abstract shapes over English.

---

# How to generate each move

Master prompt (prepend to every clip):

```text
Use case: stylized-concept. Production 2D fighting-game sprite cels for SILENT VERSE.
The attached image is the exact character identity and costume; preserve face and all design features.
Subject is the SAME stoic Black male martial-arts monk: deep brown skin, full black beard and mustache, hood-up heather-grey hoodie, wooden prayer beads, white gi pants, hand tape, dark ankle wraps, bare feet.
Premium crisp detailed cel-shaded anime game artwork. Face RIGHT. 512x512 feel, feet on a fixed ground line
(origin x=50% width, ground ~82% height). Same body scale in every cel. Transparent alpha, no background,
no floor, no shadow, no text, no opponent, no extra solid people. Whole figure + costume + FX fully inside
the cell. Every cel is a new solid pose, not a blur or crossfade.
```

Then append **one** ACTION line:

Shared system standby (generate these too):
- **2M / uppercut (20):** `Monk rising palm: root, drive the heel of the hand skyward, float a beat to continue the form in the air.`
- **Throw / throw (16):** `Wrist-lock clinch, hip throw / barrel roll, dump them the stick way. No opponent body.`
- **grabbed (14):** `Stance broken, lifted, calm face still, feet dangling.`
- **thrown (14):** `Controlled tumble, robes trailing, facing right.`
- **thrown_up (14):** `Straight-up launch, body aligned, palms open.`
- **air_hit_light (8):** `Airborne light pop. Controlled tumble, robes trailing, facing right. Limbs loose and folding. Not a stand-flinch. Not knockout.`
- **air_hit_heavy (14):** `Launched crumple. Controlled tumble, robes trailing, facing right. Body folds; ragdoll arc; never a stiff horizontal board.`
- **air_tumble (14):** `Falling ragdoll loop. Controlled tumble, robes trailing, facing right. Limbs flop out of phase. Do not reuse knockout.`
- **air_parry (8):** `Airborne palm-brace, knees tucked, catch, reset. No opponent.`
- **parry_stun (8):** `Guard hands pop open, eyes widen, one-breath surprise.`
- **jump_forward (14):** `Crouch, push, rise, descend, silent land, guard. Diagonal forward jump per ANIMATION_BIBLE Jump arcs: crouch takeoff leaning forward with legs trailing, tuck, draw a full 360° front somersault at the apex in four distinct poses (the game never rotates the PNG), open out, fall, land with legs forward and torso leaning back, compress, recover to guard. Costume, hair, weapons, and props trail the flip. Face RIGHT every cel.`
- **jump_backward (14):** `Crouch, push, rise, descend, silent land, guard. Diagonal back jump per ANIMATION_BIBLE Jump arcs: takeoff leaning back with legs thrown forward while still facing right at the opponent, tuck, draw a full 360° backflip at the apex in four distinct poses, open out, fall, skid-brace landing, recover. Never turn to face left.`

Existing kit:

- **5L / light_quick (8):** `lightning-fast straight jab.`
- **5L2 / light_b (8):** `opposite-shoulder cross. Different hand and hip.`
- **5L3 / light_c (8):** `wide hook ender. Bigger swing, not a jab copy.`
- **5M / elbow (14):** `rising close elbow. Compact in-fighting.`
- **5K / heavy_b (14):** `hip-driven standing kick. This is a kick, never a punch.`
- **5H / heavy_normal (20):** `committed heavy palm / reverse punch.`
- **2L (8):** `crouch light: low straight jab. Bare feet.`
- **2K (14):** `grounded trip sweep along the floor line.`
- **2H (20):** `crouch heavy: low rising palm that lifts, not a sweep.`
- **j.L / j.M / j.H / j.K:** `four different airborne poses. j.K is a kick. Hood stays up.`
- **Poetic Jab (20):** `lightning-fast high-priority straight.`
- **Low Stance (20):** `low crouch evade that can sweep.`
- **Acrobatic Flip (20):** `backwards evasion leap into optional divekick.`
- **Zen Palm (20):** `short palm energy blast; no text.`
- **Verse Shift (20):** `gold-glyph vanish and reform; no readable words; one body.`
- **Focus Guard (20):** `tight timed parry. No opponent.`
- **The Pulitzer (24):** `lock-down strike string. One body.`
- **Control The Narrative (24):** `slow-aura wrap. No victim.`
- **The Masterpiece (24):** `singular devastating punch plus abstract comic bursts; no English.`

---

# Combo context (why some poses must look cancelable)

These are his live named routes. Art does not need to show the combo, but recoveries should return to a stance that can dash or cancel:

1. Quiet Meter — `2L > 5L > 5H xx [Poetic Jab]`
2. Low Verse Sweep — `[Low Stance] > 2L > 2H`
3. Flip-Phrase Dive — `[Acrobatic Flip] > j.H > 5L > [Zen Palm]`
4. Mirage Refrain — `5L > 5H xx [Verse Shift] > 2L > 5H`
5. Perfect Meter — `[Focus Guard] > 66 > 5H xx [Poetic Jab]`
6. Palm-to-Page — `j.L > 2L > 5H xx [Zen Palm]`
7. Stillness Punish — `[Low Stance] > 5L > 5H xx [Verse Shift] > 6L`
8. Pulitzer Line Edit — `5L > 5H xx SP-[The Pulitzer]`
9. Narrative Control — `2L > 5H xx SP-[Control the Narrative]`
10. Masterpiece in One — `j.H > 5L > 5H xx ULT-[The Masterpiece]`
11. Uppercut Climb — `2M (Down+Y) > jump-cancel > j.L > j.H`

---

# Do not generate

- Shoes, a clean-shaven face, or dropping the hoodie
- Readable English words in Verse Shift or The Masterpiece
- Sharing one punch sheet across 5L / 5L2 / 5L3 / 5M / air lights
- Colored backdrop, ground plane, drop shadow, watermark, labels, grid lines
