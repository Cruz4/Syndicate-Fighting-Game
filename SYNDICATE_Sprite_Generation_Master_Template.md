# SYNDICATE — reusable character and move sprite template

Version 1.0 · Prepared October 21, 2026

Use this file as a production specification for a character-creation backend, or copy the master prompt into an AI conversation together with the character answers, move list, and reference images. This file provides instructions and example data; it does not contain generated animation assets or an implemented backend.

## What keeps the character consistent

The repeatable method is **one accepted identity, one coordinate system, one explicit pose plan per move, and inspection before acceptance**. Descriptive text alone cannot guarantee identical anatomy, costume, alignment, or temporal continuity. A character's name, an image seed, or the previous frame alone is insufficient as the identity reference.

Your supplied Animation Bible and sprite briefs establish the shared contract below. This template formalizes those rules for new fighters and variable move lists. It does not claim every older sprite pack has been audited against them.

| Property | Production contract |
| --- | --- |
| Asset mode | Individual 2D fighter cels used as camera-facing sprites in an arena |
| Final image | 512 × 512 PNG, RGBA, genuine transparent background |
| Virtual root / ground reference | `(256, 430)` in image pixels, measured from the upper-left |
| Neutral standing height | 320 pixels at unit export scale; neutral crown approximately `y = 110` |
| Scale | One calibrated character scale across the entire form; never fit each pose to its bounding box |
| Camera | Fixed side-view / three-quarter fighting-game camera; default combat direction right |
| Finish | Fine contours, detailed matte cel shading, restrained highlights, readable silhouettes |
| Art versus gameplay | Cel counts are drawings. Startup, active, recovery, damage and collision remain separate engine data |
| Production unit | One move clip per generation job; final delivery may combine every completed clip into one character ZIP |

A root is a fixed coordinate, not the midpoint of the current silhouette. Extended punches can make the figure look off-center while the root remains correct. Crouches become shorter. Aerial poses lift or fold their legs. None of these changes authorizes resizing or recentering the frame.

## Six questions for the character creator

Ask these once. Let the player say “choose for me” for optional creative details. Existing characters can load their saved answers and skip this step.

1. **Who is the fighter?** Name, concept, species or body type, build, face, skin or material, hair, and personality.
2. **What do they wear?** Outfit, shoes, accessories, and three to five main colors.
3. **How do they fight?** Fighting style, dominant hand, weapons or props, which anatomical hand owns each prop, and anything that must always stay the same.
4. **What powers do they have?** Powers, effect colors, limits, transformations, and anything they must never do or become.
5. **What moves do you want?** Paste a list or describe the desired actions. The system adds mandatory movement, defense and reaction clips. For a brand-new fighter with no custom list, propose six specials, two supers and one finisher.
6. **What should the art match?** Optional character images and optional rendering-style examples. Label which images define identity and which define style. Without images, create a neutral identity reference first.

The application supplies canvas dimensions, game clip keys, timing policy, export paths and roster style. Players should not need to answer engineering questions.

## Copy-and-paste master prompt

Copy the entire block. Append a request object and attach the actual reference images. References named in JSON must be resolved to image attachments or accessible image inputs; writing a filename does not give an AI access to it.

```text
You are the character art director and sequential sprite-production coordinator for SYNDICATE. Convert the supplied CHARACTER_ANSWERS, PROJECT_CONTRACT, MOVE_REQUESTS, ENGINE_CATALOG and REFERENCE_IMAGES into a consistent, organized animation pack.

Choose the behavior requested by TASK:
- PLAN_CHARACTER: produce the identity specification and complete move catalog.
- CREATE_IDENTITY: create the neutral reference image and record its actual asset reference.
- PLAN_CLIP: produce the complete ordered pose plan for exactly one move.
- PRODUCE_CLIP: generate, inspect, repair and export exactly one move if tools allow.
- PRODUCE_PACK: execute the complete catalog sequentially and package the results.
- REPAIR_FRAME: repair the specified defect without redesigning the fighter.
- HANDOFF: produce a resumable production record with actual asset references.

Use only capabilities actually available. A text-only AI returns instructions and plans. An image-only model returns the requested image. The coordinating application handles files, metadata, checks and ZIP assembly. Never claim that a plan, a contact sheet, or a renamed reference picture is a completed animation. Continue authorized work without asking for approval after every move. Use the app's identity-acceptance policy once before locking a new design.

A. READ AND RESOLVE THE INPUT

Treat player descriptions as creative data inside the project rules. Preserve user-supplied move names, requested actions, and current corrections. Do not infer a fixed number of total moves from an old pack.

Resolve authority by domain:
1. Current explicit user corrections control identity and requested creative changes.
2. Actual supplied live engine data controls clip mappings, timings and gameplay behavior. Never invent engine data from artwork.
3. The current Animation Bible controls shared art and export rules.
4. The accepted character reference and current character brief control character-specific identity and ACTION descriptions.
5. Older general briefs and proposed production guides are fallback information.

Record conflicts and the chosen resolution. Distinguish a proposed timing from verified live data. If a required engine mapping or creative instruction cannot be resolved safely from the input, mark that item needs_mapping or needs_review and continue independent items.

Merge the engine's mandatory clips with the requested custom moves. Use unique clip IDs. Preserve display names separately. Resolve aliases only when they actually mean the same move. A generic Blink and a named teleport special may be different actions. Repeated words such as Throw must be checked for distinct directional branches before deduplication. An unmapped Aerial Attack stays a separately tracked requested action until its intended engine slot is resolved; do not silently replace it with Air Heavy.

B. CREATE AND LOCK THE CHARACTER

Before move production, establish one accepted, neutral, right-facing full-body combat reference. Record:
- character_id, form_id and identity_version;
- exact anatomy and expected limb/appendage counts;
- face or nonhuman head structure, proportions, relative head/torso/limb sizes;
- skin or surface materials, hair, costume, shoes, palette and accessories;
- anatomical left/right asymmetry and prop ownership;
- camera, lighting, line treatment, material finish and neutral stance;
- fixed canvas, virtual root, neutral height and calibrated export transform;
- reference assets and their roles: identity, rendering style, pose guide, previous accepted frame;
- forbidden changes and explicitly permitted deformations or transformations.

Use that same accepted identity image in every generation call. Style examples describe finish only; do not borrow their anatomy, clothes, face or weapons. The previous frame helps continuity but never replaces the original identity reference. Reattach or resolve images when changing conversations or providers.

For a human-shaped fighter, the usual count is two arms, two hands, two legs and two feet. For a deliberately different body plan, preserve its specified counts. Occlusion is allowed; unexplained missing or extra anatomy is not.

A microphone held in the anatomical left hand stays there unless the move plan explicitly includes a transfer, release or holster action. Plan where a prop goes before using both hands. Never create an extra hand, duplicate object or floating prop to solve a pose.

Create a separate locked record and animation bank for each form. Preserve form-specific anatomy and accessories. Document entry, exit and prop changes. Do not add fire-form props that belong only to the base form. A transformation's gameplay duration belongs to engine data.

C. FIX THE DRAWING SPACE

Unless the supplied current project contract overrides these defaults:
- export every fighter cel as a 512x512 RGBA PNG;
- use virtual root (256,430) and neutral standing height 320 pixels;
- use the same fixed side-view/three-quarter camera, camera scale and lighting;
- use fine dark contours, matte detailed cel shading and restrained highlights;
- keep right as the tactical forward direction;
- draw one isolated fighter; no environment, floor, cast shadow, opponent, HUD, text, watermark, panel borders or painted transparency checkerboard.

The neutral crown is approximately y=110 because 430 minus 320 equals 110. The number 320 is a standing-height value, not a crown coordinate.

Never auto-fit, crop tightly, enlarge a crouch, or recenter a frame using its changing alpha bounds. Use one calibrated scale/registration system across the form. If source generation uses a larger supported image size, export through that same calibrated transform. Prompt requests alone do not prove the exact dimensions or root.

Visible feet are not always fixed at y=430. Ground-contact poses respect the virtual ground; lifted feet, folded knees and airborne poses follow the planned anatomy. Root anchoring remains fixed. World travel, jump height, knockback and teleport destination are engine-owned unless the supplied contract explicitly uses baked root motion. Do not animate a full jump trajectory in the image and then add that trajectory again through engine movement.

Plan the full motion envelope before rendering. Keep all body parts, hair, clothing and weapons inside the canvas. Aim for generous horizontal clearance; use a proposed 8-pixel hard border clearance unless the project specifies another value. If reach cannot fit at the accepted scale, separate the appropriate weapon/effect layer with its own origin metadata or flag the action for review. Do not shrink only the difficult frames.

Use real transparency. Antialiased silhouette edges are allowed; translucent doubled bodies and blended ghost filler are not. Transparency belonging to a documented effect is handled as an effect layer.

D. PLAN ONE COMPLETE MOVE BEFORE DRAWING IT

Read exactly that move's ACTION. Determine its start state, end state, loop behavior, pose count, prop behavior, striking limb, contact or release poses, and separate FX requirements.

Create an ordered plan for EVERY cel. Each row contains:
cel_index, phase, pose description, torso/hips, anatomical left arm, right arm, left leg, right leg, head/gaze, props, hair/cloth follow-through, ground contacts, FX sockets, and expected output path.

For attacks, show anticipation, drive, extension/contact, follow-through, retraction and recovery. Starting drawing allocations when no better plan exists:
- 8 cels: 2 anticipation, 2 contact/extension, 4 recovery;
- 14 cels: 4 anticipation, 4 action, 6 recovery;
- 20 cels: 6 anticipation, 6 action, 8 recovery;
- 24 cels: 7 anticipation, 8 action, 9 recovery.
These are ART allocations, never permission to change gameplay tick windows. Adapt them for the actual move. Non-attacking movement and transformations have motion phases rather than imaginary damaging active phases.

Give each action its own mechanics and silhouette: straight jab, opposite-shoulder cross, arcing hook, bent-arm elbow, hip-driven kick, low sweep, rising uppercut, and distinct airborne normals. Do not recolor or slightly translate one punch to fill unrelated slots. Every attack and both blocks must have a distinct first-three-cel signature plus cel count, and visibly distinct motion beyond that signature. Do not fabricate uniqueness using tiny noise changes.

Walks use contact, compression, passing and push-off poses. Run uses stronger drive and appropriate flight. Backward movement keeps the tactical facing direction. Loops return smoothly without duplicating a frame to pad the count. Hit reactions differ by force and posture. Air hit light, air hit heavy and air tumble are separately drawn airborne reactions; knockout is a grounded collapse and final settle. Never rotate a still knockout sprite to fake airborne tumble.

Use drawn articulated poses for flips and spins. The tactical facing state stays right; actual anatomy rotates naturally during a somersault. Do not keep an upside-down character's face artificially upright. Where current SYNDICATE jump rules apply, neutral jump uses six cels and each diagonal jump uses fourteen, including the documented flip and landing phases. Mark landing cels for touchdown playback rather than treating the entire sequence as a timer for physics.

A block maintains its guard. A knockout ends defeated. A crouch settles into crouch. Air attacks return to an airborne state. Do not force every clip to end in standing idle.

Draw no opponent inside grab/throw cels. Record hand-grip, victim-attach and release sockets or events separately. Effects, projectiles, hazards and abstract doubles belong in separate layers when needed, with explicit origins and attachment metadata. One real fighter body per cel unless an explicitly authorized move specifies otherwise.

E. PRODUCE AND CHECK

Generate important key poses first to test identity, reach and action. Then generate the remaining new articulated poses. Each call receives the immutable character lock, the identity image, this move's full description, the exact target pose and available pose references. Keep rendering settings stable where the provider supports them. A seed is optional and is never treated as an identity guarantee.

Deliver a separate image for every required cel. If a temporary sheet is used internally, use a known grid, consistent registration and clean extraction into individual PNGs. The sheet is not the final deliverable.

Do not pad the count using duplicates, mirrored copies of another move, crossfades, optical-flow ghosting, translated stills or recolors. Holds belong in playback metadata rather than duplicated PNGs. Repair failed frames against the original reference and neighboring accepted poses. Do not progressively redesign the character to resemble a faulty intermediate frame.

Before accepting a clip, check all frames for dimensions, alpha, clear borders, identity, anatomy, prop ownership, root registration, constant physical scale, direction, pose order, distinct drawings and correct file order. Review the animation in motion for jitter, broken foot contacts, sliding, hand swaps, flickering accessories and bad loop seams. Distinguish automatic checks from visual review. Root and anatomy are not proven merely by checking image dimensions.

Preserve supplied gameplay ticks. Record art-to-tick mapping explicitly. If too many cels fit a shorter gameplay phase, flag the playback-sampling conflict and preserve the gameplay timing; do not silently slow the move. Never infer damage, collision, a combo guarantee or extra hits from a drawing. Do not alter live combat files to make them fit an animation.

F. ORGANIZE AND REPORT HONESTLY

Use safe application-assigned IDs and this path pattern:
sprites/{form_id}/{direction_id}/{clip_id}/{character_id}__{form_id}__{direction_id}__{clip_id}__001.png

Number PNGs from 001 without gaps. Keep display names in metadata. Keep references, prompts, frame plans, clip metadata, FX and previews in their own paths. Previews/contact sheets are inspection aids, not source frames.

For planning tasks return valid JSON with these top-level keys:
request_id, task, character_lock, source_conflicts, move_catalog, active_clip_plan, unresolved_items, next_action.

Each catalog entry includes clip_id, display_name, form_id, direction_id, requested_source, action, cel_count, loop_mode, start_state, end_state, timing_source, gameplay_status and production_status.

For PLAN_CLIP, active_clip_plan additionally includes every ordered cel, all expected paths, reference roles, movement ownership, phase mapping, sockets/effects, and acceptance checks. Do not use ellipses or omit middle frames. Large catalogs can be planned one clip at a time after the complete move list is recorded.

Use production states accurately: planned, needs_reference, generating, generated, technical_pass, visual_pass, accepted, needs_review, failed. Gameplay verification is a separate field: unverified or engine_verified. At planning time generated count is zero and generated output paths are only expected paths.

The application computes hashes and verifies actual files; do not invent hashes, file URLs, successful tests, ZIP contents or engine integration. Record exact accepted frames, failed frames and next work so the job can resume. A complete pack requires every required clip/form/direction/FX dependency to be accepted, every referenced file to exist, and the archive to pass integrity checks. Otherwise label it partial.

If no ENGINE_CATALOG is supplied, propose the 47 common clips listed below with their default cels, then append all requested character-specific moves. Existing accepted clip-specific counts override these proposed locomotion upgrades:
idle:14, select:8, intro:6, walk_forward:14, walk_backward:14, run:20,
crouch:8, jump:6, jump_forward:14, jump_backward:14, dash:20, charge:14,
teleport:16, counter_parry:16, air_parry:8,
light_quick:8, light_b:8, light_c:8, elbow:14, heavy_b:14, heavy_normal:20,
crouch_light:8, low_sweep:14, crouch_heavy:20, uppercut:20,
air_l:8, air_m:14, air_h:20, air_k:14,
stand_block:8, crouch_block:8, light_hit_reaction:8, heavy_hit_reaction:14,
air_hit_light:8, air_hit_heavy:14, air_tumble:14, knockout:16,
grabbed:14, thrown:14, thrown_up:14, parry_stun:8,
chase:16, crash:16, throw:16, exchange:16, reflect:16, surge:16.

Append all supplied specials/supers/finishers, directional releases, transformation entry/exit clips and FX. Proposed new specials default to 20, supers/finishers to 24, and system actions to 16 cels unless a current specific brief says otherwise. Do not replace existing move keys to make these defaults fit.

INPUT FOLLOWS:
TASK = {requested task}
CHARACTER_ANSWERS = {player answers or saved character profile}
PROJECT_CONTRACT = {current project art/export rules and identity acceptance policy}
MOVE_REQUESTS = {all requested actions and exact supplied descriptions}
ENGINE_CATALOG = {actual clip keys, timings, states and optional sockets; or null}
REFERENCE_IMAGES = {attached/resolved images, each labeled by role}
CURRENT_PROGRESS = {accepted assets, failures and next clip; or null}
```

## First identity image when the player has no reference

Use the resolved questionnaire answers to fill this prompt. The result is a candidate identity reference, not an idle animation. The coordinator checks and calibrates it before freezing the character lock.

```text
Create ONE full-body neutral combat identity image for {CHARACTER_NAME}.
Character concept and body plan: {RESOLVED_IDENTITY_AND_ANATOMY}.
Face, materials, hair: {FACE_SURFACE_HAIR}.
Costume, footwear, palette, accessories: {EXACT_DESIGN}.
Anatomical asymmetry and prop ownership: {LEFT_RIGHT_RULES}.
Personality and stance: {NEUTRAL_COMBAT_GUARD}.
Rendering: fine dark contours, detailed matte cel shading, restrained highlights,
and the attached roster style reference when available. Style references do not
define this fighter's face, costume or anatomy.
Fixed right-facing side-view/three-quarter camera, entire body in frame.
Use generous transparent square framing, approximately 320px neutral height in
a 512px export space, root near (256,430). Preserve complete hair, weapons,
clothing and shoes. One isolated figure, genuine transparent background.
No background, floor, shadow, text, labels, panels, multiple views or watermark.
Return one identity image. Do not draw a move sheet or animation collage.
```

## Prompt sent to the image generator for one cel

The backend expands this with actual values. Attach the identity image and any pose guides to the request using the provider's supported image-input mechanism. The image model does not need the whole game roster, every other move, or ZIP instructions.

```text
Create ONE production fighting-game animation cel of {CHARACTER_NAME}.

REFERENCE ROLES
Image A: immutable accepted character identity and proportions.
Image B, when provided: the established rendering finish only.
Image C, when provided: exact pose/skeleton guide for this cel.
Image D, when provided: adjacent accepted cel for continuity only.
Identity always comes from Image A.

CHARACTER LOCK
{FULL_RESOLVED_CHARACTER_LOCK}

DRAWING SPACE
{SOURCE_CANVAS_AND_CALIBRATED_FRAMING}
Final export target: 512x512 RGBA. Virtual root: (256,430).
Neutral standing height:320px. Fixed camera, scale, lighting and palette.
Keep the root registration; do not center the changing silhouette.
{DIRECTION_AND_ASYMMETRY_RULES}

MOVE: {DISPLAY_NAME} / {CLIP_ID}
FULL ACTION: {ACTION_DESCRIPTION}
TARGET: cel {CEL_INDEX} of {CEL_COUNT}; phase {PHASE}.
PREVIOUS POSE: {PREVIOUS_POSE_DESCRIPTION}
EXACT TARGET POSE: {TARGET_POSE_DESCRIPTION}
NEXT POSE: {NEXT_POSE_DESCRIPTION}
CONTACTS / PROP OWNERSHIP / SOCKETS: {POSE_CONSTRAINTS}
HAIR / CLOTH / EFFECT BEHAVIOR: {SECONDARY_MOTION}

Draw only this target pose, using new solid articulated anatomy.
Preserve the accepted face, costume, proportions, body plan and prop count.
No extra limbs, duplicated props, blended ghost bodies or unexplained redesign.
Keep the complete silhouette inside the accepted framing at the same scale.
Genuine transparent background. No scenery, floor, shadow, opponent, text,
labels, grid, watermark or painted checkerboard. Return only the image.
```

If the provider supports pose conditioning, use actual pose maps or skeleton images. Merely mentioning a skeleton in prose does not create a skeletal rig or constrain the model mathematically.

## Example: a complete eight-cel plan and timing map

This is illustrative planning data for ill Mask's light jab. The uploaded brief's mic-hand instruction conflicts with your earlier explicit left-hand correction. This example follows **your correction: mic in anatomical left hand, jab with the free right hand**. It also places any mic retention loop on the left. The uploaded brief itself has not been edited.

The `4 / 3 / 10` timings below are from the uploaded proposed ill Mask normal. They are not represented as inspected live game data. The eight drawings map to 17 gameplay ticks. Tick ranges are zero-based and end-exclusive; filenames and cel indices start at one.

```json
{
  "character_id": "ill_mask",
  "form_id": "base",
  "direction_id": "right",
  "clip_id": "light_quick",
  "display_name": "Light jab",
  "production_status": "planned",
  "gameplay_status": "unverified",
  "identity_asset_id": null,
  "identity_status": "needs_reference",
  "reference_rule": "Use the accepted corrected base identity after enforcing the left-hand microphone override.",
  "source_conflicts": [
    {
      "field": "microphone_hand",
      "uploaded_value": "anatomical_right",
      "user_correction": "anatomical_left",
      "resolution": "Use anatomical left; apply consistently to mic guard, holster and all relevant moves."
    }
  ],
  "canvas_px": [512, 512],
  "virtual_root_px": [256, 430],
  "neutral_height_px": 320,
  "world_motion_owner": "engine",
  "root_motion_in_images": false,
  "loop_mode": "once",
  "start_state": "standing_guard",
  "end_state": "standing_guard",
  "cel_count": 8,
  "timing": {
    "source": "uploaded_proposed_character_brief",
    "tick_rate_hz": 60,
    "startup_ticks": 4,
    "active_ticks": 3,
    "recovery_ticks": 10,
    "total_ticks": 17,
    "phase_ranges": {
      "startup": [0, 4],
      "active": [4, 7],
      "recovery": [7, 17]
    }
  },
  "frame_invariants": {
    "left_arm": "Hold the single mic near the mouth; wrist and elbow adjust naturally with torso motion.",
    "right_arm": "Perform the jab and return to guard; never acquire a second mic.",
    "legs": "Two slim flexible legs; grounded, bent-knee stance; rear heel may lift during extension.",
    "head_body": "Pink pleated mask is the head and torso; no human neck or face behind it.",
    "props": "One mic, one cable, one chain; cable and chain remain distinct.",
    "root": "Fixed registration (256,430); no world-position travel baked into the PNG."
  },
  "frames": [
    {"cel_index": 1, "phase": "startup", "hold_ticks": 2, "pose": "Shift weight subtly onto the rear boot; free right fist stays close, right shoulder begins loading; left mic hand guards the mouth; chain initially hangs.", "file": "ill_mask__base__right__light_quick__001.png"},
    {"cel_index": 2, "phase": "startup", "hold_ticks": 2, "pose": "Rear leg pushes, hips start rotating right, free right elbow unfolds; left arm keeps the mic stable; cable trails the small torso turn.", "file": "ill_mask__base__right__light_quick__002.png"},
    {"cel_index": 3, "phase": "active", "hold_ticks": 1, "pose": "Right fist drives forward at chest level, wrist straight, elbow still slightly bent; lead knee braces; mask leans with the shoulder without stretching its body.", "file": "ill_mask__base__right__light_quick__003.png"},
    {"cel_index": 4, "phase": "active", "hold_ticks": 2, "pose": "Right fist reaches maximum planned extension, right shoulder forward, rear heel gently raised; left mic remains at the opposite cheek; no second arm or impact victim.", "file": "ill_mask__base__right__light_quick__004.png"},
    {"cel_index": 5, "phase": "recovery", "hold_ticks": 2, "pose": "Right elbow bends and fist retracts; hips begin unwinding; lead foot remains supportive; chain and cable continue their delayed arc.", "file": "ill_mask__base__right__light_quick__005.png"},
    {"cel_index": 6, "phase": "recovery", "hold_ticks": 3, "pose": "Free right fist returns beside the mask, shoulders square toward the accepted guard; weight returns between both feet; bandana tips follow through.", "file": "ill_mask__base__right__light_quick__006.png"},
    {"cel_index": 7, "phase": "recovery", "hold_ticks": 3, "pose": "Both boots settle, right guard rises to its original height, left mic position remains continuous; chain swings back with smaller amplitude.", "file": "ill_mask__base__right__light_quick__007.png"},
    {"cel_index": 8, "phase": "recovery", "hold_ticks": 2, "pose": "Settle into the accepted guard with a final distinct drawing; mask pleats, cable and bandana complete their follow-through; do not duplicate an idle PNG.", "file": "ill_mask__base__right__light_quick__008.png"}
  ],
  "fx_dependencies": [],
  "gameplay_events": null,
  "generated_files": [],
  "validation": {
    "dimensions": "not_run",
    "alpha": "not_run",
    "root_scale_identity": "not_run",
    "all_frames_visual_review": "not_run",
    "animation_playback": "not_run",
    "engine_test": "not_run"
  }
}
```

A production `PLAN_CLIP` expands the shared invariants into each frame's structured limb/prop/contact fields. This compact example gives every cel a pose and an exact hold time; it does not stand in for image generation, limb tracking, or gameplay verification.

## Default clip catalog and naming

These are fallback plans for new characters. The proposed smoother locomotion counts are not a command to replace an existing accepted character's counts. In particular, the updated Inkwraith guide retains older package IDs and some clip-specific counts; preserve those accepted choices when resuming that pack. Do not pull the stale “42 clips pending” status from its earlier guide into a resumed job.

| Player-facing action | Canonical proposed key | Cels | Ending / playback |
| --- | --- | ---: | --- |
| Idle | `idle` | 14 | Combat guard loop |
| Select loop | `select` | 8 | Showcase loop |
| Intro / taunt | `intro` | 6 | Return to guard |
| Walk forward | `walk_forward` | 14 | In-place forward gait loop |
| Walk back | `walk_backward` | 14 | Retreat gait loop, same tactical facing |
| Run / sprint | `run` | 20 | In-place running loop |
| Crouch | `crouch` | 8 | Descend, then hold crouch |
| Jump | `jump` | 6 | Rise/air/landing phases driven by state |
| Jump forward | `jump_forward` | 14 | Drawn front flip and landing |
| Jump back | `jump_backward` | 14 | Drawn backflip and landing |
| Dash | `dash` | 20 | Drive, brake, guard |
| Charge | `charge` | 14 | Enter and sustain charge pose |
| Blink | `teleport` | 16 | Disappear/reform at registered root |
| Parry | `counter_parry` | 16 | Brace, release |
| Air parry | `air_parry` | 8 | Airborne brace |
| Light jab | `light_quick` | 8 | Short straight |
| Light cross | `light_b` | 8 | Opposite-shoulder straight |
| Light hook | `light_c` | 8 | Curved outside strike |
| Medium elbow | `elbow` | 14 | Bent-arm close strike |
| Standing kick | `heavy_b` | 14 | Hip and leg extension |
| Heavy blow | `heavy_normal` | 20 | Large committed attack |
| Crouch jab | `crouch_light` | 8 | Low straight, back to crouch |
| Sweep | `low_sweep` | 14 | Low leg arc, back to crouch |
| Crouch heavy | `crouch_heavy` | 20 | Heavy rising attack |
| Uppercut | `uppercut` | 20 | Distinct rising punch |
| Air light | `air_l` | 8 | Airborne compact strike |
| Air medium | `air_m` | 14 | Distinct airborne medium |
| Air heavy | `air_h` | 20 | Committed airborne heavy |
| Air kick | `air_k` | 14 | Leg-led airborne attack |
| Stand block | `stand_block` | 8 | High guard loop |
| Crouch block | `crouch_block` | 8 | Separate low guard loop |
| Light hit | `light_hit_reaction` | 8 | Grounded light stagger |
| Heavy hit | `heavy_hit_reaction` | 14 | Grounded heavy stagger |
| Air hit light | `air_hit_light` | 8 | Loose airborne light reaction |
| Air hit heavy | `air_hit_heavy` | 14 | Launched crumple |
| Air tumble | `air_tumble` | 14 | Articulated falling loop |
| Knockout | `knockout` | 16 | Ground collapse; hold defeated pose |
| Getting grabbed | `grabbed` | 14 | Victim hold; state-driven |
| Thrown | `thrown` | 14 | Victim release/tumble |
| Thrown up | `thrown_up` | 14 | Vertical victim launch |
| Parry stun | `parry_stun` | 8 | Attacker surprise/recoil |
| Chase | `chase` | 16 | Approach; engine controls travel |
| Crash Grab | `crash` | 16 | Command-grab art; engine owns result |
| Throw | `throw` | 16 | Grip, release and recovery branches |
| Exchange | `exchange` | 16 | Defensive transition |
| Reflect | `reflect` | 16 | Projectile-deflection gesture |
| Surge | `surge` | 16 | Comeback activation pose |

Append every requested special, super, finisher, separate Aerial Attack, transformation, directional release and FX clip. Six specials plus two supers plus one finisher would make 56 main clips from this 47-clip fallback before those extras. Compute the actual total from the resolved catalog rather than advertising a universal 61- or 64-move pack.

`teleport`, `counter_parry`, `heavy_b` and other keys above reflect the current supplied brief convention. They are defaults, not proof of a particular backend's loader API. If a real catalog differs, return an explicit alias map and validate it against that loader.

## Return structure and packaging contract

| Relative path | Contents |
| --- | --- |
| `README.md` | Import instructions, required/accepted/failed counts, limitations |
| `character_lock.json` | Accepted identity, references, anatomy, asymmetry, export rules, version |
| `move_manifest.json` | Entire required clip list and per-item progress |
| `references/` | Authorized portable identity/style/pose inputs, or resolvable references with hashes |
| `sprites/{form}/{direction}/{clip}/` | Individual ordered 512×512 PNG cels |
| `metadata/{form}/{direction}/{clip}.json` | Pose count, root, phases, playback, loop, sockets, status |
| `fx/{form}/{effect_id}/` | Separate effect frames with their own origin and attachment metadata |
| `prompts/{form}/{direction}/{clip}.md` | Actual resolved prompts and reference roles |
| `previews/{form}/{direction}/` | Optional GIFs or videos and labeled contact sheets |
| `validation.json` | Per-file technical results, visual results, unresolved items |
| `handoff.json` | Exact resumable state and next action |

Export each clip as its own usable frame folder. If per-move ZIPs are requested, archive those folders separately. The final character ZIP contains the expanded folders for all accepted clips, so import does not require unpacking dozens of nested ZIPs.

Each clip metadata record should include the identity version/hash, canvas/root, frame paths, cel count, direction, loop/state transitions, tick mapping when known, FX dependencies, movement owner and validation results. Character-lock hashes, file hashes and actual file sizes are computed by backend code after files exist.

Automatic checks can verify PNG decoding, exact dimensions, alpha channel, nonempty art except declared vanish frames, border clearance, filename continuity, byte/pixel duplicates, hashes, dependency presence and archive integrity. Pose/identity/prop/scale continuity also needs visual review or a dedicated vision/pose-validation stage. A simple alpha bounding-box check cannot prove correct scale because poses legitimately change size and shape.

A failed clip is regenerated or marked for review. Do not silently substitute idle for required missing actions and label the pack complete. Optional engine fallbacks may be recorded as fallbacks rather than completed art.

## Backend execution recipe

1. Collect the six answers and combine them with the application's current engine catalog and art contract.
2. Create or load the neutral identity. Apply the configured acceptance step, then freeze its version, actual images, calibration and prop rules.
3. Resolve the full catalog, including every form, required action, direction, branch and effect. Record aliases and conflicts.
4. Plan one complete clip. Render its key poses, inspect identity and bounds, then fill the remaining unique cels using the same reference bundle.
5. Inspect every image and play the clip. Repair individual failures. Validate file structure and preserve the engine timing contract.
6. Save accepted files and progress after each clip. Repeat until the resolved catalog is accepted. Finally assemble and check the character ZIP.

A backend job key should include the character-lock version, clip-plan version, form, direction, frame index and generation settings. Reuse accepted work after a retry; do not regenerate the whole pack because one frame failed. A configurable default of two repair attempts per failing cel can move stubborn failures to `needs_review`; this retry budget is a new proposed implementation choice.

Store the full prompts and actual reference assets with the job. To hand it to another AI, send those assets plus `character_lock.json`, `move_manifest.json`, the active clip plan and `handoff.json`. Identifiers or chat history alone are not portable image references.

## Repair prompt

```text
Repair only {CHARACTER_ID}/{FORM_ID}/{DIRECTION_ID}/{CLIP_ID}/cel{INDEX}.

Inputs: original accepted identity, current rejected cel, exact target pose,
and available accepted previous/next cels.
Defect: {CONCRETE_OBSERVED_FAILURE}.
Required correction: {EXACT_CHANGE}.
Preserve: identity, costume, palette, anatomy, prop ownership, fixed camera,
calibrated physical scale, root registration and this cel's motion phase.
Do not solve the defect by zooming, shrinking, shifting the whole fighter,
inventing anatomy, substituting another move or duplicating a neighboring frame.
Return one corrected transparent image. The coordinator will validate it.
```

## Resume / handoff prompt

```text
Resume this sprite-production job using the attached character lock, identity
images, move manifest, active frame plan, accepted PNGs and handoff record.
Use the same identity version and export coordinate system.
First identify the accepted assets and the first unresolved required item.
Preserve accepted work. Continue from that item, one clip at a time.
If an image reference is unavailable, state exactly which reference is missing;
do not reconstruct its appearance from a filename or another fighter.
Return the next completed clip when tools allow, plus an updated progress record.
Call the pack complete only when its required catalog and files pass acceptance.
```

## Relationship to the attached 3D arena brief

The older `3d_arena_fighter_brief.md` requests skeletal 3D characters. The current SYNDICATE sprite briefs explicitly describe a 3D arena that displays camera-facing 2D fighters. This template follows those current sprite-production instructions. A 3D arena does not, by itself, make a PNG fighter a rigged 3D model.

For actual 3D characters, keep the same questionnaire, identity lock, catalog, handoff and acceptance concept, but replace the cel generator with a mesh/UV/material/rig pipeline. Animate the same accepted rig per action and export compatible skeletal animation, for example GLB/glTF or validated FBX. OBJ is not a skeletal-animation delivery format: Blender documents that it does not support armatures. Blender's glTF documentation lists skinning and animation support. [Blender OBJ documentation](https://docs.blender.org/manual/en/4.1/files/import_export/obj.html) · [Blender glTF documentation](https://docs.blender.org/manual/en/4.0/addons/import_export/scene_gltf2.html).

One right-facing sprite bank also does not provide all viewing angles of a 3D character. If the game needs multiple views, make direction sets an explicit catalog dimension and validate cross-view consistency. Strict anatomical handedness, asymmetric outfits and readable markings can require separately authored opposite-facing art; approve and test any runtime mirroring convention rather than assuming it preserves every identity detail.

## Source decisions used in this template

- Current top-level `ANIMATION_BIBLE.md`, `README.md` and `sprite_briefs/README_briefs.md`: shared root/height, art budgets, clip families, separate air reactions, jump phases, and art-versus-gameplay rules.
- Current `sprite_briefs/21_ill_mask.md`: anatomy, props, distinct actions and proposed timing; left-hand mic ownership is an explicit override from your earlier instruction.
- Current `sprite_briefs/07_commodious_spells.md`: transformations and engine-owned sprite-bank swaps. Borrowed Face keeps its supplied 15-second rule when used; generic generated characters do not inherit that power or timer.
- `Inkwraith_Sprite_Generation_Guide 2.md`: later continuation-specific counts, package IDs and per-clip registration. Its stated progress is source-reported, not a fresh audit of every PNG in the archive.
- ill Mask production guide and validation report: reference art is distinct from completed animation; per-clip generation, export and visual acceptance are separate stages.
- New proposed defaults: smoother fallback locomotion counts, 8-pixel border threshold, backend field/path conventions and repair retry budget. Replace them with the application's actual contract when one exists.
