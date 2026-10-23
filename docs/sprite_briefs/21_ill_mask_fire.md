# SYNDICATE — ill Mask (Fire) sprite brief

**Roster slot:** 21 · **Form ID:** `ill_mask_fire` · **Status:** NEW / DESIGN PROPOSAL · **Version:** 1.0, 2026-10-20 UTC.

Production 2D camera-facing cels for the existing arena fighter. One character, two complete form kits. See [transformation rules](../ILL_MASK_TRANSFORMATION.md) for shared health, timer, meter, collision and exit rules.

## Character lock — ill Mask (Fire)

**Stats:** STR 4 / SPD 3 / DEF 2 / TECH 5. Stats express role only; switching DEF does not recompute or refill health.

**Identity reference:** [corrected ill Mask (Fire) art](../identity_art/ill_mask_fire_identity.png). Use the corrected matte roster-style design, not earlier glossy drafts.

- **Identity:** Nonhuman living flame performer; male presentation, same mind and voice as ill Mask. Not a separate selectable fighter and not a human with burning skin.
- **Body:** Red/coral flame head with tall crown, black inner flame shapes and thin cyan edge accents; tapered connected flame torso beneath a soot-black sleeveless vest. The flame face keeps the broad open shout mouth and white tooth wedge.
- **Locks:** Black tied bandana, gold slotted rectangular glasses with black bridge, one gold rope chain, and the exact same boot design as base. Exactly two connected arms, two hands, two legs and two boots. Head can temporarily deform only during authored attack/reaction phases; it reforms as the same character.
- **Footwear:** Practical black leather boxing-style high-top street boots, burgundy toe panels, diagonal gold ankle strap, cream segmented sole, black tread. Normal proportions; not the rejected giant glossy stage boots.
- **Palette:** Coral/red and near-black flames, narrow cyan edges, black vest/bandana, gold accessories, burgundy/cream footwear. No orange/yellow substitution, no rainbow aura. Fire is shaped form, not smoke.
- **Fighting style:** Elastic pressure / flame grappler. Arms compress, stretch, fan, coil and reform in distinct silhouettes. No microphone or cable exists in this form. The body remains hittable; melting is not a free dodge.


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
| `idle` | 6 | Bent-knee flame guard; crown splits into controlled tongues and rejoins; both fists read. |
| `select` | 8 | Character-select showcase loop. Same fighter, slightly more posed for the camera than idle. |
| `walk_forward` | 6 | Boots step right while flame calves stretch behind their own footfalls, then catch up. |
| `walk_backward` | 6 | Backward measured steps; keep face and fists right; flame ribbons curl forward. |
| `run` | 6 | Boot-driven run, torso leans forward and crown streams backward; not a fireball. |
| `crouch` | 4 | Squash the connected flame torso down between bent knees; preserve glasses and boot size. |
| `jump` | 6 | Compress, spring up, stretch through apex, gather to land and recover with both boots. **Exactly 6 cels:** 1 crouch load, 2 takeoff, 3 apex, 4 descend, 5 landing compression, 6 recover. The engine plays cels 5-6 on touchdown, so they must be planted-feet poses. |
| `jump_forward` | 14 | Diagonal forward jump: squash connected flame torso and launch forward; crown and flame ribbons stream behind solid boots; tuck; draw a full front flip at the apex (four cel poses, flame reforms each angle); open out; braking landing; recover bent-knee guard. Face RIGHT. ANIMATION_BIBLE § Jump arcs. |
| `jump_backward` | 14 | Diagonal back jump: rise body-back with legs forward while flame face stays aimed right; tuck; draw full backflip at the apex; flame trails the rotation; open out; settle on both boots; recover. Never face left. ANIMATION_BIBLE § Jump arcs. |
| `dash` | 4 | Quick flare-skate on both solid boots; flame legs stretch without growing a third leg. |
| `charge` | 6 | Draw flame inward around a compact torso, crown brightens, fists tighten; one core. |
| `teleport` | 4 | Generic system flame-fold vanish and reform; distinct from the traveling Flashmelt Step. |
| `counter_parry` | 2 | Generic flame-forearm brace, then restore its shape; no automatic invulnerability. |

`teleport` and `counter_parry` are generic engine system visuals, not seventh/eighth regular specials. They do not grant extra inputs, movement properties or damage on their own.

## Normals — unique button families

**All timings below are proposed baseline targets for this new form, not copied live data for an existing ill Mask JSON.**

| Input | Clip | Startup/active/recovery | Cels | Level | ACTION |
| --- | --- | --- | --- | --- | --- |
| 5L | `light_quick` | 4/3/10 | 8 | mid | Needle-tip flame jab with a narrow fist; immediate connected recoil. |
| 5L2 | `light_b` | 4/3/10 | 8 | mid | Opposite-arm cross; forearm briefly flattens into a broad ribbon before recoiling. |
| 5L3 | `light_c` | 5/4/12 | 8 | mid | Open flame-palm hook curling in a crescent; not a straight or a duplicate fist. |
| 5M | `elbow` | 5/4/10 | 14 | mid | Compact elbow swells into a furnace-bell shape and contracts close to the torso. |
| 5K | `heavy_b` | 7/4/14 | 14 | mid | Bent-leg piston kick; solid lead boot thrusts as flame shin stretches behind it. |
| 5H | `heavy_normal` | 10/5/16 | 20 | mid | One forearm becomes a broad flame mallet for a descending smash, then becomes a hand. |
| 2L | `crouch_light` | 4/3/10 | 8 | low | Crouching narrow flame knuckle darts along shin height; connected arm stays visible. |
| 2K | `low_sweep` | 8/4/16 | 14 | low | Single crescent flame-leg sweep led by the solid boot; retracts below knee height. |
| 2H | `crouch_heavy` | 10/4/18 | 20 | mid | Crouched shoulder becomes a rising wedge of flame; distinct from a fist uppercut. |
| 2M / Down+Y | `uppercut` | 7/4/18 | 20 | mid | Pilot-Light Rise: coil low, narrow spiral fist drives up, then gather into air guard. |
| j.L | `air_l` | 4/6/8 | 8 | high | Airborne tiny flame-palm snap, both knees tucked; compact silhouette. |
| j.M | `air_m` | 6/6/10 | 14 | high | Airborne open backhand stretches in a diagonal ribbon and folds to guard. |
| j.H | `air_h` | 8/8/10 | 20 | high | Airborne two-handed molten anvil smash; hands merge into one connected mass, then split into two. |
| j.K | `air_k` | 6/6/10 | 14 | high | Airborne heel drop; one boot leads a hooked flame calf while the other leg folds. |

The repeated normal clip IDs are engine-facing slots in separate form namespaces. Fire owns new drawings for every slot, not recolored base art. A jump-cancel is available only where the engine explicitly authors it. No legacy `aerial_attack` slot is required for this new fighter.

## Blocks / reactions / shared systems

| Clip | Cels | Use/input | ACTION |
| --- | --- | --- | --- |
| `stand_block` | 8 | loop | Two flame forearms overlap in a compact high guard; tongues bend away, then reset. |
| `crouch_block` | 8 | loop | Squashed low torso behind compact forearm crescent; both boots stay distinct. |
| `light_hit_reaction` | 8 | one-shot | Flame cheek dents and snaps back; glasses remain aligned, both hands stay readable. |
| `heavy_hit_reaction` | 14 | one-shot | Torso shears sideways into one tethered flame ribbon, then gathers over the planted boots. |
| `air_hit_light` | 8 | one-shot | Airborne light pop; limbs loose and folding; accessories stay on; not knockout. |
| `air_hit_heavy` | 14 | one-shot | Launched crumple, body folds, ragdoll arc; never a stiff horizontal board. |
| `air_tumble` | 14 | loop | Falling ragdoll; limbs flop out of phase; not a prone knockout pose. |
| `knockout` | 16 | settle | Crown sputters, knees fold, body slumps into one low ember shape with identifiable accessories. No getup. |
| `chase` | 16 | system | Boot-led homing flame dash, crown trailing; no detached clone or extra torso. |
| `crash` | 16 | L+K | Open both heat palms in a forward grapple lunge; torso remains compact. |
| `exchange` | 16 | system | Flame torso twists into a vertical ribbon then reforms; preserve a single body. |
| `reflect` | 16 | system | One hand flattens into a curved heat paddle and flips outward, then reforms fingers. |
| `surge` | 16 | system | Crown flares and fists compact, controlled cyan edge pulse; does not refill the form timer. |
| `intro` | 6 | training reference | Flame crown lifts behind bandana; chain settles, boots plant; Fire is not a separate roster slot. |
| `air_parry` | 8 | air Parry | Airborne knees tuck; flame wrists form a small crescent brace and separate cleanly. |
| `throw` | 16 | L+K / X+A | Ember Press: close two-palm hold, compress a heat cuff around empty contact space, then pitch in stick direction. No victim. |
| `grabbed` | 14 | victim | Torso squeezes at the contact point; legs stretch toward dangling solid boots; no escape implied. |
| `thrown` | 14 | victim | Connected flame-body tumble, crown and two limbs streaming with two boots attached. |
| `thrown_up` | 14 | victim | Upward elastic torso stretch, feet lift, then compact for aerial recovery. |
| `parry_stun` | 8 | attacker | Both flame hands spring open; crown stalls and flares once, then returns to guard. |

### Directional throw branches

`throw` is the default/right release. Author **separate 16-cel auxiliary clips** `throw_left` and `throw_up` for the other releases; do not mirror the fighter to fake a branch. Stick selection latches at the catch, defaults forward/right if neutral. Left release pivots at the hips without changing the fighter's right-facing identity convention; up release lifts through the same root. Engine integration must explicitly map these new auxiliary keys. Opponent animation lives in its own `grabbed`, `thrown` or `thrown_up` clip, never baked into the attacker PNG.

## Regular specials — exactly six

| Move | Command | Clip | Kind/level | Ticks S/A/R | Cels | Base damage |
| --- | --- | --- | --- | --- | --- | --- |
| Firebreath | 236L | `firebreath` | projectile / mid | 15/12/26 | 20 | 90 total |
| Stretch Furnace | 236H | `stretch_furnace` | strike / mid | 18/4/28 | 20 | 100 |
| Wick Whip | 214K | `wick_whip` | strike / low | 16/5/25 | 20 | 80 |
| Furnace Rise | 623H | `furnace_rise` | rising strike / mid | 10/7/30 | 20 | 100 |
| Flashmelt Step | 22M | `flashmelt_step` | movement / no hit | 10/0/20 | 20 | 0 |
| Hollow-Head Clinch | 63214H | `hollow_head_clinch` | command grab / grounded | 12/3/32 | 20 | 120 |

### Firebreath — `firebreath`

**Behavior:** Three cone pulses, 30 damage each, at active offsets 0/4/8; attached short-range cone, no traveling projectile, no passive burn.

**ACTION:** Draw flame inward through torso, open shouting mouth and breathe a sustained red/coral flame cone RIGHT with black flame pockets and fine cyan edging; crown bows with flow, then reforms.

### Stretch Furnace — `stretch_furnace`

**Behavior:** Connected extending fire punch; max 150 world px, one hit, extended arm remains vulnerable; not a projectile.

**ACTION:** Rear fist compresses small, forearm stretches as one connected red ribbon toward RIGHT, fist swells at tip for impact, ribbon recoils and reforms normal hand. Exactly one attacking fist.

### Wick Whip — `wick_whip`

**Behavior:** One low flame-leg crescent and solid boot sweep; knockdown, not an unblockable floor hazard.

**ACTION:** Lead flame calf unspools sideways into a low crescent with the same boot at its end, sweeps RIGHT at ankle level and coils back into one leg.

### Furnace Rise — `furnace_rise`

**Behavior:** Two hits, 40+60 damage at active offsets 0/4; no invulnerability by default; anti-air shape authored explicitly.

**ACTION:** Squash torso low, coil arm into a broad corkscrew flame column, drive up with fist at crown height, then uncoil into guard. Not the narrow normal uppercut.

### Flashmelt Step — `flashmelt_step`

**Behavior:** Short directional melt-dash up to 110 world px; wall-clamped, no invulnerability, hurtbox remains on the connected core.

**ACTION:** Flatten torso into a narrow connected flame ribbon between the two moving boots, slide, then lift neck/head and reform. Glasses, bandana and chain track the single core.

### Hollow-Head Clinch — `hollow_head_clinch`

**Behavior:** Close palm clamp and stylized flame-through headbutt; target remains intact. Cannot catch hitstun/blockstun. No armor or invulnerability during head reform.

**ACTION:** Open both flame palms for a close hold, lean flame head forward through EMPTY enemy-head contact space; head becomes one connected flame ribbon, pull neck upright and rebuild crown, mouth, bandana and glasses into the SAME head. No victim or gore in art.

### Grab safety and outcome

Basic `throw` proposes a 5-tick catch startup, 2-tick catch window and 24-tick whiff recovery; successful hold/release sequence is 30 gameplay ticks and deals 90 damage total. The named command grab uses its own S/A/R target above. On catch, lock both actors to one grapple event; hold/release does not repeatedly damage per cel. Hollow-Head Clinch uses a 36-tick success sequence. Direction latches at catch; neutral is forward, horizontal selects left/right, up overrides horizontal. Proposed throw break window: first 8 ticks after basic catch, no break on the command grab. Use existing game-wide throw immunity, clash and wall rules where present; adapt this new proposal rather than rewriting existing fighters. No grab in these files catches an airborne target or an opponent still in hitstun/blockstun. No follow-up combo after a throw is promised.

For the command grab, export 20-cel auxiliary `hollow_head_clinch_left` and `hollow_head_clinch_up` for the release branches; default clip is right. These are branches of one special, not additional specials.

## Supers + ultimate

| Move | Command | Clip | Kind | Ticks S/A/R | Cels | Base damage | Cost |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Kiln Carousel | 236236L | `kiln_carousel` | strike super / mid | 14/12/30 | 24 | 180 total | 500 |
| Chimney Choir | 214214L | `chimney_choir` | projectile super / mid | 20/9/32 | 24 | 160 total | 500 |
| LAST EMBER | 236236H | `last_ember` | strike ultimate / mid | 24/6/36 | 24 | 220 | remaining Fire duration |

### Kiln Carousel — `kiln_carousel`

**Behavior:** Four blockable connected fire-arm loops, 30+40+40+70 at active offsets 0/3/6/9; no copies or global burn.

**ACTION:** Both flame arms flatten into two broad orbiting ribbons while torso pivots, then curl into exactly two fists; solid boots support the spin.

### Chimney Choir — `chimney_choir`

**Behavior:** Two pre-telegraphed flame pillars at fixed forward offsets 70/140 world px, 80 each at offsets 0/5. Per-pillar one hit, total capped at 160.

**ACTION:** Plant both boots, flatten both palms downward, send two controlled pulses along the floor line and raise both hands as separate pillar FX erupt ahead; never draw a floor.

### LAST EMBER — `last_ember`

**Behavior:** Requires Fire timer above zero. Spend it on acceptance; one blockable starter. On hit cinematic, otherwise normal recovery. Return to base after completion, hit or miss.

**ACTION:** Gather crown and arms inward into one compact flame bell, thrust a single huge connected fire fist RIGHT, recoil, collapse the flame silhouette and restore the original pleated mask, microphone and cable at the same origin. No victim.

## Separate transparent FX

Never expand, recenter or shrink the character cel to fit a projectile. Oversized/traveling world effects are separate layers. FX offsets are metadata relative to the fixed character root, not new body limbs. No hitbox is generated automatically from decorative aura pixels. Finite effect hit IDs prevent repeated damage on every render frame.

| FX clip | Cels | ACTION |
| --- | --- | --- |
| `firebreath_cone` | 12 | Mouth-anchored red/black/cyan cone; three gameplay pulses, not twelve hits. |
| `stretch_furnace_edge` | 8 | Optional attached edge highlights only; the actual extended arm is character geometry. |
| `chimney_pillar` | 16 | One reusable vertical red/black/cyan pillar, spawned twice with separate hit IDs. |
| `last_ember_burst` | 16 | Final contained impact flare; no target and no extra fighter. |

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
| 1 | Pilot to Piston | `5L > 5L2 > 5L3 xx [Stretch Furnace]` | candidate combo; elastic punch range must cover actual pushback |
| 2 | Redline Breath | `j.M > 5L > 5M xx [Firebreath]` | candidate combo; landing starter, three cone pulses only |
| 3 | Wick at the Ankles | `2L > 5M xx [Wick Whip]` | candidate combo; grounded low starter; knockdown ends route |
| 4 | Furnace Ladder | `2H xx [Furnace Rise] > j.L > j.H` | candidate juggle; rise must allow a legal air follow-up; never force links by changing art |
| 5 | Pilot-Light Climb | `2M > jump-cancel > j.L > j.K` | candidate juggle; normal uppercut and boot-driven air ender |
| 6 | Empty Head, Full Heat | `[Hollow-Head Clinch]` | standalone command grab; target grounded and outside hitstun/blockstun |
| 7 | Melt Around | `[Flashmelt Step] > 2L xx [Wick Whip]` | movement/reset route; no guaranteed approach or invulnerable escape |
| 8 | Kiln Turn | `5L > 5H xx SP-[Kiln Carousel]` | candidate combo; 500 meter available after transformation |
| 9 | Chimney Setup | `2L > 5H xx SP-[Chimney Choir]` | setup ender; 500 meter; distant pillars are not assumed to combo |
| 10 | Last Word in Ash | `5L > 5H xx ULT-[LAST EMBER]` | candidate cash-out route; consumes remaining Fire time; returns to base even on block/whiff |

## Voice / anatomy checks

Sparse effort grunts and optional named-special barks only; light chains should not chatter constantly. Cough/YAP are controlled sound events and must not clip the mix or require words drawn in the sprite. Fire retains the same performer voice with an optional subtle crackle layer. Keep bandana, glasses, chain, boots and limb count consistent through hitstun, knockout and all deformations. Do not generate an opponent to explain the move; use the ACTION and socket metadata.
