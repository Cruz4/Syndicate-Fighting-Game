# SYNDICATE — Commodious Spells sprite/action guide

Revised 19 October 2026. Planning only; no new sprites generated yet.

## Source authority and identity

The new SYNDICATE sprite brief overrides the old 22-action pack and the original 3D-only asset instructions. The current game uses camera-facing 2D fighters in a 3D arena. The attached five-pose image controls appearance and style; its magenta backdrop is not part of any export.

Preserve Jordie Cruz's approved likeness: slim athletic adult Black man, warm medium-brown skin, long face, oval gold-wire glasses, dark patterned head wrap, long brown-black locs, full dark beard with silver-grey chin patch. Black/violet split street-mage coat with fine gold trim, black pants, rune-lined black/violet high-tops and silver pendant. Glasses stay on through hitstun and knockout. Locs never detach from the scalp. Magic uses violet/silver/gold, abstract runes without readable letters. Premium crisp cel-shaded anime game art. STR3 / SPD4 / DEF3 / TECH5; Identity Mage / Adaptive Copy Fighter.

## Whole-bank size lock

| Property | Mandatory rule |
|---|---|
| Canvas | Every character cel: 512×512 RGBA PNG, real transparency. |
| Feet origin | Exactly `(256,430)` for every clip. This is the floor reference pivot, not a moving boot tip. |
| Standing height | Working interpretation of ambiguous “idle_top 320”: **320 px standing height**, crown about **y=110** above ground y=430. Do not put the crown at y=320. Calibrate this against retained idle before the first attack; freeze the resulting measurement for the entire bank. |
| Anatomical ruler | Lock head length, shoulder width, torso, upper/lower arms, thighs/shins and shoe length from the approved neutral pose. A punch cannot enlarge his head or torso. |
| Camera/facing | Same camera angle and zoom; face RIGHT throughout. |
| Grounded motion | Planted supporting sole meets y=430. Crouching bends joints rather than shrinking the drawing. |
| Airborne motion | Body may rise/rotate; pivot stays fixed. Never pin an airborne boot to the ground. |
| Fit | Aim for ~15% empty margin; complete locs, coat, hands, soles and contained FX. If reach does not fit, redesign its arc or separate large FX. Never shrink an individual move. Enlarging the canvas would require one change across the whole bank. |
| Forbidden | Per-frame OR per-clip auto-fit, bounding-box normalization, independent resize, crop-to-content or silhouette recentering. |
| Atlas processing | Equal source-cell coordinates and one calibrated pixel scale/pivot across clips. A sheet with changed zoom/anatomy must be redrawn; slicing alone does not enforce consistency. |
| Proposed QC | ≤2 px unintended grounded-pivot/sole drift; ≤2% change in comparable anatomical measurements. Check rotation/foreshortening against the actual pose, not total silhouette height. |

Acceptance test: idle → walk → jab → heavy → kick → idle at native scale. Extended limbs may enlarge the silhouette; the man himself must not grow. Overlay head/torso/shoe landmarks and inspect playback. Fixed canvas dimensions alone are insufficient.

## Workflow

1. Calibrate a registration record using existing idle and attached identity reference. Do not regenerate locomotion unless requested.
2. Generate **one clip per generation**, in the numbered queue below. Never combine different moves on a sheet.
3. Check every solid drawing for pose continuity, identity, scale, loc attachment, glasses, clean alpha and complete extremities. Redraw failures before proceeding.
4. Export separate numbered PNGs, timing metadata and preview for that clip; preserve original artwork/prompts.
5. Continue one action at a time when requested. Assemble one ZIP after acceptance, with no competing duplicate moves/animations folders.

Every extra cel is a new solid pose. No optical-flow morphing, ghost doubles, repeated drawings disguised as added frames or blur substitutes.

## Queue A — normals

Numbers are generation/review order. Timing is startup/active/recovery in **60 Hz gameplay ticks**, not unique drawing count. Levels and values are retained from the supplied live brief.

| # | Input · exact clip ID | Cels | Timing; level | Action |
|---|---|---:|---|---|
| 01 | 5L · `light_quick` | 8 | 4/4/8; mid | Short precise open-hand jab; extend/contact/retract, subtle loc response. |
| 02 | 5L2 · `light_b` | 8 | 3/4/8; mid | Opposite-shoulder cross; different hand, hip and startup from jab. |
| 03 | 5L3 · `light_c` | 8 | 6/4/11; mid | Wide hook/arc chain ender, larger torso rotation. |
| 04 | 5M · `elbow` | 14 | 5/4/10; mid | Compact rising close elbow, upward-forward drive. |
| 05 | 5K · `heavy_b` | 14 | 6/5/11; mid | Hip-driven standing kick; never a punch. |
| 06 | 5H · `heavy_normal` | 20 | 13/4/13; mid | Spinning forearm into palm; committed windup, drive, follow-through, loc whip. |
| 07 | 2L · `crouch_light` | 8 | 3/2/9; low | Low straight jab from compact crouch, directed toward legs. |
| 08 | 2K · `low_sweep` | 14 | 6/5/11; low | Grounded trip/sweep at floor line. |
| 09 | 2H · `crouch_heavy` | 20 | 9/4/13; mid | Rising heavy palm/forearm from crouch; launcher silhouette, not sweep. |
| 10 | j.L · `air_l` | 8 | 3/9/8; high | Short airborne jab. |
| 11 | j.M · `air_m` | 14 | 6/9/12; high | Air cross, different shoulder/hip from j.L. |
| 12 | j.H · `air_h` | 20 | 9/9/13; high | Biggest committed airborne swing. |
| 13 | j.K · `air_k` | 14 | 6/9/11; high | Hip/leg-driven air kick. |

Body is off ground during active air-attack cels. Compare the first three cels of every normal: each family must have a unique silhouette and mechanics. Changing glow is not a new move.

## Queue B — blocks, reactions and system

Explicit per-clip counts override broad class budgets: preserve the brief's 7/11/15 reaction counts.

| # | Clip ID | Cels | Action / playback |
|---|---|---:|---|
| 14 | `stand_block` | 8 | High guard, slight lean/breathing; loop, not idle freeze. |
| 15 | `crouch_block` | 8 | Compact low guard; loop, not lowered stand-block art. |
| 16 | `light_hit_reaction` | 7 | Small chest flinch, half-step, guard; glasses on. |
| 17 | `heavy_hit_reaction` | 11 | Strong stagger, head back, loc follow-through, catch balance; glasses on. |
| 18 | `knockout` | 15 | Buckle, fall on side, settle prone with locs around head; no getup, glasses on. |
| 19 | `chase` | 16 | Homing approach after launcher; locally anchored pursuit. |
| 20 | `crash` | 16 | Crash Grab: committed reaching grab lunge, no victim. |
| 21 | `exchange` | 16 | Guard-cancel vanish/swap, distinct from named teleports. |
| 22 | `reflect` | 16 | Clear projectile redirect gesture; projectile separate. |
| 23 | `surge` | 16 | Comeback power-up with contained flash, settle ready. |

No live startup/active/recovery values were supplied for these clips. Record animation playback separately; do not invent live frame data.

## Queue C — six regular specials

| # | Move · exact clip ID | Command | Cels | Timing; damage | Choreography |
|---|---|---|---:|---|---|
| 24 | Dread Lash · `dread_lash` | 236L | 20 | 12/6/18; 80 | Head windup, locs back, whip right, full tip extension/violet glint, retract/guard. Hair stays attached. |
| 25 | Mirror Step · `mirror_step` | 236H | 20 | 9/7/15; 58 | Set foot, low reflective lateral slide, cross body, emerge/turn to right-facing guard. Engine handles side-switch, local pivot fixed. |
| 26 | Rune Palm · `rune_palm` | 214K | 20 | 12/6/19; 70 | Gather, step/palm right, imprint event ahead of hand, retract/guard. Persistent sigil uses separate FX action 34. |
| 27 | Crossfade Lift · `crossfade_lift` | 623H | 20 | 12/6/17; 90 | Crouch coil, rising palm, attached loc helix, airborne twist, land/guard. |
| 28 | Double Take · `double_take` | 214L | 20 | 14/7/25; 58 | Abstract mirrored silhouette, violet shards, reform/step out. One real body; reflection faint and non-solid. |
| 29 | Identity Guard · `identity_guard` | 236K | 20 | 9/14/18; 0 | Frame face, violet glasses gleam, small mirrored ward, turn/deflect, counter-palm/guard. |

Many Faces style-super (500 meter) reuses **Mirror Step → Dread Lash → Crossfade Lift**. It is not a blended new clip or three duplicates. Their silhouettes remain distinct. “Y-style steps” are mentioned without extra clip IDs; no unnamed additional clips are invented.

## Queue D — supers and finisher

| # | Move · exact clip ID | Command | Cels | Timing; damage | Choreography |
|---|---|---|---:|---|---|
| 30 | Borrowed Face Activation · `borrowed_face_activation` | 236236L | 24 | 19/0/19; 0 | Raise pendant, reflective aura, loc lift, opaque violet mirror outline, blank faceless silhouette. No invented opponent. |
| 31 | Borrowed Face Reversion · `borrowed_face_reversion` | Auto at 15 s | 20 | Not supplied | Blank silhouette, shards peel, original face/locs/coat return, confident guard. Distinct drawings, not simply reversed playback. |
| 32 | Dread Constellation · `dread_constellation` | 214214L | 24 | 46/16/30; 230 | Charge, attached radial loc constellation, abstract star-runes at tips, multi-angle lashes, flashes, retract/guard. |
| 33 | House Of Many Faces · `house_of_many_faces` | 236236H | 24 | 87/31/56; 420 | Pendant flare, narrow mirror doorway/corridor, faint faceless reflections, attack flashes, final palm, shatter and finish. One real Commodious. |

Large mirror architecture must not force fighter rescaling. No opponent, victim, copied portrait, blood, gore, text, HUD or floor in character art.

Borrowed Face copies the opponent for **900 ticks / 15 seconds**. Engine switches to the opponent's existing sprite bank with the same ground line, retains health/meter, blocks nested copy/copied finishers/permanent state changes and renders the countdown in HUD. This pack only draws activation and reversion; it does not redraw every opponent.

## Queue E — separate FX

| # | Effect / folder | Cels | Rule |
|---|---|---:|---|
| 34 | Rune Palm Sigil · `fx/rune_palm_sigil` | 6 | Materialize, pulse, prime, peak, **burst on cel 5**, dissipate. Abstract violet rune; no letters/body/text. World-fixed after imprint, even if fighter walks away. Delayed hit at **18 gameplay ticks** from imprint. |

Document FX spawn pivot/world attachment independently of fighter feet. Six FX cels do not mean six gameplay ticks. Any other large FX layers require their own explicit budgets before adding generation tasks.

## Retained locomotion — no regeneration unless requested

| Clip | Brief-reported cels | Notes |
|---|---:|---|
| `idle` | 16 | Confident arcane guard, finger circles, shoulders breathe, loc tips float, coat sway, planted feet. Scale reference. |
| `walk_forward` | 16 | Controlled rightward walk, open hands, loc lag/swing. |
| `walk_backward` | 16 | Retreat left, facing right. |
| `run` | 16 | Faster gait, same scale/facing. |
| `crouch` | 7 | Compact guarded crouch, locs above floor. |
| `jump` | 15 | Load/push/rise/apex/descent/soft land/guard. |
| `dash` | 11 | Low burst, streaming locs, brake/recover. |
| `charge` | Exists; unspecified | Pressure charge; inspect before assigning count. |
| `teleport` | 15 | Generic violet system vanish, not Mirror Step. |
| `counter_parry` | 11 | Generic open-palm parry, not Identity Guard. |

These are brief-reported inventory, not verified existing-file quality. Audit before mixing with new clips; flag scale failures for requested correction rather than silently regenerating. Legacy `aerial_attack` (15-cel diagonal heel strike) stays reference-only; live air buttons use four dedicated clips.

## Smoothness and timing

More drawings alone do not guarantee smoothness. Preserve anticipation, coherent arcs/spacing, weight transfer, contact, follow-through and settled recovery. Fast attacks must stay fast.

Allocate drawings among startup/active/recovery with integer 60Hz holds matching live phase sums. Example **5L: 8 cels / 16 ticks**: three startup drawings held `1,1,2`, two active drawings held `2,2`, three recovery drawings held `2,3,3`. This preserves **4/4/8** without slowing the move. Author each move's allocation separately; do not apply a blanket FPS that changes combat timing.

Loops must pass last-to-first playback. Attacks/reactions play once; knockout ends in a held prone pose. Check native speed and frame stepping. Reject unintended scale/root drift, clipping, neighbor fragments, detached locs, missing glasses, anatomical discontinuities and dirty alpha.

## Supplied live combo context

| Route | Sequence |
|---|---|
| Loc-Line Opening | `2L > 5L > 5H xx [Dread Lash]` |
| Mirror-Side Script | `66 > 6L xx [Mirror Step] > 5L > 5H` |
| Sigil Delay | `[Rune Palm] > 44 > 5H > delayed rune hit > [Dread Lash]` |
| Crossfade Crown | `2H xx [Crossfade Lift] > j.H > j.L` |
| Double-Take Ambush | `j.H > 5L xx [Double Take] > 6H > [Rune Palm]` |
| Read-and-Return | `[Identity Guard] > 66 > 5H xx [Dread Lash]` |
| Active-Loc Relay | `[Dread Lash] (tip) > 66 > 2L > 5H xx [Crossfade Lift]` |
| Borrowed Face Window | `5L > 5H xx SP-[Borrowed Face]` |
| Dread Constellation Lock | `[Rune Palm] (delayed) > 5H xx SP-[Dread Constellation]` |
| Many Faces Finale | `j.H > 5L > 5H xx ULT-[House of Many Faces]` |

Reuse accepted standalone clips, never redraw entire combos. `6L`, `6H` and backdash `44` have no distinct art mapping in the new brief: preserve route inputs and resolve their engine aliases before import, rather than inventing extra moves. These are supplied routes, not a claim of engine-tested links.

## Files and handoff

One character root: `animations/<exact_clip_id>/frames/0001.png` onward; `animation.json` and preview beside frames. Separate FX: `fx/rune_palm_sigil/frames/`. No duplicate moves/animations banks. Export individual PNGs even if source atlases are used internally.

Metadata: canvas/pivot, scale-reference measurements, facing, cel count, ordered files, loop/one-shot, per-cel hold ticks, supplied phase timing, contact/imprint/transform events and FX dependencies. Retain source prompts, hashes and a completion checklist. Final one-ZIP delivery must pass PNG decoding, alpha-edge checks, archive CRC and full extraction.

## Scope and starting point

**33 new character clips + 1 FX clip = 34 generation/review actions. 511 character cels + 6 FX cels = 517 new PNGs.** Existing locomotion and legacy air reference are excluded. Corrections or separately specified additional FX may require further generations.

First calibrate the retained idle, then start **01 — 5L / light_quick, 8 cels**. Proceed one clip at a time from this queue.
