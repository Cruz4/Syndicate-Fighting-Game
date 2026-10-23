# SYNDICATE — Custom Character Generator API Handoff

Version 1.0 · October 20, 2026

Purpose: turn the supervised sprite-production workflow used in this conversation into a repeatable, server-operated character factory connected to the existing game and Sprite Studio.

This is an implementation specification and example contract bundle. It is not an installed integration, a tested OpenAI client, or confirmation of the current Sprite Studio import API. No paid generation requests were made to prepare this handoff. The provided workspace contains sprite briefs, art and export scripts, but no game application or Sprite Studio importer source was found in the inspected project files.

## 1. What transfers from this conversation

Transfer the observable production method: instructions, approved images, action plans, export mathematics, rejection rules and correction procedure. A new API request does not automatically inherit this ChatGPT conversation, its files or its approvals. Persist a separate record for every character and explicitly supply the relevant context to each request.

The quality here comes from repeated reference use and review, followed by deterministic extraction and packaging. A prompt alone does not reproduce that system. Neither a model choice nor Structured Outputs guarantees correct anatomy or animation.

## 2. Player experience

1. Player selects Create Fighter, enters a name/concept, picks colors/material and chooses an approved fighting-style template. An optional upload is stored as an application-owned reference asset.
2. Server validates the request, ownership, account allowance, allowed template and generation budget. Return a job ID immediately; generation continues outside the game render loop.
3. Generate a neutral character design and a short idle preview. Let the player approve the appearance before committing to the complete animation library. Keep preview revision limits visible and configurable.
4. Freeze an identity revision and generate that character's crouch and airborne calibration references. These anchors belong to this new character, not to Inkwraith.
5. Produce the approved template's action clips one at a time or with small bounded concurrency after the references are locked. Show durable progress such as 18 of 54 clips approved, with elapsed time and repair status. Derive totals from the selected template.
6. Validate, repair and preview the pack in Sprite Studio. A character is playable only after the complete required set and its game bindings pass staging checks.
7. Publish an immutable asset version and attach it to the player's roster. Deliver separate numbered PNGs and a ZIP per action; the game may additionally build a texture atlas as a derived runtime optimization.

## 3. Responsibilities

| Component | Responsibility | Authority limit |
| --- | --- | --- |
| Game/client | Player choices, preview approval, job status, roster selection | Never contains the OpenAI secret key or sets entitlements |
| Backend API | Authentication, quotas, template selection, job creation | Validates every client value |
| Durable worker | State machine, model calls, bounded repairs, checkpoints | Controls ordering and spend, independent of model suggestions |
| OpenAI director/reviewer | Character descriptions, per-cel pose plans, image review and repair instructions | Cannot alter balance, debit credits or publish itself |
| Image generator | Character art and new solid action drawings | Receives frozen references and one clip contract at a time |
| Asset processor | Segmentation, registration, PNG validation, signatures, ZIPs | Does not synthesize poses or hide anatomical faults |
| Sprite Studio adapter | Staged import, key bindings, playback and runtime checks | Uses the actual existing importer; no assumed API shape |

Use the Responses API for planning, structured review and optional function calls. Your server executes the tools and checks their arguments. Use a supported GPT Image model for art generation or reference-based edits. A direct Images API worker wrapper is also suitable; the whole workflow does not need to fit inside one model call.

Current official documentation lists GPT Image 2.5 Sunburst and Flare with generation, editing and transparency support. Start a quality benchmark with the available quality-oriented model; compare accepted output, latency and total accepted-character cost before selecting a production configuration. Record the exact image and director model IDs with every artifact. This session's hidden image-tool configuration cannot establish which API model/settings will produce identical results.

## 4. Freeze the character contract

Store the following before full production: character ID and owner; approved identity image checksum; side-profile/near-far limb identity; anatomy template; palette, material and costume details; neutral proportions and height; standing/crouch/air calibration anchors; gameplay-template ID and revision; clip-registry revision; prompt and validator versions; player approval timestamp.

The current sprite-specific pack governs art: 512×512 RGBA PNG, right-facing side camera, virtual origin (256,430), neutral standing height 320 px. Neutral crown is therefore near y=110. The older attached Blender/3D-only brief conflicts with this current sprite workflow and must not replace it.

Do not hardcode Inkwraith's black/purple/ivory material or compact airborne silhouette onto other custom characters. Its 188 px crouch and 242 px compact-air guard are reference measurements for Inkwraith only. Preserve the 320 px neutral size and shared origin while deriving each new character's compressed-pose anchors at that same physical scale.

For an initial biped release, validate two connected arm/hand chains and two leg/foot chains. Additional anatomy requires a separate approved template, explicit limits and its own tests. Occlusion is allowed; a model's inability to see a far hand is not proof of an extra or missing limb.

## 5. Per-clip production loop

1. Resolve the clip from the approved registry. Read cel count, intended motion, loop/end state, ground/air constraints and protected gameplay bindings. Do not let free-form player text define them.
2. Build an ordered per-cel action plan. Each attack needs startup, readable contact and recovery. Jab, cross, hook, elbow, kicks, crouch and air attacks require distinct openings and silhouettes. Reactions have their own involuntary motion, not attack phases.
3. Send the locked identity image plus the applicable approved pose anchor. Include limb identity, anatomy, physical scale, camera/facing, materials, exact frame order and exclusions in every clip request. Supply previous accepted key poses for continuity when needed; do not chain indefinitely from only the last frame because that compounds drift.
4. Generate only this clip. An internal single-clip atlas is allowed when it improves pose consistency. It is an intermediate, not the deliverable. Inspect the actual output rather than trusting its nominal grid or requested dimensions.
5. Extract complete connected figures and their owned paint/cloth/effect fragments. A generated atlas can have uneven rows or content crossing a nominal cell boundary. If figures overlap, a limb is cut off, or separation is ambiguous, reject/regenerate the source instead of guessing or painting around it.
6. Register at one approved-reference scale and root per source group, then export separate 512×512 PNGs. Preserve all alpha edges and clear RGBA outside each figure's ownership mask. Do not trim, horizontally recenter, rotate or independently resize each pose.
7. Run deterministic file/contract checks, then visual frame review and temporal review on contact sheets, neighboring cels and playback. Identify specific failed cels and failure categories.
8. Retry only a failed cel or short interval using the identity, good neighbors and a precise defect description. Preserve accepted output and source-group registration. Reject a repair that fixes a hand but changes costume, size or motion. Recheck the neighboring transitions and opening signature after replacement.
9. Checkpoint an approved clip, create its ZIP and update job progress. Never call a failed pack complete. At the configured repair/spend limit, pause for staff review or fail cleanly and release the player's reserved creation credit.

Do not fabricate extra cels with crossfades, optical flow, ghost duplicates or copied-pose padding. Code may extract and uniformly register original generated art; it must not count an interpolated blend as a new solid drawing.

## 6. Registration logic to port

The existing export scripts contain useful mechanics but are clip-specific examples, not a generic production worker. They have hardcoded paths, source grids, counts, calibration indices and Inkwraith measurements. Generalize those inputs and add failure handling before using them for player-created fighters.

For a source group's approved control pose:

- Uniform scale `s = approved_reference_height / source_control_height`.
- Let `(u0,v0)` be the authored local root/baseline of the source cell and `(x0,y0)` its fixed destination anchor. Map `x = x0 + s*(u-u0)` and `y = y0 + s*(v-v0)`.
- Use `(x0,y0)=(256,430)` for the grounded reference. For an airborne reference use its approved fixed airborne baseline; preserve the virtual origin (256,430).
- Keep that scale/root for all cels in the group. Source-grid row offsets may be registered once per row/group when the generation layout requires it. Never snap every airborne sole to the same height.
- A crouch/coil must become shorter naturally. Validate head/torso/limb proportions and the control pose rather than requiring every silhouette bounding box to be 320 px tall.
- Keep engine-owned translation, gravity and gameplay state changes separate from local pose articulation.

Connected-component ownership plus nearest-anchor alpha propagation was useful for Inkwraith's detached ink fragments. Do not assume a fixed pixel-area cutoff or that the largest components are always bodies for a new fighter; large FX can violate those assumptions. Persist the extraction map and reject ambiguous ownership.

## 7. Acceptance gates

| Gate | Deterministic checks | Additional review |
| --- | --- | --- |
| Completeness | Exact required keys, counts, ordered filenames and registry/template revision | Correct action and terminal state |
| Image format | PNG decodes, 512×512 RGBA, alpha has clear background and visible opaque/semiopaque artwork | No baked checkerboard, fake background or excessive haze |
| Alignment | Constant canvas, stored root/scale and approved control calibration; no clipping at solid-alpha bounds | Stable physical proportions and grounded/airborne semantics |
| Uniqueness | Decoded-pixel hashes; count + first-three-cel signature per clip | Different pose structure; hashes alone cannot detect a cosmetically altered copied punch |
| Anatomy/identity | Reference/checksum continuity and allowed anatomy contract | Connected limbs, joint direction, hand/foot identity, costume and face consistency |
| Animation | Phase hold sums match protected ticks where supplied; loop/end flags | Limb trajectories, timing readability, adjacent transitions and loop wrap |
| Game import | Required clip bindings, asset checksums, unchanged combat-template checksum | Training-arena playback, hit/block/launch/KO/landing transitions |

Schema validation checks structure, not anatomy. Vision-model review is probabilistic and can miss faults. Calibrate it against a labeled accepted/rejected set, route uncertain results to staff, and measure failure rates before unattended release. A perfectly transparent, correctly sized image can still contain the wrong pose.

Use clip-specific padding and ground-clearance policies. A floor shadow is not an airborne foot; contained FX may approach the floor. Do not shrink the fighter to pass an arbitrary margin. Reject real clipping and review semantic ambiguity.

## 8. Gameplay and Sprite Studio import

Player choice selects a server-approved gameplay template. Art may express a frost fighter, paper fighter or ink fighter, but the server controls move effects, damage, reach, tick windows, cancels, invulnerability, physics, hitboxes and hurtboxes. The model may propose a theme; it cannot write an unbounded custom combat script.

The current brief says hurtboxes are authored later from PNG alpha. For a commercial custom-character system, do not treat all decorative alpha as combat collision or grant larger reach because an AI drew a long sleeve. Keep reviewed template boxes authoritative, or require a separate bounded box-authoring/review pass consistent with the existing engine.

Implement a small adapter around the actual Sprite Studio importer:

1. `inspect_import_contract()` resolves its real paths/API, required keys, manifest fields, packing/filter settings, and how timings map to cels.
2. `stage_character_pack(pack_id, template_revision)` imports to a new character/version namespace and returns a staging ID.
3. `validate_staged_character(staging_id)` binds every required clip, checks the manifest/hashes, preserves the combat template and runs the game smoke scenarios.
4. A server-controlled commit exposes only a validated immutable version. A publication retry must not create another character or debit another credit. Keep the previous live asset version available for rollback.

These are proposed application functions, not existing OpenAI or verified Sprite Studio endpoints. Generated ZIPs alone do not prove an in-game import works. Runtime atlases are derived from the individual PNGs and keep their full-frame origin metadata.

## 9. Proposed backend routes and state

| Proposed route | Purpose |
| --- | --- |
| `POST /api/character-jobs` | Validate request, reserve allowance and enqueue; require an application idempotency key |
| `GET /api/character-jobs/{jobId}` | Owned job progress, approved/required clip counts and next user action |
| `POST /api/character-jobs/{jobId}/approve-design` | Freeze one owned preview revision; reject stale revision approval |
| `POST /api/character-jobs/{jobId}/cancel` | Stop future work, settle in-flight calls and release eligible allowance |
| `GET /api/characters/{characterId}/versions/{version}` | Authorized immutable manifest and asset links |

Suggested states: queued, designing, awaiting_design_approval, locking_references, generating_clips, reviewing_clips, repairing, assembling, validating_import, ready, needs_review, failed, cancelled. Only trusted server transitions enter ready. Persist per-clip progress and failure history separately; a restarted worker resumes approved work.

Application persistence needs jobs, character revisions, reference assets, clip artifacts, model-call attempts/cost reservations, validation reports and an entitlement ledger. Store model responses/tool results needed for continuation as well as your own durable job state. A provider response/conversation ID does not replace the game's database or asset store.

Use worker leases, retry scheduling and idempotent task keys built from character revision, template revision, clip key, prompt version and attempt number. Persist request IDs and completed artifacts. A network timeout can leave provider outcome/cost uncertain; do not blindly replay an entire paid character job or promise exactly-once provider billing.

## 10. Free characters, paid characters and costs

Keep four separate concepts: free creation allowance, paid creation credits, roster slots and cosmetic redesigns. Define whether deleting a character frees a slot, restores no creation credit, or follows another explicit product rule. Store these server-side.

Reserve one creation entitlement when a job is admitted. Consume it once only after a valid playable version is committed. Technical failure releases the reservation. Automatic repairs stay inside the same job and do not charge additional player credits. A player choosing a new design after locking the old one is a separately defined redesign action, with the cost shown in the UI.

Configure preview attempts, maximum repair attempts, concurrent jobs/clips, per-character spend, account limits and a global daily/monthly budget. Reserve estimated provider spend before each call; settle actual usage afterward. Reaching a budget pauses/fails the job, not a validation bypass. Game purchase verification and paid-credit grants must be authoritative, idempotent server operations.

Your free-to-player creations still have API and infrastructure costs. Calculate `accepted-character cost = design + reference inputs + clip generation + review + repairs + processing/storage`. Output PNG count is not API request count when an internal atlas is used. Costs also depend on source size, model, quality and input images. Benchmark accepted packs and high-percentile retry costs before choosing how many free characters to include. No dollar estimate or full-character completion time is established by this handoff.

The Inkwraith example catalog has 54 clips and 796 planned cels. Ten locomotion counts are our upgraded production choices, not universal engine mandates. Other templates can have different requirements. A small visual prototype can validate the integration, but cannot be labeled a complete playable character while required actions are missing.

## 11. Rollout and what is needed to connect it

First run this in developer-only staging with one existing approved fighter and a small diagnostic set: idle, crouch, jab, opposite-shoulder cross, kick, air light hit, air heavy hit, air tumble and knockout. This catches scale, limb identity, attack uniqueness and grounded/airborne-state errors early. Then run the complete selected template and its game smoke checks. Expand to new character designs and paid players only after measuring acceptance and spend.

Port the extraction/registration logic, package the supplied prompts and contracts, add the durable worker/credits ledger, and connect the importer adapter. The remaining project inputs are the actual Sprite Studio/backend repository, its importer schema and the authoritative live fighter-template data. Keep current game features and production fighters intact while adding this isolated generator service.

## 12. Bundle contents and evidence

The companion ZIP includes strict example player-input and clip-plan schemas; production policy; director and visual-review prompts; a sample clip contract; the full Inkwraith example catalog; source provenance; current Animation Bible; two Inkwraith reference images for regression evaluation; the existing airborne exporter and its source prompts as reference code; and implementation instructions for a coding agent. Reference images in the example are not defaults for new player characters. The reference exporter is intentionally retained as an unchanged historical example: its hardcoded paths/source files are not a portable API integration.

Official API documentation checked October 20, 2026:

- [Image generation tool](https://developers.openai.com/api/docs/guides/tools-image-generation): reference-aware generation/editing and configurable output options.
- [Image generation guide](https://developers.openai.com/api/docs/guides/image-generation): current models, reference workflows, pricing inputs and consistency limitations.
- [Function calling](https://developers.openai.com/api/docs/guides/function-calling): your application executes tool requests and returns results.
- [Structured outputs](https://developers.openai.com/api/docs/guides/structured-outputs): structured model output; semantic mistakes remain possible.
- [Conversation state](https://developers.openai.com/api/docs/guides/conversation-state): context must be supplied or managed explicitly.
- [Pricing](https://developers.openai.com/api/docs/pricing): check actual current pricing rather than hardcoding a per-character estimate.

Game-specific evidence: current supplied ZIP's root README, Animation Bible, shared brief README and Inkwraith brief; the existing Inkwraith generation guide and `export_up_parry_pair.py`. This specification documents observable workflow rules and proposed engineering choices, not undisclosed internal model reasoning.
