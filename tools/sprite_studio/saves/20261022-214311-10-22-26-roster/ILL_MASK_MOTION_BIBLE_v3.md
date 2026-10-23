# ill Mask — cloth acting and sprite direction v3

## Current direction

The user rejected the rigid cutout walk, locked microphone arm, fixed mouth, art mismatch and excessive rear-view emphasis. This revision supersedes v2 construction studies and any older instruction to hold the microphone at the mouth throughout movement. Keep the previously requested shorter legs and slightly lower mask body. The new drawings are a reviewable redraw, not a claim of user approval or engine integration.

## Material and acting

The mask itself is a lightweight, pleated medical face mask, not a person wearing one. Its head and torso are one broad thin cloth form. Animate the upper and lower seams, pleat spacing, diagonal fold compression, soft bowing and delayed corner motion. Weight shifts should pass through the cloth before the chain, bandana and cable settle. Use moderate elastic deformation with the same underlying proportions; never create a stiff solid rectangular board, a thick leather box, or a liquid blob.

Both arms move through an action. The anatomical right hand owns the single wired microphone. It can lower, swing behind the hip, cross in front and return; it is not anchored to a constant screen point. The free left hand counter-swings with relaxed fingers and wrist changes. Exactly two arms, two hands, two legs and two boots. No detached hands or duplicated equipment.

The mouth is part of the living cloth and follows its tilt, curvature and effort. Closed smiles, small breathing shapes, clenched teeth and large shouting shapes are action-specific. Do not reuse one mouth as a printed decal across an animation. The glasses, bandana and rope chain follow the same body surface.

## Orientation and rendering

Use the supplied SilentVerse, TidalCaptain and Inkwraith actual sprites for rendering: compact crisp raster game art, fine dark contours and controlled shaded details. The original mask sketch supplies identity only. Do not copy another fighter's anatomy, clothing or attack pose. The game examples remain the style authority, not any rejected generation.

The game camera stays fixed. Use natural body lean and small torso twists while the front panel remains readable. A mask has depth and a back, but walking and idle do not require a deliberate back reveal, cutaway, hollow cavity or full rotation. Feature occlusion follows the actual viewpoint only when needed.

## First two actions

Idle is a six-drawing inhale/exhale/settle loop. Boots remain in a compact planted stance while the cloth, face, elbows, hands, chain, bandana and cable participate. It is not merely a whole-image vertical bob.

Walk Forward is six new drawings covering contact, support and passing on each leg. The mic arm and free arm swing opposite the leg cycle. The cloth twists and compresses with weight transfer. The clip plays in place at one root; forward arena travel is supplied by the game. The last passing drawing was redrawn to bring the raised boot forward rather than leaving it trailing behind.

## Export contract

Each action has its own ZIP with six numbered 512×512 RGBA PNGs, a looping GIF preview, clip metadata, exact prompts and this direction file. Use one construction scale across all twelve cels, derived once from Idle 001. Export applies uniform scaling, root registration and isolated alpha-speck cleanup only. No limb warps, puppet rig transforms, mirroring, crossfades, optical flow or duplicate padding creates the poses. Fixed origin is (256,430), facing right, neutral height 320 world pixels. World travel is not baked into the images. GIF timing is a preview; simulation timing is separate.

All move timings, damage, form duration and combo routes remain proposals until tested in the game. The art correction does not modify combat rules or the original 20 fighters.

## Arm and leg attachment correction

The same-side arm draft and the knee-over-chain draft were rejected. Never use them as anatomy references. In the current front/three-quarter camera, the microphone arm starts at the outer image-left red side seam; the free arm starts at the opposite image-right side seam. Trace upper arm, elbow and hand together. A forearm crossing the front does not relocate its root. Do not attach an arm to the middle of the pink panel or underside, and do not swap microphone ownership.

Both legs emerge from two distinct points UNDER the lower red hem. Raised thighs and knees stay beneath the cloth front and clear of the gold necklace. Keep a continuous gold rope U over the front of the mask. Do not pass a leg through the mask, hook a knee over the necklace, or wrap the chain around a knee. Props and limb roots stay separate through all cels. Both boots stay connected to their own legs.

Continue soft cloth deformation, moving hands and wrists, changing expressions and natural small turns. Correct attachments do not mean freezing the limbs. No forced rear exposure. Keep the short-leg proportions and established boots. Check every new cel at full resolution and game size; counting two arms alone is not sufficient.

## Current export progress

Idle, Walk Forward, Walk Backward and Run each have six drawings. Walk Forward cel004 was repaired. Run cels003/005/006 were corrected so raised legs do not cross the necklace. The remaining clips in the full plan are still queued. The current uploaded brief pack adds select(8), air_hit_light(8), air_hit_heavy(14) and air_tumble(14 loop) to both forms. Source-pixel camera registration on the edited Run005 uses unchanged upper-body features only; it is a uniform whole-image framing correction before the common export scale, not a pose-bound fit or limb warp. Runtime import and collision are unverified.
