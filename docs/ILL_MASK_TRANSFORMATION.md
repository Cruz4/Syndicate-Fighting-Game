# ill Mask — two-in-one transformation specification

**Status:** Proposed design; no engine changes or runtime tests supplied. Values here apply only to the new fighter. **One roster slot (21), two forms, one actor, one health pool.** Display names are `ill Mask` and `ill Mask (Fire)`; stable form IDs are `ill_mask` and `ill_mask_fire`.

## Resource and lifetime contract

| Rule | Proposed behavior |
| --- | --- |
| Default spawn | Base form on every new round; never spawn Fire as a second selectable roster member |
| Meter | Shared 0–1000 pool; both ordinary supers cost 500; not two separate form meters |
| Base ultimate | `236236H`, FEVER BREAK, requires 1000 meter, grounded actionable state, no hitstun/blockstun/grab; deduct once on accepted input |
| Transformation timing | Startup 32 / active 0 / recovery 10 ticks, 24 cels. Form swap at completion of startup, before recovery; cannot act during recovery |
| Timer start | 900 eligible simulation ticks (15 seconds at 60 Hz), starts AFTER the 10-tick recovery, not on input |
| Interrupt before swap | Normal hittable startup; a hit interrupts, cancels the swap, spent meter stays spent; no hidden armor or invulnerability |
| Interrupt after swap | A hit during recovery leaves Fire active; timer starts when scheduled recovery ends; normal hitstun still applies |
| Damage/health | Shared current HP, max HP, damage scaling and existing status effects. No heal, refill, shield, passive touch burn or damage immunity |
| Meter in Fire | Regular accumulation continues under existing engine rules; two Fire supers still require 500 each |
| Timer progression | Advances during neutral, movement, attacks, ordinary hitstun and ordinary blockstun; freezes for global pause, hitstop, confirmed cinematics and paired grapple holds |
| Timeout | When duration reaches 0, set `pending_base_return`; refuse new Fire specials/supers, then return at first safe state boundary |
| Safe boundary | Not in attack startup/active/recovery, hitstun, blockstun, grapple, throw release or cinematic. If airborne, defer until landing; never cancel a hit or escape a hold by timing out |
| Normal return | `revert_to_base`, 20 cels mapped to a proposed 20-tick nonattacking vulnerable return; no forced displacement, healing or added invulnerability |
| Early cash-out | Fire `236236H` LAST EMBER, requires timer >0 and an actionable grounded state; consumes remaining timer immediately, no extra meter, always schedules base return |
| Last Ember result | One blockable mid starter. Hit may enter a synced cinematic; block/whiff still spends the form. On completion use base idle directly because its 24-cel animation includes reversion; do not play a duplicate revert clip |
| Last Ember interruption | If interrupted, set pending return and finish existing hitstun first; no meter or timer refund, no free break from the hit |
| Repeat activations | May transform again after returning to base only after earning 1000 meter anew. Surge/throws/supers never reset duration |
| KO / round end | Cancel pending activations and world FX. Finish the current form's KO art; on next round reset to base. No forced mid-KO morph |

The 15-second duration is a proposed starting balance value, not an instruction to change the game's existing simulation clock. Health stats never recompute mid-round from the displayed DEF role rating. Do not give Fire an extra life.

## State handoff and collision

The single actor retains its arena/world position, facing, velocity, grounded state, lock-on target, input ownership, damage combo ID and physics body. Swap move dictionary and animation namespace atomically. Keep one body and one hurtbox owner; do not spawn a second fighter. Keep the existing arena camera, movement controls and universal inputs.

Both idle forms draw at 320 world-pixel height. Use one fixed scale per form derived once from its aligned idle; preserve that scale across its cels. Shared root is (256,430). The wider base mask and taller Fire crown use form-specific authored hurtboxes at the same world root. Do not turn every flame tip, cyan edge or cable pixel into a hurtbox. Stretch Furnace's connected extended arm has a deliberate vulnerable region; fire deformation does not imply intangibility. Head-reforming grab keeps an authored core hurtbox even when the flame head passes through its contact space.

No snapping out of walls, root re-centering, opponent collision disabling or world teleport occurs just because the silhouette changes. Clamp any actual movement by arena collisions. Decorative flames have no passive damage. Only active gameplay events deal damage.

## Equipment continuity

1. Base has exactly one gold chain and one wired microphone. Gold Rope Reel and Rope-a-Dope remove the chain during use; it cannot remain worn as a duplicate.
2. On FEVER BREAK, the mic and its cable dissolve visibly into the same flame core. They are disabled in Fire; no loose mic prop may remain on the arena floor.
3. Bandana, glasses, chain and solid redesigned boots persist in Fire. The neck/head is flame, not flesh. The soot-black vest is form-specific flame/soot costume, not a new human body.
4. Base return reconstructs the pleated mask and restores exactly one mic/cable in their initial equipment slots. Track owned props by actor, not by animation frame, so repeated transformations do not clone props.

During base two-handed chain actions, temporarily park the one microphone in a small mask-edge retention loop, gather its cable and return it to the right hand on recovery. The chain and mic cable remain visibly different. Overhead Mic releases the single mic head and controls its cable instead; it never spawns an extra mic. Clip whiffs, successful releases and interruptions all restore the same owned props exactly once.

## Grapple event contract

L+K / X+A is the shared basic directional throw: base Rope Escort, Fire Ember Press. `63214H` is the unique command grab in each form: Gold Rope Reel / Hollow-Head Clinch. Basic throws catch at close range (proposed 40 world px); base lasso reaches at most 160 world px; Fire clinch reaches 45 world px. All require grounded targets and fail against hitstun, blockstun or existing throw immunity. Commands do not grab behind the actor.

Use a paired engine event with attacker/victim sockets. Capture one victim only; if several are in range, choose closest valid target using stable actor ID as a tie-break. Apply damage once at the authored release/impact event. Fire burn-hold is the throw's total damage, not repeated per-cel damage or a new damage-over-time status.

Direction latches at the catch: up overrides horizontal, left/right aim horizontally, neutral defaults forward. Basic throw succeeds over 30 ticks; command grab succeeds over 36 ticks; catch/whiff S/A/R are in the form briefs. Basic throw can break in first 8 held ticks with the game's throw-break input, if supported; command grab cannot. Integrate with existing global throw behavior rather than modifying the other fighters. On break/interruption, release each actor exactly once and restore the removed chain to its owner. No throw is a guaranteed combo after a normal in these proposals.

For Hollow-Head Clinch: palms hold the target, flame head travels through the target's head contact space without injury depiction, neck lifts back up and the head reforms. Victim head remains intact. Glasses and bandana follow the temporary flame-head control socket and reunite with the same head. Attacker animation contains no victim or enemy head. Use separate victim animation and camera to communicate overlap in game. Do not stretch or remove the actual enemy head.

Large world FX use event IDs tied to actor/form activation. Expire base cough/sound projectiles when Fire commits, and expire Fire hazards when base return commits; their brief lifetimes cannot extend a form or re-hit after cleanup. If KO/round-end occurs, cleanup wins over all pending releases/spawns.

## Additional animation requirements

| Clip | Owner | Cels | Use |
| --- | --- | --- | --- |
| `fever_break` | Base | 24 | Complete ignition; lives in the base ultimate slot, not a second special |
| `revert_to_base` | Fire | 20 | Natural-timeout return, completes as base idle; no attacking hitbox |
| `last_ember` | Fire | 24 | Early cash-out; includes reversion inside this animation |
| `throw_left` / `throw_up` | Each form | 16 each | Auxiliary basic-throw release branches; `throw` is the default/right branch |
| `gold_rope_reel_left` / `gold_rope_reel_up` | Base | 20 each | Auxiliary lasso release branches |
| `hollow_head_clinch_left` / `hollow_head_clinch_up` | Fire | 20 each | Auxiliary clinch release branches |

Optional debug/training form selection may preview Fire's `intro`; production character select must show only ill Mask. New auxiliary clip keys and form switching require actual engine integration; no current loader support is assumed.

## Implementation acceptance checks

- Activate at exactly 1000 meter: one deduction, no damage burst, no HP change, same actor/root. At 999, fail without spending. Hit during pre-swap startup cancels transformation without refund.
- Compare elapsed eligible ticks to 900; pause/hitstop/grapple/cinematic rules must not depend on display FPS. Timeout cannot interrupt a move, escape hitstun, break a throw or cancel landing.
- Test both form kits, all four air buttons, 2M jump-cancel, both blocks, every system clip and each directional release. Ensure form-prefixed clip lookup; no missing clip silently falling back to a different fighter.
- Lasso miss restores exactly one chain; active chain is never worn twice. Repeated transformations produce exactly one mic, one cable and one chain owned by the fighter.
- Head-through grab never removes victim anatomy, never duplicates attacker head and never grants free invulnerability. A timeout during it waits for paired release.
- Last Ember spends the form on hit, block and whiff; interruption defers return; already-expired form cannot cash out. No repeated free cash-out.
- Verify thin limbs, costume, boots, right-facing direction, transparent bounds, fixed 512 canvas/root, unique first-three-cel signatures and correct FX hit IDs before marking any production action complete.
- Run proposed routes against standing, crouching, airborne, blocking and recovering targets at 60 Hz. Mark only actual connected routes verified; reset/movement/throw setups stay labeled.
