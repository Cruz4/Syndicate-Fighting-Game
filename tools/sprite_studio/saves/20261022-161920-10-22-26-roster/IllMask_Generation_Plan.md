# ill Mask — full moveset and sprite generation plan

**Current source:** SYNDICATE_Current_Briefs_2026-10-20.zip, with the user's cloth-motion and anatomy corrections applied. One roster slot, two full form kits.

## Follow-along progress

| Set | Form | Action | Cels | Current delivery |
| --- | --- | --- | --- | --- |
| 01 | Base | Idle | 6 | Exported previously; unchanged |
| 02 | Base | Walk Forward | 6 | Corrected cel004 arm attachments; [replacement ZIP](IllMask_02_WalkForward.zip) |
| 03 | Base | Walk Backward | 6 | New drawings with opposite arm roots; [ZIP](IllMask_03_WalkBackward.zip) |
| 04 | Base | Run | 6 | New drawings, corrected arm roots and knee/chain overlap; [ZIP](IllMask_04_Run.zip) |
| 05 | Base | Crouch | 4 | Next |
| 06 | Base | Jump | 6 | Next |

Four action clips contain 24 drawings total. The earlier same-side-arm drafts, knee-over-chain drafts and forced rear-view studies are superseded. Do not use them as anchors. The rest of the queue is planned, not generated. No engine import or user art approval is claimed. Earlier ZIPs may contain a historical plan snapshot; this current MD controls the queue.

## Material, anatomy and format

The living pleated medical mask is his whole head/torso, with thin red binding, black bandana, gold slotted glasses, one rope chain and short black limbs. Preserve the redesigned black/burgundy/gold boots and pale soles. Animate soft cloth compression, seam bowing, diagonal twisting, facial expression, loose elbows/wrists and delayed accessory motion. Both arms move; the mic is not pinned to one screen point. Natural slight turns are enough; no forced back reveal.

The microphone arm begins at the outer image-left seam in the current camera; the free arm at the opposite image-right seam. Trace arm root through elbow to glove. Forearms may cross the front but roots do not migrate onto the panel. Both legs emerge UNDER the lower red hem. Knees/thighs stay below the cloth and clear of the necklace. The gold rope U stays continuous over the mask front, separate from legs and microphone cable.

One action per ZIP, every cel a separate numbered 512×512 RGBA PNG. Fixed origin (256,430), 320 world-pixel neutral height, facing right, in-place locomotion. A common export scale is inherited from Idle001. Uniform camera registration against unchanged artwork removes edit zoom where necessary; do not fit poses to their silhouette bounds. Run cels003/006 show both boots airborne, with 20-pixel sole lift. Preview timing: backward walk 150ms/cel, run 100ms/cel; gameplay ticks remain engine-authored.

Actual supplied game sprites define rendering. No opponent, background, floor, cast shadow, text, extra parts, pose mirroring, optical flow, crossfade filler or duplicate cel padding. Every pose is independently drawn through built-in image generation, including targeted anatomy corrections.

## Updated shared slots

Both forms now include select(8), air_hit_light(8), air_hit_heavy(14) and air_tumble(14 loop), as required by the newest brief pack. Air hit reactions stay airborne and are not floating knockout cels. Knockout is a floor settle. Intro drawings remain optional under the newest Bible; select may fall back to idle when empty, but both form-specific showcase loops remain planned here.

## Complete action queue

125 planned clips/branches/FX, 1,648 planned cels. Only the first four base actions are exported (24 cels). Fire is a complete independent animation kit, not recolored base art. All proposed move balance and transformation values still need game validation.

| Order | Form | Clip | Cels | Category | ACTION | Status |
| --- | --- | --- | --- | --- | --- | --- |
| 001 | Base | `idle` | 6 | locomotion | Six-pose inhale/exhale/settle; planted boots, supple pleats and seams, changing mouth, flexible elbows, mic lowering/rising, free-hand acting, delayed chain/cable/bandana. No cough. | Exported |
| 002 | Base | `walk_forward` | 6 | locomotion | In-place right-facing walk: two alternating contact/support/passing strides; right mic arm swings down/back and forward, left arm counter-swings; cloth compresses and twists; mouth changes and props lag. | Exported |
| 003 | Base | `walk_backward` | 6 | locomotion | Retreat in place while watching right; six alternating contact/support/passing poses, soft cloth weight shifts, microphone arm swinging from its own outer seam, free arm on opposite seam; no body turn away. | Exported |
| 004 | Base | `run` | 6 | locomotion | Six-pose springy right-facing sprint; alternating contact/compression/flight, both arms moving from opposing seams, supple pleats, expressive mouth; knees and thighs stay below mask and gold necklace; one cable follows. | Exported |
| 005 | Base | `crouch` | 4 | locomotion | Bend both knees and lower the broad mask; compact microphone guard; no body rescale. | Planned |
| 006 | Base | `jump` | 6 | locomotion | Compression, takeoff, apex, descent, landing compression, recover; boots remain attached. | Planned |
| 007 | Base | `dash` | 4 | locomotion | Two planted boot pushes into a short low skid; microphone and cable trail coherently. | Planned |
| 008 | Base | `charge` | 6 | locomotion | Feet planted, lean into microphone, chain lifts with effort; no projectile. | Planned |
| 009 | Base | `teleport` | 4 | locomotion | Generic system vanish: mask folds behind its own bandana edge and returns; one body. | Planned |
| 010 | Base | `counter_parry` | 2 | locomotion | Generic timed mic-forearm brace, then release; no opponent or auto-counter drawing. | Planned |
| 011 | Base | `light_quick` | 8 | normal | Short free-hand straight jab; microphone stays guarded. | Planned |
| 012 | Base | `light_b` | 8 | normal | Opposite-shoulder microphone-butt cross; other hip and other hand. | Planned |
| 013 | Base | `light_c` | 8 | normal | Wide free-hand hook around the outside of the mask; chain swings once. | Planned |
| 014 | Base | `elbow` | 14 | normal | Close free-arm rising elbow, mask tucked behind the shoulder. | Planned |
| 015 | Base | `heavy_b` | 14 | normal | Hip-driven forward boot push-kick; back boot firmly planted. | Planned |
| 016 | Base | `heavy_normal` | 20 | normal | Two-step body torque into a heavy horizontal microphone hammer; no cable swing. | Planned |
| 017 | Base | `crouch_light` | 8 | normal | Low free-hand jab at shin height from a compressed mask crouch. | Planned |
| 018 | Base | `low_sweep` | 14 | normal | Grounded pivot sweep with the outside of one boot; chain stays off the floor. | Planned |
| 019 | Base | `crouch_heavy` | 20 | normal | Rise from crouch into a heavy free-forearm shoulder check; no mic uppercut. | Planned |
| 020 | Base | `uppercut` | 20 | normal | Hot Mic Rise: crouch, free-hand uppercut, apex guard ready for jump-cancel. | Planned |
| 021 | Base | `air_l` | 8 | normal | Airborne short free-hand flick jab; knees tucked, mic at the opposite cheek. | Planned |
| 022 | Base | `air_m` | 14 | normal | Airborne microphone cross downward from the other shoulder; boot tips trail. | Planned |
| 023 | Base | `air_h` | 20 | normal | Airborne heavy two-hand mic club downward; cable is slack, not the weapon. | Planned |
| 024 | Base | `air_k` | 14 | normal | Airborne scissor kick with one striking boot; never substitute a hand strike. | Planned |
| 025 | Base | `stand_block` | 8 | system | Guard high with mic forearm and free glove; mask leans back; chain oscillates. | Planned |
| 026 | Base | `crouch_block` | 8 | system | Compact low mic-and-glove shield from crouch; distinct from standing guard. | Planned |
| 027 | Base | `light_hit_reaction` | 8 | system | Short mask-pleat crumple, half-step boot catch, restore guard and glasses. | Planned |
| 028 | Base | `heavy_hit_reaction` | 14 | system | Mask twists sideways in a strong stagger; chain lags; two boots catch balance. | Planned |
| 029 | Base | `air_hit_light` | 8 | air reaction | Airborne light pop; limbs loose and folding; accessories stay on; not knockout. | Planned |
| 030 | Base | `air_hit_heavy` | 14 | air reaction | Launched crumple, body folds, ragdoll arc; never a stiff horizontal board. | Planned |
| 031 | Base | `air_tumble` | 14 | air reaction | Falling ragdoll; limbs flop out of phase; not a prone knockout pose. | Planned |
| 032 | Base | `knockout` | 16 | system | Knees buckle, mask tips onto its side, cable settles; no getup or missing accessories. | Planned |
| 033 | Base | `chase` | 16 | system | Aggressive homing boot sprint after launcher, mic tucked in; no root motion baked. | Planned |
| 034 | Base | `crash` | 16 | system | Shoulder-first grab lunge, free hand opens and closes at close range; no rope projectile. | Planned |
| 035 | Base | `exchange` | 16 | system | Twist behind bandana-and-mask fold, vanish, return to guard; no opponent body. | Planned |
| 036 | Base | `reflect` | 16 | system | Slap the mic grille sideways across an imagined projectile path; cable is not a shield. | Planned |
| 037 | Base | `surge` | 16 | system | Plant boots, pull mic close and flex chain forward; short contained gold pulse. | Planned |
| 038 | Base | `intro` | 6 | system | Adjust gold glasses with free hand, tilt mic toward mouth, assume yelling guard. | Planned |
| 039 | Base | `select` | 8 | selection | Character-select showcase loop. Same fighter, slightly more posed for the camera than idle. | Planned |
| 040 | Base | `air_parry` | 8 | system | Knees tuck while mic forearm and free glove brace across the mask; reopen guard. | Planned |
| 041 | Base | `throw` | 16 | system | Rope Escort: short-range chain loop clinch, hip pivot, compact two-hand directional sling. No victim. | Planned |
| 042 | Base | `grabbed` | 14 | system | Mask compresses at the hold point, boots leave the baseline, free hand reaches; retain mic. | Planned |
| 043 | Base | `thrown` | 14 | system | Mask and thin limbs tumble sideways; rope chain and mic cable lag without tangling into limbs. | Planned |
| 044 | Base | `thrown_up` | 14 | system | Upward mask lift, knees tuck then extend; glasses and bandana remain attached. | Planned |
| 045 | Base | `parry_stun` | 8 | system | Free hand springs open, mic jerks upward, mouth freezes in startled shout; no dizzy symbols. | Planned |
| 046 | Base | `sick_cough` | 20 | special | Mask inhales and pleats compress, then coughs one sickly olive-green puff toward RIGHT; free hand braces the mask; recover with a short shudder. | Planned |
| 047 | Base | `overhead_mic` | 20 | special | Grip cable with free hand and release mic head, swing it FROM BEHIND the body UP OVER the crown and DOWN IN FRONT toward RIGHT; cable tightens on the arc, then reel mic back into its hand. | Planned |
| 048 | Base | `yap` | 20 | special | Feet brace wide, the existing yelling mouth stretches wider, mask pleats flare, one concentric pale-gold sound cone bursts RIGHT; mouth and body settle back. | Planned |
| 049 | Base | `gold_rope_reel` | 20 | special | Lift the SAME rope chain off the body, hold one end, cast a single open lasso RIGHT, pull the taut rope inward, pivot and fling toward selected direction, then put chain back on. No second worn chain. | Planned |
| 050 | Base | `sole_check` | 20 | special | Drop the mask low and skid the lead boot across ankle height, rear leg folds, then plant and stand; chain bounces above floor. | Planned |
| 051 | Base | `backstage_slip` | 20 | special | Snap mask to a narrow profile, quick paired-boot shuffle in chosen direction and reopen into guard; microphone never teleports to the other hand. | Planned |
| 052 | Base | `feedback_fever` | 24 | super/ultimate | Point the mic RIGHT, press forward with mask and release three increasingly compressed sound rings; one body, contained local sound ripples. | Planned |
| 053 | Base | `rope_a_dope` | 24 | super/ultimate | Unhook chain, swing one loop as a horizontal figure-eight across the front, tighten into the final strike, catch and rewear; no duplicate chain. | Planned |
| 054 | Base | `fever_break` | 24 | super/ultimate | Cough curls back into the mask, red seam lines heat, microphone and cable dissolve into the same core, mask pleats stretch into flame torso/head, crown ignites; glasses, bandana, chain and boots persist. | Planned |
| 055 | Base | `throw_left` | 16 | release branch | Rope Escort: short-range chain loop clinch, hip pivot, compact two-hand directional sling. No victim. Release branch: LEFT at same origin. | Planned |
| 056 | Base | `throw_up` | 16 | release branch | Rope Escort: short-range chain loop clinch, hip pivot, compact two-hand directional sling. No victim. Release branch: UP at same origin. | Planned |
| 057 | Base | `gold_rope_reel_left` | 20 | release branch | Lift the SAME rope chain off the body, hold one end, cast a single open lasso RIGHT, pull the taut rope inward, pivot and fling toward selected direction, then put chain back on. No second worn chain. Release branch: LEFT at same origin. | Planned |
| 058 | Base | `gold_rope_reel_up` | 20 | release branch | Lift the SAME rope chain off the body, hold one end, cast a single open lasso RIGHT, pull the taut rope inward, pivot and fling toward selected direction, then put chain back on. No second worn chain. Release branch: UP at same origin. | Planned |
| 059 | Base | `sick_cough_puff` | 12 | FX | Olive-green contained puff, expands and dissipates; one gameplay hit. | Planned |
| 060 | Base | `yap_wave` | 12 | FX | Pale-gold pressure cone/rings; abstract shapes, never the letters YAP. | Planned |
| 061 | Base | `feedback_ring` | 12 | FX | One sound ring, reused for three independently timed pulses. | Planned |
| 062 | Base | `fever_break_flare` | 16 | FX | Red/black/cyan ignition flare; no damaging collision. | Planned |
| 063 | Fire | `idle` | 6 | locomotion | Bent-knee flame guard; crown splits into controlled tongues and rejoins; both fists read. | Planned |
| 064 | Fire | `walk_forward` | 6 | locomotion | Boots step right while flame calves stretch behind their own footfalls, then catch up. | Planned |
| 065 | Fire | `walk_backward` | 6 | locomotion | Backward measured steps; keep face and fists right; flame ribbons curl forward. | Planned |
| 066 | Fire | `run` | 6 | locomotion | Boot-driven run, torso leans forward and crown streams backward; not a fireball. | Planned |
| 067 | Fire | `crouch` | 4 | locomotion | Squash the connected flame torso down between bent knees; preserve glasses and boot size. | Planned |
| 068 | Fire | `jump` | 6 | locomotion | Compress, spring up, stretch through apex, gather to land and recover with both boots. | Planned |
| 069 | Fire | `dash` | 4 | locomotion | Quick flare-skate on both solid boots; flame legs stretch without growing a third leg. | Planned |
| 070 | Fire | `charge` | 6 | locomotion | Draw flame inward around a compact torso, crown brightens, fists tighten; one core. | Planned |
| 071 | Fire | `teleport` | 4 | locomotion | Generic system flame-fold vanish and reform; distinct from the traveling Flashmelt Step. | Planned |
| 072 | Fire | `counter_parry` | 2 | locomotion | Generic flame-forearm brace, then restore its shape; no automatic invulnerability. | Planned |
| 073 | Fire | `light_quick` | 8 | normal | Needle-tip flame jab with a narrow fist; immediate connected recoil. | Planned |
| 074 | Fire | `light_b` | 8 | normal | Opposite-arm cross; forearm briefly flattens into a broad ribbon before recoiling. | Planned |
| 075 | Fire | `light_c` | 8 | normal | Open flame-palm hook curling in a crescent; not a straight or a duplicate fist. | Planned |
| 076 | Fire | `elbow` | 14 | normal | Compact elbow swells into a furnace-bell shape and contracts close to the torso. | Planned |
| 077 | Fire | `heavy_b` | 14 | normal | Bent-leg piston kick; solid lead boot thrusts as flame shin stretches behind it. | Planned |
| 078 | Fire | `heavy_normal` | 20 | normal | One forearm becomes a broad flame mallet for a descending smash, then becomes a hand. | Planned |
| 079 | Fire | `crouch_light` | 8 | normal | Crouching narrow flame knuckle darts along shin height; connected arm stays visible. | Planned |
| 080 | Fire | `low_sweep` | 14 | normal | Single crescent flame-leg sweep led by the solid boot; retracts below knee height. | Planned |
| 081 | Fire | `crouch_heavy` | 20 | normal | Crouched shoulder becomes a rising wedge of flame; distinct from a fist uppercut. | Planned |
| 082 | Fire | `uppercut` | 20 | normal | Pilot-Light Rise: coil low, narrow spiral fist drives up, then gather into air guard. | Planned |
| 083 | Fire | `air_l` | 8 | normal | Airborne tiny flame-palm snap, both knees tucked; compact silhouette. | Planned |
| 084 | Fire | `air_m` | 14 | normal | Airborne open backhand stretches in a diagonal ribbon and folds to guard. | Planned |
| 085 | Fire | `air_h` | 20 | normal | Airborne two-handed molten anvil smash; hands merge into one connected mass, then split into two. | Planned |
| 086 | Fire | `air_k` | 14 | normal | Airborne heel drop; one boot leads a hooked flame calf while the other leg folds. | Planned |
| 087 | Fire | `stand_block` | 8 | system | Two flame forearms overlap in a compact high guard; tongues bend away, then reset. | Planned |
| 088 | Fire | `crouch_block` | 8 | system | Squashed low torso behind compact forearm crescent; both boots stay distinct. | Planned |
| 089 | Fire | `light_hit_reaction` | 8 | system | Flame cheek dents and snaps back; glasses remain aligned, both hands stay readable. | Planned |
| 090 | Fire | `heavy_hit_reaction` | 14 | system | Torso shears sideways into one tethered flame ribbon, then gathers over the planted boots. | Planned |
| 091 | Fire | `air_hit_light` | 8 | air reaction | Airborne light pop; limbs loose and folding; accessories stay on; not knockout. | Planned |
| 092 | Fire | `air_hit_heavy` | 14 | air reaction | Launched crumple, body folds, ragdoll arc; never a stiff horizontal board. | Planned |
| 093 | Fire | `air_tumble` | 14 | air reaction | Falling ragdoll; limbs flop out of phase; not a prone knockout pose. | Planned |
| 094 | Fire | `knockout` | 16 | system | Crown sputters, knees fold, body slumps into one low ember shape with identifiable accessories. No getup. | Planned |
| 095 | Fire | `chase` | 16 | system | Boot-led homing flame dash, crown trailing; no detached clone or extra torso. | Planned |
| 096 | Fire | `crash` | 16 | system | Open both heat palms in a forward grapple lunge; torso remains compact. | Planned |
| 097 | Fire | `exchange` | 16 | system | Flame torso twists into a vertical ribbon then reforms; preserve a single body. | Planned |
| 098 | Fire | `reflect` | 16 | system | One hand flattens into a curved heat paddle and flips outward, then reforms fingers. | Planned |
| 099 | Fire | `surge` | 16 | system | Crown flares and fists compact, controlled cyan edge pulse; does not refill the form timer. | Planned |
| 100 | Fire | `intro` | 6 | system | Flame crown lifts behind bandana; chain settles, boots plant; Fire is not a separate roster slot. | Planned |
| 101 | Fire | `select` | 8 | selection | Character-select showcase loop. Same fighter, slightly more posed for the camera than idle. | Planned |
| 102 | Fire | `air_parry` | 8 | system | Airborne knees tuck; flame wrists form a small crescent brace and separate cleanly. | Planned |
| 103 | Fire | `throw` | 16 | system | Ember Press: close two-palm hold, compress a heat cuff around empty contact space, then pitch in stick direction. No victim. | Planned |
| 104 | Fire | `grabbed` | 14 | system | Torso squeezes at the contact point; legs stretch toward dangling solid boots; no escape implied. | Planned |
| 105 | Fire | `thrown` | 14 | system | Connected flame-body tumble, crown and two limbs streaming with two boots attached. | Planned |
| 106 | Fire | `thrown_up` | 14 | system | Upward elastic torso stretch, feet lift, then compact for aerial recovery. | Planned |
| 107 | Fire | `parry_stun` | 8 | system | Both flame hands spring open; crown stalls and flares once, then returns to guard. | Planned |
| 108 | Fire | `firebreath` | 20 | special | Draw flame inward through torso, open shouting mouth and breathe a sustained red/coral flame cone RIGHT with black flame pockets and fine cyan edging; crown bows with flow, then reforms. | Planned |
| 109 | Fire | `stretch_furnace` | 20 | special | Rear fist compresses small, forearm stretches as one connected red ribbon toward RIGHT, fist swells at tip for impact, ribbon recoils and reforms normal hand. Exactly one attacking fist. | Planned |
| 110 | Fire | `wick_whip` | 20 | special | Lead flame calf unspools sideways into a low crescent with the same boot at its end, sweeps RIGHT at ankle level and coils back into one leg. | Planned |
| 111 | Fire | `furnace_rise` | 20 | special | Squash torso low, coil arm into a broad corkscrew flame column, drive up with fist at crown height, then uncoil into guard. Not the narrow normal uppercut. | Planned |
| 112 | Fire | `flashmelt_step` | 20 | special | Flatten torso into a narrow connected flame ribbon between the two moving boots, slide, then lift neck/head and reform. Glasses, bandana and chain track the single core. | Planned |
| 113 | Fire | `hollow_head_clinch` | 20 | special | Open both flame palms for a close hold, lean flame head forward through EMPTY enemy-head contact space; head becomes one connected flame ribbon, pull neck upright and rebuild crown, mouth, bandana and glasses into the SAME head. No victim or gore in art. | Planned |
| 114 | Fire | `kiln_carousel` | 24 | super/ultimate | Both flame arms flatten into two broad orbiting ribbons while torso pivots, then curl into exactly two fists; solid boots support the spin. | Planned |
| 115 | Fire | `chimney_choir` | 24 | super/ultimate | Plant both boots, flatten both palms downward, send two controlled pulses along the floor line and raise both hands as separate pillar FX erupt ahead; never draw a floor. | Planned |
| 116 | Fire | `last_ember` | 24 | super/ultimate | Gather crown and arms inward into one compact flame bell, thrust a single huge connected fire fist RIGHT, recoil, collapse the flame silhouette and restore the original pleated mask, microphone and cable at the same origin. No victim. | Planned |
| 117 | Fire | `throw_left` | 16 | release branch | Ember Press: close two-palm hold, compress a heat cuff around empty contact space, then pitch in stick direction. No victim. Release branch: LEFT at same origin. | Planned |
| 118 | Fire | `throw_up` | 16 | release branch | Ember Press: close two-palm hold, compress a heat cuff around empty contact space, then pitch in stick direction. No victim. Release branch: UP at same origin. | Planned |
| 119 | Fire | `hollow_head_clinch_left` | 20 | release branch | Open both flame palms for a close hold, lean flame head forward through EMPTY enemy-head contact space; head becomes one connected flame ribbon, pull neck upright and rebuild crown, mouth, bandana and glasses into the SAME head. No victim or gore in art. Release branch: LEFT at same origin. | Planned |
| 120 | Fire | `hollow_head_clinch_up` | 20 | release branch | Open both flame palms for a close hold, lean flame head forward through EMPTY enemy-head contact space; head becomes one connected flame ribbon, pull neck upright and rebuild crown, mouth, bandana and glasses into the SAME head. No victim or gore in art. Release branch: UP at same origin. | Planned |
| 121 | Fire | `revert_to_base` | 20 | transformation | Crown draws into the single core, red flame face folds back into the pleated mask, vest dissolves, mic/cable reappear in owner hand, same boots and root; restore base guard. | Planned |
| 122 | Fire | `firebreath_cone` | 12 | FX | Mouth-anchored red/black/cyan cone; three gameplay pulses, not twelve hits. | Planned |
| 123 | Fire | `stretch_furnace_edge` | 8 | FX | Optional attached edge highlights only; the actual extended arm is character geometry. | Planned |
| 124 | Fire | `chimney_pillar` | 16 | FX | One reusable vertical red/black/cyan pillar, spawned twice with separate hit IDs. | Planned |
| 125 | Fire | `last_ember_burst` | 16 | FX | Final contained impact flare; no target and no extra fighter. | Planned |

## Two-form combat drawings



### Normal attacks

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

### Base specials, grabs, supers, transformation and FX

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

## Fire combat drawing brief

### Normal attacks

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

### Fire specials, grabs, supers, return and FX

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


## Final checks

Trace the two opposing arm roots, two underside leg roots, elbows/knees and prop ownership in every cel. Check chain/cable separation and no knee crossing the necklace or front panel. Inspect pose order and loop joins at sprite size. Verify sequential PNGs, unique hashes, RGBA, transparent edges, common scale/root, support vs flight, six-frame previews and ZIP CRC integrity. Export checks do not validate live gameplay collision, balance or import.
