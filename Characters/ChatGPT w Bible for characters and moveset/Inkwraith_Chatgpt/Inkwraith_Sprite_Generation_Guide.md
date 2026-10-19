# INKWRAITH — One-Clip Sprite Generation Guide

Version: 1.1 · 2026-10-19  
Scope: **42 main animation clips · 652 planned unique cels · one clip per generation.**  
Status: Clip 01 (idle) generated and exported as 14 separate PNGs in a ZIP for review. Clips 02–42 remain pending.

## Required delivery format

**Deliver one ZIP per move/action. Each ZIP must contain every cel as a separate, consistently aligned transparent 512 × 512 PNG. A single image containing all poses does not fulfill delivery.**

Preserve identical canvas dimensions, character scale, facing, origin and ground baseline across the frames and across later move packs. Number the individual PNGs in playback order. Include simple import metadata when useful. An atlas may be an internal generation intermediate, but extract and validate the individual frames before delivering the ZIP. Do not deliver an atlas as the sole asset.

Current package: `Inkwraith_01_Idle_14_Frames.zip` — 14 PNGs plus `manifest.json` and `README.txt`. The PNGs were exported with one shared transform for all poses; there is no per-frame auto-fit or recentering.

## Source and count rules

This guide follows `20_inkwraith.md`, `ANIMATION_BIBLE.md` and the Inkwraith identity in `updated-character_roster_blueprint.md`. The character-specific production brief and Animation Bible govern the 2D sprite workflow where the older general 3D arena brief or roster's earlier short-pack targets conflict.

All 42 current main clips are retained. The character brief lists ten existing locomotion/system placeholder clips; this guide includes their regeneration so the complete set can share one approved design and smoother motion. It does not claim those existing assets were inspected.

Combat, block, reaction, system, special, super and finisher counts are taken exactly from the character brief: **8 / 14 / 20 / 16 / 24**, as applicable. The ten movement-section counts marked **\*** are proposed upgraded drawing targets because the supplied brief gives their current short counts rather than replacement budgets. They are planning choices, not claims about existing engine assets.

| Group | Clips | Planned unique cels |
| --- | ---: | ---: |
| Stance / movement / generic teleport and parry | 10 | 156* |
| Standing, crouching and aerial normals | 13 | 170 |
| Blocks and hit/defeat reactions | 5 | 54 |
| Chase / Crash / Exchange / Reflect / Surge | 5 | 80 |
| Regular specials | 6 | 120 |
| Supers and finisher | 3 | 72 |
| **Total** | **42** | **652** |

**Cels are unique drawings, not gameplay ticks.** Combat stays at 60 Hz. The separate startup / active / recovery values below are preserved; adding drawings does not authorize slowing down a light attack, changing a hitbox window or extending recovery. Playback holds and pose timing are authored separately.

## Character and size lock

- **Identity:** a fully nonhuman living graffiti spirit peeled from a subway mural. Black liquid ink, ultraviolet spray paint, torn wheatpaste poster layers, abstract wildstyle strokes and a mask-like calligraphic face. No ordinary human skin, human hair, machinery or robot parts.
- **Reference:** sheet 01 establishes the initial design and neutral stance if no approved Inkwraith image is supplied. Once approved, reuse that exact image as the identity reference for every later generation. Do not use Commodious Spells or another fighter as the appearance reference.
- **Style:** crisp, premium cel-shaded anime game art, consistent outlines, material colors and side-view camera. Face **RIGHT** in every cel, including backward walking.
- **Final cel target:** 512 × 512 PNG with real transparent alpha. Fixed virtual feet/root origin **(256, 430)**.
- **Neutral standing size:** target feet-to-crown height **320 px**, placing the neutral crown near **y = 110** on a 512 px canvas. Treat the bible's 320 as height, not a crown coordinate.
- Lock mask size, neutral torso width, limb thickness and neutral proportions to the approved idle reference. Neither the camera nor the character scale changes between clips.
- A crouch, bend, jump or fallen pose changes the silhouette naturally. Named transformations may intentionally redraw the body; the returned neutral body must match the reference.
- Keep the same pivot and virtual ground line. Airborne feet lift naturally; never move the pivot to follow them.
- Never individually auto-fit, trim, rescale or recenter cels. Leave clear transparent padding around every extremity and effect; aim for roughly 15% where compatible with the full pose.
- No scenery, floor plane, cast shadow, opponent, HUD, text, readable tags, labels, watermarks or panel borders in the sprite art. A spectral train or conjured mural fragment is a move effect, not an environment backdrop.
- Keep large traveling hazards and cinematic effects separate when they cannot fit without shrinking the fighter. Supplemental FX require their own later sheets; do not enlarge the character canvas to fit a subway car.

## Numbered generation queue

Read the separate numbered PNGs in ascending filename order. One row here is one complete clip delivered as its own ZIP. Exported means the frame files are packaged and technically checked; visual acceptance remains a separate review.

The timing column uses **startup / active / recovery gameplay ticks** from the supplied brief. A dash means no timing was supplied. An 8-cel light and a 24-cel super have different drawing counts because their actions differ; the number of clips remains 42.

| # | Engine clip | Input | Cels | Gameplay timing | Action / silhouette | Status |
| --- | --- | --- | ---: | --- | --- | --- |
| 01 | `idle` | — | 14* | — | Wet-paint guard loop; small weight shifts, mask strokes redraw, poster edges breathe. | Exported for review |
| 02 | `walk_forward` | — | 14* | — | Walk right with a clear contact, compression, passing and lift cycle; poster layers follow. | Pending |
| 03 | `walk_backward` | — | 14* | — | Guarded retreat left while still facing right; distinct backward footwork. | Pending |
| 04 | `run` | — | 20* | — | Fast peeling stride; solid contact and flight poses with trailing ink detail. | Pending |
| 05 | `crouch` | 2 | 8* | — | Controlled descent into a puddle-low crouch; keep the mask readable. | Pending |
| 06 | `jump` | j. | 20* | — | Anticipation, peel-rise, airborne arc, landing compression and guarded recovery. | Pending |
| 07 | `dash` | 66 | 20* | — | Low ink dash with anticipation, drive, braking and return to guard. | Pending |
| 08 | `charge` | — | 14* | — | Forward tag-pressure lean; build and sustain tension with wet-paint movement. | Pending |
| 09 | `teleport` | System | 16* | — | Generic wall-flatten vanish and re-form at the fixed root; different from named Wallfade. | Pending |
| 10 | `counter_parry` | System | 16* | — | Generic wet-coat brace and release; separate from Fresh-Coat Counter. | Pending |
| 11 | `light_quick` | 5L | 8 | 4 / 3 / 10 | Short wet-paint jab with compact straight extension. | Pending |
| 12 | `light_b` | 5L2 | 8 | 4 / 3 / 10 | Opposite-shoulder cross with a different hip turn and opening poses. | Pending |
| 13 | `light_c` | 5L3 | 8 | 5 / 4 / 12 | Wide hook ender; a clear curved swing rather than another jab. | Pending |
| 14 | `elbow` | 5M | 14 | 5 / 4 / 10 | Close rising ink elbow with a compact bent-arm silhouette. | Pending |
| 15 | `heavy_b` | 5K | 14 | 7 / 4 / 14 | Hip-driven standing kick; clearly leg-led, never a punch. | Pending |
| 16 | `heavy_normal` | 5H | 20 | 10 / 5 / 16 | Committed heavy paint-blade smash with a large wind-up. | Pending |
| 17 | `crouch_light` | 2L | 8 | 4 / 3 / 10 | Low jab from crouch directed toward the opponent's legs. | Pending |
| 18 | `low_sweep` | 2K | 14 | 8 / 4 / 16 | Grounded sweep across the floor line with clear trip reach. | Pending |
| 19 | `crouch_heavy` | 2H | 20 | 10 / 4 / 18 | Heavy rising strike from crouch; launcher silhouette, distinct from sweep. | Pending |
| 20 | `air_l` | j.L | 8 | 4 / 6 / 8 | Compact airborne jab; body visibly lifted from the baseline. | Pending |
| 21 | `air_m` | j.M | 14 | 6 / 6 / 10 | Air cross with stronger torso rotation and a distinct silhouette. | Pending |
| 22 | `air_h` | j.H | 20 | 8 / 8 / 10 | Largest airborne heavy swing with committed follow-through. | Pending |
| 23 | `air_k` | j.K | 14 | 6 / 6 / 10 | Airborne hip-and-leg kick; readable leg extension. | Pending |
| 24 | `stand_block` | Hold back | 8 | Loop | High guard with slight recoil and lean-back; a living loop. | Pending |
| 25 | `crouch_block` | Down + back | 8 | Loop | Compact low guard with its own drawings and stance. | Pending |
| 26 | `light_hit_reaction` | — | 8 | — | Small flinch, half-step balance correction and guarded recovery. | Pending |
| 27 | `heavy_hit_reaction` | — | 14 | — | Strong stagger, catch balance and return to guard. | Pending |
| 28 | `knockout` | — | 16 | — | Loss of balance, fall, impact and settled defeat; no getup. | Pending |
| 29 | `chase` | System | 16 | — | Homing approach dash after a launcher; distinct from normal dash. | Pending |
| 30 | `crash` | System | 16 | — | Crash Grab: committed reaching grab lunge; no opponent drawn. | Pending |
| 31 | `exchange` | System | 16 | — | Guard-cancel vanish and re-form; no second solid body. | Pending |
| 32 | `reflect` | System | 16 | — | Distinct projectile-turning gesture with contained ink arc. | Pending |
| 33 | `surge` | System | 16 | — | Comeback power-up stance; controlled UV and ink pulse. | Pending |
| 34 | `tag_slash` | 236L | 20 | 6 / 5 / 16 | Tag Slash: one arm redraws into a long wet-paint blade. | Pending |
| 35 | `drip_trip` | 214K | 20 | 6 / 5 / 16 | Drip Trip: send a crawling ink puddle along the floor line. | Pending |
| 36 | `paste_up_pounce` | 236K | 20 | 6 / 5 / 16 | Paste-Up Pounce: fold into a poster, glide, then unfold into an overhead strike. | Pending |
| 37 | `wildstyle_rise` | 623H | 20 | 7 / 8 / 20 | Wildstyle Rise: erupt upward as interlocking abstract graffiti shapes. | Pending |
| 38 | `wallfade` | 22M | 20 | 8 / 0 / 16 | Wallfade: flatten into a painted mark and emerge; retain the root and one body per cel. | Pending |
| 39 | `fresh_coat_counter` | 214M | 20 | 1 / 12 / 18 | Fresh-Coat Counter: wet paint receives an implied impact and redraws outward. | Pending |
| 40 | `whole_car` | 236236L | 24 | 12 / 8 / 22 | Whole Car: summon a spectral graffiti subway car; no passengers or victim. | Pending |
| 41 | `blackbook_riot` | 214214L | 24 | 12 / 8 / 22 | Blackbook Riot: animate abstract painted hazard sketches; no scenery backdrop. | Pending |
| 42 | `last_piece` | 236236H | 24 | 32 / 12 / 10 | Last Piece: conjure a contained living-mural effect and rip it open; no victim portrait. | Pending |

## How each clip will be built

1. Announce the next queue number, clip name and cel target.
2. Use the approved idle image as the character reference, plus an accepted relevant pose when useful. Keep the identity reference present.
3. Generate only that clip, using the exact planned number of distinct ordered poses. Export every cel as its own transparent 512 × 512 PNG with the shared scale and origin. If an atlas was used internally, extract its frames before delivery.
4. For attacks, show anticipation/startup, readable contact/active pose and retraction/recovery. Make the first three cels visually distinct from every other attack's opening.
5. For loops, keep the end-to-start transition smooth without padding with duplicate endpoint drawings. For defeat, end settled; do not loop or get up.
6. Review count, order, silhouette, anatomy/paint continuity, scale and framing. Validate PNG dimensions and alpha, check the ZIP opens, and verify that every planned PNG is inside it. Deliver the ZIP. Correct a failed clip before treating it as accepted.
7. Mark it complete only after acceptance. Continue to the next queue item when the user says “go on.”

## Clip 01 — idle — first generation brief

**Target:** 14 unique cels of the wet-paint guard.

Movement beats: relaxed guarded setup → slight weight transfer and flex → poster-edge lag and internal ink circulation → restrained mask-stroke redraw → return toward the starting guard.

The feet remain anchored. The neutral head size, torso dimensions and character height stay stable. Drips and poster edges move without introducing a second body, falling off-canvas or turning into a blur. Preserve a readable face motif even while the calligraphy redraws. Use no readable lettering.

This first accepted clip becomes the appearance and scale reference for sheets 02–42. No separate concept-sheet generation is required.

## Quality gate for every sheet

- [ ] Exact cel count and unambiguous playback order.
- [ ] Each cel is a distinct solid pose; no cloned padding, crossfade doubles, optical-flow morphs or blur substitutes.
- [ ] Same mask design, palette, neutral proportions and poster/ink material language as the reference.
- [ ] Fixed scale, camera, pivot and baseline; no automatic centering or pose-by-pose zoom.
- [ ] One body per cel; intentional flattening or folding remains a single transforming subject.
- [ ] Clear attack phase progression, correct low/air/kick silhouette and a usable end pose.
- [ ] First-three-cel signature unique for every attack and both blocks.
- [ ] Full figure and contained effects visible with transparent padding; no clipped feet, hands or paint blades.
- [ ] Real PNG alpha; no painted checkerboard, backdrop, text, grid, shadow or opponent.
- [ ] One ZIP delivered for this action, containing every numbered cel as a separate PNG; archive integrity checked.
- [ ] Loop wrap checked where applicable; knockout remains down.

A generated contact sheet does not satisfy the delivery format. Production acceptance requires separate PNGs in a ZIP and verification of their final 512 × 512 dimensions, alpha and shared pivot after any slicing. Do not claim those checks passed from an attractive preview alone.

## Export conventions

Suggested character folder: `inkwraith/`. Use the exact engine clip names from the queue, with ordered cel filenames such as `inkwraith_idle_001.png` through `inkwraith_idle_014.png`. Clip-specific directories may be used to avoid renaming engine keys.

Do not embed numbers or labels in the art itself. Preserve the full 512 × 512 transparent canvas for each cel. Metadata may record queue ID, clip, cel count, source identity image, fixed origin, drawing order, timing and acceptance status.

## Existing routes, legacy material and optional FX

- **Wildstyle style-super steps:** use `tag_slash` → `wallfade` → `wildstyle_rise` (sheets 34, 38, 37). These are three existing clips; no duplicate style-step drawings are added to the 42.
- **Named combo routes:** assemble their existing standalone clips. Ten combos do not require ten new animation sheets.
- **Legacy `aerial_attack`:** keep the old reference asset. It is not one of the four current air-button clips and is not overwritten or counted as a new live clip.
- **Unmapped `6L`:** the supplied combo routes reference this input, but the supplied live clip table does not define its mapping. Resolve that mapping in game data before adding a new clip or assigning another attack to it.
- **Possible later separate FX:** Tag Slash blade trail; crawling Drip Trip hazard; Wallfade marks; spectral Whole Car; Blackbook Riot hazards; Last Piece mural rupture. These are optional planning items, not authored live FX keys or extra promised clips. Each approved FX action would get its own transparent sheet with a separately chosen cel count.

## Continuation

Current delivered clip: **01 / 42 — `idle` — 14 separate PNGs in a ZIP, exported for review.**  
Next sprite generation: **02 / 42 — `walk_forward` — 14 cels, delivered as separate PNGs in its own ZIP.**  
On “go on,” continue in numerical order. Retain this queue, its counts and the ZIP delivery requirement unless the user explicitly changes them.

