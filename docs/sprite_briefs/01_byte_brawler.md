# SYNDICATE — Byte Brawler sprite brief

You are generating **production 2D fighting-game animation cels**, not concept art and not a comic page. This game is a **3D arena fighter** (Power Stone movement, Mortal Kombat links, Tenkaichi flash) that draws each fighter as a **camera-facing 2D sprite**. The sprite must read as a neon arcade-hacker gadget zoner from a **side-view fighting-game camera**.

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
- **Teleport / parry / buff** — no opponent in the art. Show only Byte Brawler and contained FX.

Do **not** draw the opponent, hit sparks on a victim, blood, text, HUD, floor, or a background. Hurtboxes are authored later from the PNG alpha. Visor stays on in every cel, including hitstun and knockout.

## Hard production rules

| Rule | Value |
| --- | --- |
| Canvas | **512×512 PNG**, real transparent alpha |
| Feet origin | **x = 256, y = 430** (ground line). Do not recenter per pose |
| Standing height | Crown sits near **idle_top 320**. The fighter does not grow or shrink |
| Facing | **Always face RIGHT** |
| Style | Premium crisp **cel-shaded anime game** art. Same identity, same costume, every cel |
| FX palette | Cyan / yellow / electric blue. Pixel grit, not rainbow soup |
| Hair / silhouette | Short cyan-tipped curls stay on the head. Pixel trails are FX, not detached hair |
| Spacing | Whole body + costume + FX stay inside the cell. ~15% empty margin. No cropped soles |
| Cel quality | Every extra frame is a **new solid pose**. No optical-flow morphs, no ghost doubles, no motion-blur smears as a substitute for a pose |

**Cel budgets (current engine bible, use these, not the old 4–8 pack counts):**

| Class | Cels | Clips |
| --- | --- | --- |
| Quick | **8** | lights, 2L, j.L, both blocks |
| Medium | **14** | 5M, 5K, 2K, j.M, j.K |
| Long | **20** | heavies, all 6 regular specials, Y-style steps |
| Super / finisher | **24** | Viral Upload, The Trendsetter, Global Sync |
| System | **16** | Chase, Crash Grab, Exchange, Reflect, Surge |

## Character lock — Byte Brawler

- **Identity:** Light-skinned Black male arcade hacker. Slender digital trickster.
- **Stats:** STR 2 / SPD 4 / DEF 2 / TECH 5. Digital Trickster / Gadget Zoner
- **Face:** Light-brown skin visible on the lower face and hands, short tightly curled black hair with electric-cyan tips, giant yellow plastic visor covering the upper face.
- **Costume:** High-collared 90s neon-blue and yellow windbreaker, loose black tech pants, bulky high-tops with glowing pixel-grid screens.
- **Idle:** Cocky arcade guard. Visor gleams. Fingers twitch like they are on a pad. Jacket hem pops.
- **Reference:** `tools/ai_ground/byte_brawler.jpg` (plus air/crouch refs if attached). If a reference image is attached, that face and costume win.
- Pixel trails and gadgets stay contained. No readable UI text.

---

# CURRENT LIVE MOVESET

Notation: `5` stand, `2` crouch, `j` jump, `6` forward, `4` back, `66` dash. `L M H K` = light / medium / heavy / kick. `236` QCF, `214` QCB, `623` DP. Numbers are **startup / active / recovery** from the live fighter JSON. Copy them. Do not invent, round, or rewrite those ticks.

## Stance / locomotion (already have art; regenerate only if asked)

| Clip | Cels now | Pose |
| --- | --- | --- |
| `idle` | 8 | Cocky arcade guard loop; visor gleam, finger twitches |
| `select` | 8 | Character-select showcase loop. Same fighter, slightly more posed for the camera than idle. |
| `walk_forward` | 6 | Bouncy forward walk, jacket pop, visor catching light |
| `walk_backward` | 6 | Retreat left, still facing right, cautious hacker steps |
| `run` | 6 | Faster glitchy run, same facing |
| `crouch` | 4 | Compact crouch behind the visor, hands ready on imaginary pads |
| `jump` | 6 | Crouch, spring, apex, descend, land, guard. **Exactly 6 cels:** 1 crouch load, 2 takeoff, 3 apex, 4 descend, 5 landing compression, 6 recover. The engine plays cels 5-6 on touchdown, so they must be planted-feet poses. |
| `jump_forward` | 14 | Forward jump (up + forward). Rise body-forward with legs trailing, tuck, **drawn** full front flip at the apex (four ~90° poses — never rotate the PNG), open out, braking landing (legs forward, torso back), recover. **14 cels.** Face RIGHT. See ANIMATION_BIBLE § Jump arcs. |
| `jump_backward` | 14 | Back jump (up + back). Rise body-back with legs forward while still facing the opponent, tuck, **drawn** full backflip at the apex (four ~90° poses), open out, settling landing, recover. **14 cels.** Face RIGHT every cel. See ANIMATION_BIBLE § Jump arcs. |
| `dash` | 6 | Low forward slide-dash, pixel dust, brake, recover |
| `charge` | 6 | Forward pressure lean |
| `teleport` | 6 | Generic short cyan glitch vanish (system; not Data Stream) |
| `counter_parry` | 6 | Generic console-guard parry (system; Console Parry is the named version) |

Generate missing or short locomotion to a readable loop. Do not change his scale.

## Normals — unique button families

| Input | Clip | Frames | Level | Pose the art must show |
| --- | --- | --- | --- | --- |
| **5L** | `light_quick` | 3/2/9 · **8 cels** | mid | Fast jab past the visor. Short straight. Pixel flick on the fist. |
| **5L2** | `light_b` | 5/4/8 · **8 cels** | mid | Opposite-shoulder cross. Other hand, other hip. Not the jab. |
| **5L3** | `light_c` | 6/3/11 · **8 cels** | mid | Wide hook ender. Bigger swing than 5L/5L2. |
| **5M** | `elbow` | — · **14 cels** | mid | Rising close elbow. Compact in-fighting. |
| **5K** | `heavy_b` | 9/5/14 · **14 cels** | mid | Hip-driven kick. This is a kick, never a punch. |
| **5H** | `heavy_normal` | 9/6/14 · **20 cels** | mid | Committed heavy punch with a chunky 8-bit follow-through. |
| **2L** | `crouch_light` | 3/2/9 · **8 cels** | **low** | Low straight jab from crouch. |
| **2K** | `low_sweep` | 6/5/11 · **14 cels** | **low** | Grounded trip / sweep along the floor line. |
| **2H** | `crouch_heavy` | 9/6/17 · **20 cels** | mid | Low rising heavy from crouch. Launcher-ish, not a sweep. |
| **2M / Down+Y** | `uppercut` | 7/4/18 · **20 cels** | mid | Arcade insert-coin rising punch: crouch, glitch-fist skyward, apex hover so he can jump-cancel into air buttons. |
| **j.L** | `air_l` | 3/9/9 · **8 cels** | high | Air jab. Distinct from the other three air attacks. |
| **j.M** | `air_m` | 6/9/17 · **14 cels** | high | Air cross / medium. Different pose from j.L. |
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
| `air_parry` | **8** | Airborne console-guard brace, knees tucked, catch, reset. No opponent. |
| `throw` | **16** | Collar-tilt grab, short barrel roll, toss the way the stick points. No opponent body. Input **L+K / X+A**. Stick aims left / right / up. |
| `grabbed` | **14** | Visor yanked, feet leaving the floor, hands reaching, surprised hold. |
| `thrown` | **14** | Tumble through pixel dust, limbs loose, facing right. |
| `thrown_up` | **14** | Launched straight up, visor flashing, compact then stretch. |
| `parry_stun` | **8** | Hands pop off imaginary pads, visor flare, half-step surprise. Not a dizzy swirl. |

## Regular specials (6)

| Move | Command | Clip | Kind | Frames | Damage | What to draw |
| --- | --- | --- | --- | --- | --- | --- |
| **Byte Kick** | `236K` | `byte_kick` | strike | 6/5/18 · **20 cels** | 75 | Hop kick that leaves a trailing 8-bit pixel ribbon. Trail is FX or contained pixels. Body stays whole. |
| **Web Dash** | `66M` | `web_dash` | dash | 5/8/15 · **20 cels** | 61 | Forward slide that ducks under highs. Low profile, jacket streaming. |
| **Console Parry** | `214M` | `console_parry` | parry | 5/2/20 · **20 cels** | 0 | Handheld-console guard stance. No opponent. |
| **Retro Uppercut** | `623H` | `retro_uppercut` | rising | 7/7/22 · **20 cels** | 84 | Rising fist stylized like an arcade insert-coin uppercut. |
| **Data Stream** | `22M` | `data_stream` | teleport | 10/7/28 · **20 cels** | 54 | Short forward teleport leaving a cyan glitch afterimage. Same root. |
| **Grid Sweep** | `214K` | `grid_sweep` | strike | 8/6/24 · **20 cels** | 75 | Low crouch sweep; contained grid-floor marks, no readable text. |

**Style super steps (Pixel Storm, 500 meter):** Data Stream → Byte Kick → Retro Uppercut. Those steps must stay visually distinct so a chained style reads as different actions.

## Supers + finisher

| Move | Command | Clip | Kind | Frames | Damage | What to draw |
| --- | --- | --- | --- | --- | --- | --- |
| **Viral Upload** | `236236L` | `viral_upload` | projectile super | 12/6/23 · **24 cels** | 216 | Throws an exploding retro handheld console. Console is the projectile; no victim. |
| **The Trendsetter** | `214214L` | `the_trendsetter` | projectile super | 20/6/21 · **24 cels** | 216 | Summons a flying pixel drone that drops a flashbang. Drone + flash only. |
| **Global Sync** | `236236H` | `global_sync` | strike finisher | 38/12/9 · **24 cels** | 394 | He summons a collapsing 1990s desktop monitor. No opponent trapped in the art. |

## Separate FX (not on the character sheet)

- **console_projectile** — Thrown retro handheld console, 6 cels. No body.
- **console_explosion** — 8-cel explosion when the console hits.
- **flashbang** — 6-cel drone flash. Abstract light, no text.
- **pixel_drone** — Flying pixelated drone.
- **pixel_kick_trail** — 8-bit ribbon for Byte Kick.
- **glitch_transition** — Cyan dissolve used by Data Stream / system vanish.
- **global_sync_monitor** — Collapsing 90s monitor. No readable desktop icons/words.
- **global_sync_detonation** — Monitor detonation burst.

---

# How to generate each move

Master prompt (prepend to every clip):

```text
Use case: stylized-concept. Production 2D fighting-game sprite cels for BYTE BRAWLER.
The attached image is the exact character identity and costume; preserve face and all design features.
Subject is the SAME slender light-skinned Black male arcade hacker: light-brown skin, cyan-tipped black curls, giant yellow visor, blue/yellow high-collar windbreaker, loose black tech pants, pixel-screen high-tops.
Premium crisp detailed cel-shaded anime game artwork. Face RIGHT. 512x512 feel, feet on a fixed ground line
(origin x=50% width, ground ~82% height). Same body scale in every cel. Transparent alpha, no background,
no floor, no shadow, no text, no opponent, no extra solid people. Whole figure + costume + FX fully inside
the cell. Every cel is a new solid pose, not a blur or crossfade.
```

Then append **one** ACTION line:

Shared system standby (generate these too):
- **2M / uppercut (20):** `Arcade insert-coin rising punch: crouch, glitch-fist skyward, apex hover so he can jump-cancel into air buttons.`
- **Throw / throw (16):** `Collar-tilt grab, short barrel roll, toss the way the stick points. No opponent body.`
- **grabbed (14):** `Visor yanked, feet leaving the floor, hands reaching, surprised hold.`
- **thrown (14):** `Tumble through pixel dust, limbs loose, facing right.`
- **thrown_up (14):** `Launched straight up, visor flashing, compact then stretch.`
- **air_hit_light (8):** `Airborne light pop. Tumble through pixel dust, limbs loose, facing right. Limbs loose and folding. Not a stand-flinch. Not knockout.`
- **air_hit_heavy (14):** `Launched crumple. Tumble through pixel dust, limbs loose, facing right. Body folds; ragdoll arc; never a stiff horizontal board.`
- **air_tumble (14):** `Falling ragdoll loop. Tumble through pixel dust, limbs loose, facing right. Limbs flop out of phase. Do not reuse knockout.`
- **air_parry (8):** `Airborne console-guard brace, knees tucked, catch, reset. No opponent.`
- **parry_stun (8):** `Hands pop off imaginary pads, visor flare, half-step surprise. Not a dizzy swirl.`
- **jump_forward (14):** `Crouch, spring, apex, descend, land, guard. Diagonal forward jump per ANIMATION_BIBLE Jump arcs: crouch takeoff leaning forward with legs trailing, tuck, draw a full 360° front somersault at the apex in four distinct poses (the game never rotates the PNG), open out, fall, land with legs forward and torso leaning back, compress, recover to guard. Costume, hair, weapons, and props trail the flip. Face RIGHT every cel.`
- **jump_backward (14):** `Crouch, spring, apex, descend, land, guard. Diagonal back jump per ANIMATION_BIBLE Jump arcs: takeoff leaning back with legs thrown forward while still facing right at the opponent, tuck, draw a full 360° backflip at the apex in four distinct poses, open out, fall, skid-brace landing, recover. Never turn to face left.`

Existing kit:

- **5L / light_quick (8):** `fast visor-line jab: guard, extend, contact, retract; short straight punch family.`
- **5L2 / light_b (8):** `opposite-shoulder cross. Different hand and hip from the jab.`
- **5L3 / light_c (8):** `wide arc hook ender. Bigger swing, not a jab copy.`
- **5M / elbow (14):** `rising close elbow. Compact in-fighting.`
- **5K / heavy_b (14):** `hip-driven standing kick. This is a kick, never a punch.`
- **5H / heavy_normal (20):** `committed heavy punch with chunky 8-bit follow-through.`
- **2L (8):** `crouch light: low straight jab from a compact crouch.`
- **2K (14):** `grounded trip sweep along the floor line.`
- **2H (20):** `crouch heavy: low rising punch that lifts, not a sweep.`
- **j.L / j.M / j.H / j.K:** `four different airborne poses. j.K is a kick. j.H is the biggest.`
- **Byte Kick (20):** `hop kick with a contained 8-bit pixel trail; land, guard.`
- **Web Dash (20):** `low forward slide under highs, jacket streaming, brake, recover.`
- **Console Parry (20):** `handheld-console guard stance, catch, reset. No opponent.`
- **Retro Uppercut (20):** `arcade rising fist: crouch, launch, fully extended, land, guard.`
- **Data Stream (20):** `cyan glitch vanish and reform a short step forward; one body per cel.`
- **Grid Sweep (20):** `low crouch sweep with contained grid marks; no readable text.`
- **Viral Upload (24):** `throw exploding retro handheld; no victim.`
- **The Trendsetter (24):** `summon pixel drone, drop flashbang; no victim.`
- **Global Sync (24):** `summon collapsing 90s monitor and detonation; no opponent, no readable UI.`

---

# Combo context (why some poses must look cancelable)

These are his live named routes. Art does not need to show the combo, but recoveries should return to a stance that can dash or cancel:

1. Pixel Pop — `2L > 5L > 5H xx [Byte Kick]`
2. Popup Skip — `66 > 6L > 5H xx [Web Dash] > 2L xx [Grid Sweep]`
3. Mirror Buffer — `[Console Parry] > 66 > 5H xx [Retro Uppercut]`
4. Arcade Launcher — `2H xx [Retro Uppercut] > j.H > j.L`
5. Backdoor Cross — `j.H > 5L > 6H xx [Data Stream] > 2L`
6. Glitch Sweep — `44 > 2L > 5L xx [Grid Sweep] > 66 > 5H`
7. Lag Spike — `[Web Dash] > 5L > 5H xx [Byte Kick]`
8. Viral Payload — `2L > 5H xx SP-[Viral Upload]`
9. Drone Screen — `j.L > 5L > 5H xx SP-[The Trendsetter]`
10. Global Sync Lock — `2L > 5L > 5H xx ULT-[Global Sync]`
11. Uppercut Climb — `2M (Down+Y) > jump-cancel > j.L > j.H`

---

# Do not generate

- A different hacker in a yellow visor
- Removing the visor, or generating him with dark-brown skin
- Readable desktop icons, logos, or HUD text
- Sharing one punch sheet across 5L / 5L2 / 5L3 / 5M / air lights
- Colored backdrop, ground plane, drop shadow, watermark, labels, grid lines
