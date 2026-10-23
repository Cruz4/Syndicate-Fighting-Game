# SYNDICATE — ill Mask sprite brief

**Roster slot:** 21 · **Form ID:** `ill_mask` · **Status:** NEW / DESIGN PROPOSAL · **Version:** 1.0, 2026-10-20 UTC.

Production 2D camera-facing cels for the existing arena fighter. One character, two complete form kits. See [transformation rules](../ILL_MASK_TRANSFORMATION.md) for shared health, timer, meter, collision and exit rules.

## Character lock — ill Mask

**Stats:** STR 3 / SPD 3 / DEF 3 / TECH 4. Stats express role only; switching DEF does not recompute or refill health.

**Identity reference:** [corrected ill Mask art](../identity_art/ill_mask_identity.png). Use the corrected matte roster-style design, not earlier glossy drafts.

- **Identity:** Nonhuman anthropomorphic living surgical mask; male presentation. The pink pleated mask IS his head and torso. Do not place a person behind it, add skin, or invent a neck, human chest, nose or ears.
- **Body:** Broad pink mask with vivid red perimeter, black bandana tied across its crown, sculpted gold slotted rectangular glasses with black bridge, large yelling black mouth and one white upper tooth wedge. Two slim flexible black arms, small black-gloved hands and two slim black legs. **Final base proportions:** slightly shorter exposed legs with the mask body sitting a little lower, matching the final revised identity PNG. Keep the mask itself, boot size and costume intact; do not lengthen the legs back to the earlier draft.
- **Equipment:** One black wired handheld microphone with silver mesh grille and one rope-style gold chain. Cable and chain are separate props and must never be confused. The mic defaults to his anatomical right hand; cable control can use the free left hand. No third hand for props.
- **Two-hand prop rule:** Before a two-handed chain action, park the mic in a small right mask-edge retention loop and gather the cable; return it to the right hand at recovery. Do not draw a third hand, a duplicate mic or a free-floating mic. The overhead cable swing instead releases the single mic head while one hand controls its cable.
- **Footwear:** Practical black leather boxing-style high-top street boots, burgundy toe panels, one diagonal gold ankle strap, cream segmented soles and black tread. Strong redesign from the gray running sneakers; normal proportions, matte materials. The rejected oversized glossy boots are not the reference.
- **Palette:** Pink/red mask, near-black limbs/bandana/gloves, gold accessories, burgundy/cream boots. Sick Cough alone uses sickly olive/lime green. YAP uses controlled pale-gold sound ripples, not fire.
- **Fighting style:** Loudmouth mid-range disruptor / rope control. Mic head, sonic attacks, coughing, boots and chain have different silhouettes and gameplay roles. The open mouth may exaggerate, but the identity never changes into a human face.


## Production contract

This is a new character design brief, not a claim that this fighter is already installed in the game. **All new timings, damage, range, costs, throw rules and combo routes are proposed implementation targets and are unverified.** Once live data exists, the live fighter data controls timings; update these new briefs to match it. Do not alter the existing 20 fighters to match this document.

Follow the current [Animation Bible](../ANIMATION_BIBLE.md), not the old 128-pixel guidance in the historic blueprint. Production animation cels are **512×512 RGBA PNG**, fixed foot origin **(256,430)**, idle feet-to-crown height **320 world px**. Thus the idle crown is approximately **y=110** at unit scale; `idle_top=320` denotes height, not a y-coordinate. Keep one scale per form and the same displayed 320-pixel idle height across both forms. Crouch and deliberate flame deformation may change pose bounds; never auto-fit a cel.

Face RIGHT. Use the attached actual roster examples only as rendering references; use this fighter's own identity art for costume and anatomy. Fine dark contours, detailed matte hand-painted cel shading, restrained highlights and readable side-view silhouettes. No thick sticker outline or glossy toy finish. Generated identity PNGs are reference illustrations, **not** aligned 512×512 animation cels and not a completed animation pack.

Draw one clip at a time, one distinct solid pose per cel. Export every cel as an individual PNG inside that clip's own ZIP, not one collage. No opponents, blood, backgrounds, floor, cast shadow, HUD, labels, readable sound-effect lettering, watermarks, optical-flow filler, ghost doubles or extra limbs. Keep approximately 15% horizontal clearance where possible; the fixed baseline itself is 82 pixels above the bottom. Never crop shoes or large attack FX to obey an approximate margin.

Combat is 60 Hz. Startup / active / recovery are gameplay ticks; cels are drawings. The engine maps drawings to phase timing; one drawing need not equal one tick. First three cels plus cel count must have a unique signature for every attack and both blocks. `5L`, `5L2`, `5L3`, `5M`, crouch and air attacks must not share a punch drawing. Kick buttons stay kicks.

Notation: `5` neutral, `2` down, `6` forward, `4` back, `j.` airborne, `66` dash, `236` QCF, `214` QCB, `623` DP, `63214` half-circle back. Directions are relative to facing. `L/M/H/K` are light/medium/heavy/kick. `>` is a timed link, `xx` an on-hit cancel; neither is a promise a route is a true combo. `SP` costs 500 proposed meter; base ultimate costs 1000. Hit levels follow the supplied pack: mid uses standing guard, low requires crouch guard, high is an air attack; the new explicitly named overhead requires standing guard. Apply existing engine block semantics when implementing.

Every attack shows anticipation, contact and recovery. Movement clips have no damaging active phase. A `0` active window is not a collision event. No automatic invulnerability, hyper-armor, passive contact damage, regeneration, poison, stun-lock or extra status effect is implied by the artwork. Timings alone do not specify hitstun, pushback, hitboxes or cancel windows; author those in the build before validating combos.

## Stance / locomotion — new art required

| Clip | Cels | ACTION |
| --- | --- | --- |
| `idle` | 6 | Two-foot microphone guard; mask pleats breathe, chain settles, bandana tips flick. No cough. |
| `select` | 8 | Character-select showcase loop. Same fighter, slightly more posed for the camera than idle. |
| `walk_forward` | 6 | Measured heel-to-toe advance right, microphone guarding the mouth; chain lags. |
| `walk_backward` | 6 | Retreat left while looking and guarding right; never turn the mask away. |
| `run` | 6 | Low performer sprint; free arm pumps, mic hand stays controlled, cable follows one curve. |
| `crouch` | 4 | Bend both knees and lower the broad mask; compact microphone guard; no body rescale. |
| `jump` | 6 | Compression, takeoff, apex, descent, landing compression, recover; boots remain attached. **Exactly 6 cels:** 1 crouch load, 2 takeoff, 3 apex, 4 descend, 5 landing compression, 6 recover. The engine plays cels 5-6 on touchdown, so they must be planted-feet poses. |
| `jump_forward` | 14 | Diagonal forward jump: compress mask and spring; torso and microphone lean forward, chain and cable trail behind; tuck; draw a full front flip at the apex with the mask as head (four distinct angles, no PNG rotation); open out; braking landing with boots forward and mask leaning back; recover mic guard. Face RIGHT every cel. ANIMATION_BIBLE § Jump arcs. |
| `jump_backward` | 14 | Diagonal back jump: spring back while mask and eyes stay aimed right at the opponent; legs throw forward; tuck; draw a full backflip at the apex; open out; skid-brace landing; recover guard. Never face left. ANIMATION_BIBLE § Jump arcs. |
| `dash` | 4 | Two planted boot pushes into a short low skid; microphone and cable trail coherently. |
| `charge` | 6 | Feet planted, lean into microphone, chain lifts with effort; no projectile. |
| `teleport` | 4 | Generic system vanish: mask folds behind its own bandana edge and returns; one body. |
| `counter_parry` | 2 | Generic timed mic-forearm brace, then release; no opponent or auto-counter drawing. |

`teleport` and `counter_parry` are generic engine system visuals, not seventh/eighth regular specials. They do not grant extra inputs, movement properties or damage on their own.

## Normals — unique button families

**All timings below are proposed baseline targets for this new form, not copied live data for an existing ill Mask JSON.**

| Input | Clip | Startup/active/recovery | Cels | Level | ACTION |
| --- | --- | --- | --- | --- | --- |
| 5L | `light_quick` | 4/3/10 | 8 | mid | Short free-hand straight jab; microphone stays guarded. |
| 5L2 | `light_b` | 4/3/10 | 8 | mid | Opposite-shoulder microphone-butt cross; other hip and other hand. |
| 5L3 | `light_c` | 5/4/12 | 8 | mid | Wide free-hand hook around the outside of the mask; chain swings once. |
| 5M | `elbow` | 5/4/10 | 14 | mid | Close free-arm rising elbow, mask tucked behind the shoulder. |
| 5K | `heavy_b` | 7/4/14 | 14 | mid | Hip-driven forward boot push-kick; back boot firmly planted. |
| 5H | `heavy_normal` | 10/5/16 | 20 | mid | Two-step body torque into a heavy horizontal microphone hammer; no cable swing. |
| 2L | `crouch_light` | 4/3/10 | 8 | low | Low free-hand jab at shin height from a compressed mask crouch. |
| 2K | `low_sweep` | 8/4/16 | 14 | low | Grounded pivot sweep with the outside of one boot; chain stays off the floor. |
| 2H | `crouch_heavy` | 10/4/18 | 20 | mid | Rise from crouch into a heavy free-forearm shoulder check; no mic uppercut. |
| 2M / Down+Y | `uppercut` | 7/4/18 | 20 | mid | Hot Mic Rise: crouch, free-hand uppercut, apex guard ready for jump-cancel. |
| j.L | `air_l` | 4/6/8 | 8 | high | Airborne short free-hand flick jab; knees tucked, mic at the opposite cheek. |
| j.M | `air_m` | 6/6/10 | 14 | high | Airborne microphone cross downward from the other shoulder; boot tips trail. |
| j.H | `air_h` | 8/8/10 | 20 | high | Airborne heavy two-hand mic club downward; cable is slack, not the weapon. |
| j.K | `air_k` | 6/6/10 | 14 | high | Airborne scissor kick with one striking boot; never substitute a hand strike. |

The repeated normal clip IDs are engine-facing slots in separate form namespaces. Fire owns new drawings for every slot, not recolored base art. A jump-cancel is available only where the engine explicitly authors it. No legacy `aerial_attack` slot is required for this new fighter.

## Blocks / reactions / shared systems

| Clip | Cels | Use/input | ACTION |
| --- | --- | --- | --- |
| `stand_block` | 8 | loop | Guard high with mic forearm and free glove; mask leans back; chain oscillates. |
| `crouch_block` | 8 | loop | Compact low mic-and-glove shield from crouch; distinct from standing guard. |
| `light_hit_reaction` | 8 | one-shot | Short mask-pleat crumple, half-step boot catch, restore guard and glasses. |
| `heavy_hit_reaction` | 14 | one-shot | Mask twists sideways in a strong stagger; chain lags; two boots catch balance. |
| `air_hit_light` | 8 | one-shot | Airborne light pop; limbs loose and folding; accessories stay on; not knockout. |
| `air_hit_heavy` | 14 | one-shot | Launched crumple, body folds, ragdoll arc; never a stiff horizontal board. |
| `air_tumble` | 14 | loop | Falling ragdoll; limbs flop out of phase; not a prone knockout pose. |
| `knockout` | 16 | settle | Knees buckle, mask tips onto its side, cable settles; no getup or missing accessories. |
| `chase` | 16 | system | Aggressive homing boot sprint after launcher, mic tucked in; no root motion baked. |
| `crash` | 16 | L+K | Shoulder-first grab lunge, free hand opens and closes at close range; no rope projectile. |
| `exchange` | 16 | system | Twist behind bandana-and-mask fold, vanish, return to guard; no opponent body. |
| `reflect` | 16 | system | Slap the mic grille sideways across an imagined projectile path; cable is not a shield. |
| `surge` | 16 | system | Plant boots, pull mic close and flex chain forward; short contained gold pulse. |
| `intro` | 6 | round start | Adjust gold glasses with free hand, tilt mic toward mouth, assume yelling guard. |
| `air_parry` | 8 | air Parry | Knees tuck while mic forearm and free glove brace across the mask; reopen guard. |
| `throw` | 16 | L+K / X+A | Rope Escort: short-range chain loop clinch, hip pivot, compact two-hand directional sling. No victim. |
| `grabbed` | 14 | victim | Mask compresses at the hold point, boots leave the baseline, free hand reaches; retain mic. |
| `thrown` | 14 | victim | Mask and thin limbs tumble sideways; rope chain and mic cable lag without tangling into limbs. |
| `thrown_up` | 14 | victim | Upward mask lift, knees tuck then extend; glasses and bandana remain attached. |
| `parry_stun` | 8 | attacker | Free hand springs open, mic jerks upward, mouth freezes in startled shout; no dizzy symbols. |

### Directional throw branches

`throw` is the default/right release. Author **separate 16-cel auxiliary clips** `throw_left` and `throw_up` for the other releases; do not mirror the fighter to fake a branch. Stick selection latches at the catch, defaults forward/right if neutral. Left release pivots at the hips without changing the fighter's right-facing identity convention; up release lifts through the same root. Engine integration must explicitly map these new auxiliary keys. Opponent animation lives in its own `grabbed`, `thrown` or `thrown_up` clip, never baked into the attacker PNG.

## Regular specials — exactly six

| Move | Command | Clip | Kind/level | Ticks S/A/R | Cels | Base damage |
| --- | --- | --- | --- | --- | --- | --- |
| Sick Cough | 236L | `sick_cough` | projectile / mid | 12/3/22 | 20 | 40 |
| Overhead Mic | 214H | `overhead_mic` | strike / overhead | 22/5/24 | 20 | 95 |
| YAP! | 236M | `yap` | projectile / mid | 16/5/24 | 20 | 65 |
| Gold Rope Reel | 63214H | `gold_rope_reel` | command grab / grounded | 18/3/30 | 20 | 100 |
| Sole Check | 214K | `sole_check` | strike / low | 14/4/22 | 20 | 70 |
| Backstage Slip | 22M | `backstage_slip` | movement / no hit | 8/0/16 | 20 | 0 |

### Sick Cough — `sick_cough`

**Behavior:** One short-range green cough puff; lifetime 18 ticks, maximum one puff; blockable, no poison or lingering damage.

**ACTION:** Mask inhales and pleats compress, then coughs one sickly olive-green puff toward RIGHT; free hand braces the mask; recover with a short shudder.

### Overhead Mic — `overhead_mic`

**Behavior:** Standing guard required. One damaging microphone head; cable is visual only. Not a full-screen hitbox.

**ACTION:** Grip cable with free hand and release mic head, swing it FROM BEHIND the body UP OVER the crown and DOWN IN FRONT toward RIGHT; cable tightens on the arc, then reel mic back into its hand.

### YAP! — `yap`

**Behavior:** A short cone of sound, one hit, strong pushback; cannot hit behind him. No literal word rendered.

**ACTION:** Feet brace wide, the existing yelling mouth stretches wider, mask pleats flare, one concentric pale-gold sound cone bursts RIGHT; mouth and body settle back.

### Gold Rope Reel — `gold_rope_reel`

**Behavior:** Medium-range lasso catches only a grounded throwable opponent outside hitstun/blockstun; reel in and toss left/right/up. Max range 160 world px. Miss is punishable.

**ACTION:** Lift the SAME rope chain off the body, hold one end, cast a single open lasso RIGHT, pull the taut rope inward, pivot and fling toward selected direction, then put chain back on. No second worn chain.

### Sole Check — `sole_check`

**Behavior:** Sliding boot trip into knockdown; no automatic pickup after the sweep.

**ACTION:** Drop the mask low and skid the lead boot across ankle height, rear leg folds, then plant and stand; chain bounces above floor.

### Backstage Slip — `backstage_slip`

**Behavior:** Short directional sidestep up to 90 world px; wall-clamped, no cross-through, no invulnerability, no hitbox.

**ACTION:** Snap mask to a narrow profile, quick paired-boot shuffle in chosen direction and reopen into guard; microphone never teleports to the other hand.

### Grab safety and outcome

Basic `throw` proposes a 5-tick catch startup, 2-tick catch window and 24-tick whiff recovery; successful hold/release sequence is 30 gameplay ticks and deals 80 damage total. The named command grab uses its own S/A/R target above. On catch, lock both actors to one grapple event; hold/release does not repeatedly damage per cel. Gold Rope Reel uses a 36-tick success sequence. Direction latches at catch; neutral is forward, horizontal selects left/right, up overrides horizontal. Proposed throw break window: first 8 ticks after basic catch, no break on the command grab. Use existing game-wide throw immunity, clash and wall rules where present; adapt this new proposal rather than rewriting existing fighters. No grab in these files catches an airborne target or an opponent still in hitstun/blockstun. No follow-up combo after a throw is promised.

For the command grab, export 20-cel auxiliary `gold_rope_reel_left` and `gold_rope_reel_up` for the release branches; default clip is right. These are branches of one special, not additional specials.

## Supers + ultimate

| Move | Command | Clip | Kind | Ticks S/A/R | Cels | Base damage | Cost |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Feedback Fever | 236236L | `feedback_fever` | sound super / mid | 12/10/28 | 24 | 150 total | 500 |
| Rope-a-Dope | 214214L | `rope_a_dope` | strike super / mid | 16/8/30 | 24 | 170 total | 500 |
| FEVER BREAK | 236236H | `fever_break` | ultimate / transformation | 32/0/10 | 24 | 0 | 1000 |

### Feedback Fever — `feedback_fever`

**Behavior:** Three timed sound pulses, 50 each, active offsets 0/3/6. Blockable, normal scaling.

**ACTION:** Point the mic RIGHT, press forward with mask and release three increasingly compressed sound rings; one body, contained local sound ripples.

### Rope-a-Dope — `rope_a_dope`

**Behavior:** Three blockable rope strikes, 40+50+80 at active offsets 0/3/6; not a command grab, usable on hit confirm.

**ACTION:** Unhook chain, swing one loop as a horizontal figure-eight across the front, tighten into the final strike, catch and rewear; no duplicate chain.

### FEVER BREAK — `fever_break`

**Behavior:** No damaging burst. Switch at end of startup to Fire and enable its complete kit for 900 ticking gameplay frames; see transformation rules.

**ACTION:** Cough curls back into the mask, red seam lines heat, microphone and cable dissolve into the same core, mask pleats stretch into flame torso/head, crown ignites; glasses, bandana, chain and boots persist.

## Separate transparent FX

Never expand, recenter or shrink the character cel to fit a projectile. Oversized/traveling world effects are separate layers. FX offsets are metadata relative to the fixed character root, not new body limbs. No hitbox is generated automatically from decorative aura pixels. Finite effect hit IDs prevent repeated damage on every render frame.

| FX clip | Cels | ACTION |
| --- | --- | --- |
| `sick_cough_puff` | 12 | Olive-green contained puff, expands and dissipates; one gameplay hit. |
| `yap_wave` | 12 | Pale-gold pressure cone/rings; abstract shapes, never the letters YAP. |
| `feedback_ring` | 12 | One sound ring, reused for three independently timed pulses. |
| `fever_break_flare` | 16 | Red/black/cyan ignition flare; no damaging collision. |

FX use the same 512×512 RGBA canvas by default with a declared emitter origin. A large pillar may use a documented larger FX-only canvas, but never change character cel dimensions. No environment is drawn in any FX.

## Master generation prompt

```text
Use case: stylized-concept. One production fighting-game animation clip for NAME/FORM.
Use this form's corrected identity image as the exact character/costume reference.
Use Commodious Spells 0004.png and Inkwraith idle only as rendering/camera references.
Fine dark contours, detailed matte hand-painted anime cel shading, restrained material highlights.
Not glossy sticker/vector mascot art. Preserve all identity locks listed in this brief.
Face RIGHT. Exactly two arms, two hands, two legs and two boots; no duplicated solid bodies.
512x512 transparent RGBA cels, foot origin (256,430), consistent scale, idle height 320 world pixels.
No background, ground, shadow, opponent, text, watermark, blood, ghosting or optical-flow filler.
ACTION: [copy exactly one clip's ACTION from its table or dedicated section].
CELS: [copy that clip's target]. Distinct startup, active and recovery poses where applicable.
OUTPUT: every cel in its own numbered PNG, packaged in this clip's own ZIP.
```

Append only one ACTION. For an auxiliary left/up throw branch, explicitly append the selected release direction. Keep body origin fixed; world travel is engine-driven. Attack reach is never solved by sliding the whole sprite around the canvas.

## Combo context — ten design routes, all unverified

Each route is a separate gameplay sequence using standalone clips. Do not draw the whole combo as one clip. Record clip/event order, actual frame timestamps, hitstun, hitstop, hitboxes, cancel windows, scaling, juggle count and end state during implementation. Test standing, crouching, airborne, blocking and recovering targets. None is marked verified here.

| # | Route | Input sequence | State / verification note |
| --- | --- | --- | --- |
| 1 | Mic Check One-Two | `5L > 5L2 > 5L3 xx [Sick Cough]` | candidate combo; grounded close starter; three-hit chain cancel only on hit |
| 2 | Heavy Rotation | `j.H > 5L > 5H xx [Overhead Mic]` | candidate combo; landing hit confirm; overhead must arrive before hitstun ends |
| 3 | Keep It Down | `2L > 5M xx [Sole Check]` | candidate combo; low close starter; ends in knockdown, no pickup promised |
| 4 | Hot Mic Climb | `2M > jump-cancel > j.L > j.M > j.H` | candidate juggle; grounded uppercut hit; jump-cancel required |
| 5 | Personal Space | `5L > 5M xx [YAP!]` | candidate combo; cone pushback ends pressure |
| 6 | Reel and Release | `[Gold Rope Reel] + throw direction` | standalone command-grab route; neutral grounded target; not a hitstun combo |
| 7 | Side-Stage Ambush | `[Backstage Slip] > 5L > 5H xx [Sick Cough]` | movement/reset route; approach is not guaranteed |
| 8 | Feedback Check | `2L > 5M xx SP-[Feedback Fever]` | candidate combo; 500 meter; pulses use normal damage scaling |
| 9 | Gold Certified | `5L > 5H xx SP-[Rope-a-Dope]` | candidate combo; 500 meter; rope super is a strike, not the lasso grab |
| 10 | Fever Break Set | `5L > 5H xx ULT-[FEVER BREAK]` | transformation setup ender; 1000 meter; transformation deals no hit and ends the combo |

## Voice / anatomy checks

Sparse effort grunts and optional named-special barks only; light chains should not chatter constantly. Cough/YAP are controlled sound events and must not clip the mix or require words drawn in the sprite. Fire retains the same performer voice with an optional subtle crackle layer. Keep bandana, glasses, chain, boots and limb count consistent through hitstun, knockout and all deformations. Do not generate an opponent to explain the move; use the ACTION and socket metadata.
