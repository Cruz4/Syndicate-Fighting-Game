# SYNDICATE FIGHTING GAME: Design Bible v0.1

Working title: **Syndicate** (placeholder). Status: **2D vertical slice playable** (see `README.md`).

> **Update (2D pivot):** 3D character models (hand-built and AI-generated) were tried and rejected. The game is now
> **pure 2D** using the provided sprite packs on a procedural parallax stage with HDR bloom. Anything below that
> assumes 3D arenas or billboards inside 3D space is superseded: stages are layered 2D scenes, camera is 2D zoom/shake.
> Combat rules, roster, meter tiers, and online plans (rollback) are unchanged.
This document **supersedes `3d_arena_fighter_brief.md`** (Blender plan) wherever they conflict.
`updated-character_roster_blueprint.md` stays authoritative for characters, moves, stats, and combo routes.

---

## 0. Decisions already made

| Topic | Decision |
|---|---|
| Engine | **Godot 4.x** (Forward+ renderer). Not installed yet; install happens in M0. |
| Look | **2.5D**: your painted 512x512 cel sprites as lit billboards inside fully 3D arenas |
| Reference games | Used for **feel targets and structure only**. No copied code, models, textures, audio, or levels. Console executables are not decrypted or decompiled (see section 14). |
| Next step | Finish this bible, then start the vertical slice (M0 onward, section 13) |

### Open questions for you (answer before M3)
1. **What does "3v3" mean?** (a) **Team Brawl**: 3 fighters per side on the field at once, up to 6 players in one arena (Power Stone style). (b) **Tag Team**: each side owns 3 characters, 1 active at a time, tag/assist moves. This bible designs **both** (section 7). Pick which ships first.
2. **Camera on 3D movement vs side-view sprites.** Sprites only face left/right, so I propose the *Lane-Tolerant Hit* rule (section 5.3). Confirm you accept that tradeoff, or tell me you want 8-direction sprites later.
3. **Audio source.** Original/licensed only (CC0 libraries, generated, or recorded). Confirm.

---

## 1. Pillars (what every decision is judged against)

1. **Free-roam arena brawler.** Full 360-degree movement, climbable/interactive stages, items, transformations. (Power Stone 2 structure.)
2. **Hits that link and land.** Deterministic link combos, long hit-stop on impact, wall bounces, finishers. (Mortal Kombat feel.)
3. **Speed and spectacle.** Fast dashes, vanish-teleports, chase-combos, screen-filling supers. (Tenkaichi pace and flash.)
4. **Street-stage attitude.** Beat-reactive urban arenas, crowd, neon, music-driven moments. (Def Jam Icon vibe and look.)
5. **Online is a first-class citizen.** Rollback-capable deterministic sim from day one, never bolted on later.

---

## 2. Asset audit (what you have today)

**7 characters with sprites extracted** at `Characters\Extracted\`:

| # | Fighter | Pack state | Notes |
|---|---|---|---|
| 1 | Byte Brawler | Complete | 22 action groups, 170 character cels per its manifest, `character.json`, `combos.json`, `MANIFEST.json`, effects folder |
| 2 | Iron Bastion | Frames only | 162 PNGs in `IronBastion_162_Separate_PNG_Frames_ONLY\IronBastion_162_Separate_PNG_Frames_ONLY\`, **no JSON**; every clip is 6 cels except Bulletproof/Vanguard 12 and Gold Mine 18. Readme mentions GDevelop. |
| 3 | Sauce Boss | Complete-ish | `character.json` exists but lacks `cel_count`/`origin` keys; no `combos.json` |
| 4 | Nocturne | Complete | JSON complete, effects folder |
| 5 | Silent Verse | Complete | JSON present |
| 6 | Tidal Captain | Complete | JSON present |
| 18 | Commodious Spells | Complete | **Nested one folder deeper** (`CommodiousSpells_Complete_SpritePack\`); has `BorrowedFace_Gameplay_Contract.json` |

- **Mudjaw** is a partial zip (11 clips, 48 effects) and is **not extracted**.
- **Sprite format:** 512x512 RGBA, **right-facing**, fixed origin `[256, 430]`, content roughly 190x320 px inside the canvas. Painterly cel-shaded quality, so they need to be treated as hero art, not pixel art.
- Clip layout: 13 base clips (idle, walk, crouch, jump, dash, light, heavy, low/aerial, teleport, parry, light-hit, heavy-hit, KO) + 6 regular moves + 2 supers + 1 finisher = **22 groups**. Cel timing is stored as `cel_duration_ticks` at 60 Hz (good: animation already assumes 60 Hz).
- **Packs differ in structure** (folder names, JSON keys, nesting, Iron Bastion having no JSON). A **normalizing importer** is required (section 12).
- **Gaps in the roster:** 13 more fighters to create, 1 to extract. The game must therefore launch and scale **data-driven**: adding a character = adding a folder.
- **No 3D character models exist.** The old Blender brief asked for rigged FBX models; that path is dropped.
- **Missing sprite poses** the 3D-movement design needs: no `Run` distinct from `Walk` (use `Dash` loops), no `Grab/Throw` clips, no `Pickup/Throw item`, no `Air hit`, `Wall bounce`, `Getup`, `Transform` clips. See section 11 for the minimal asset-request list.

---

## 3. Visual direction and graphics target

**Goal:** "Up-to-date graphics" with a **Def Jam Icon** attitude: moody, saturated, high-contrast urban lighting, glossy reflective floors, volumetric light, crowds, big sound-reactive screens.

### 3.1 How 2D sprites look correct in a lit 3D scene
- Render each fighter as a **camera-facing quad** (`Sprite3D`-style, billboard around Y only). Flip horizontally based on which side the target is on.
- **Generated normal + depth maps** per frame (offline tool): derive from alpha edge distance plus luminance bevel so rim and key lights wrap the sprite. Store as sibling PNGs. Fallback if results look bad: unshaded sprite with a hand-tuned **rim-light shader** and **ambient-color matching** from the stage probe.
- **Contact shadows:** projected ellipse decal per fighter plus real shadow caster proxies (capsule meshes with `shadow_only` flag) so characters cast shadows onto walls and props.
- **Floor reflections:** screen-space reflections on glossy floors will reflect billboards, which is good enough for the style.
- **Silhouette discipline:** thin outline shader at sprite edges, color-keyed per team (red, blue, green...).

### 3.2 Environment/rendering features
- Forward+ with **SDFGI or baked lightmaps** (decide per stage by cost), **volumetric fog**, glow/bloom, SSR, SSAO, color grading LUT per stage, filmic tonemap.
- **Decals** for scorch, graffiti, blood-free impact scuffs, and cracks.
- **Hit and super fullscreen effects:** zoom punches, chromatic aberration pulse, radial blur, desaturation flash, speed lines (Tenkaichi flashiness).
- Target: **1080p/60 stable on RTX 3060 (your GPU)**, scalable to 4K. Budget: <=6 ms CPU sim+render prep, <=10 ms GPU at 1080p.

### 3.3 Palette/tone
Neon cyan / magenta / hot orange accents over dark concrete, wet asphalt, gold highlights. Matches your Fighter Select screen art (bold slanted frames, neon crowns, LED walls).

---

## 4. Camera and movement (Power Stone 2 structure)

### 4.1 Camera
- Dynamic **multi-target camera**: frames all living fighters plus important pickups, with min/max FOV, soft push-in during exchanges, and **cinematic cuts** for supers and finishers.
- **Default angle:** about 30 degrees pitch, behind-the-action, so the sprite billboards read clearly (not top-down; the old brief's isometric top-down hurts sprite readability).
- **Arena bounds** clamp the camera so geometry never clips.
- Optional **side-lock mode** in 1v1 (camera constrained to the line between fighters, more like a 2D fighter) for competitive play.

### 4.2 Locomotion (all at 60 Hz fixed tick)
- **Analog 360-degree walk/run**, **dash** (double-tap / button), **dash-cancel**, **jump + double-jump**, **air dash once per jump (forward or back: dash button, 66, or 44)**, **side-step / vanish-teleport** (maps to each fighter's teleport move), **crouch**.
- **Lock-on target** (default nearest enemy). Facing = toward target. Unlock allows free facing for brawl modes.
- **Climb and wall-run**: designated ledges and pillars let fighters vault or run up short walls (Power Stone's vertical play). Sprites reuse the Jump clip, with a small procedural lean.
- **Grab world items**: pick up, carry, throw (section 8).

---

## 5. Combat system (Mortal Kombat feel in a 3D arena)

### 5.1 Simulation rules
- **Fixed 60 Hz tick**, deterministic, integer or fixed-point math (rollback requirement). No Godot physics in the sim; Godot is the renderer.
- Inputs recorded per tick with a **buffer** (6f for specials, 4f for links, 2f for parry), plus **motion/charge detection** in the sim.
- Separate **gameplay frames** from **animation cels** exactly as the roster says: a cel can span many ticks. Hitboxes bind to the cel(s) that visibly connect.

### 5.2 Buttons
`Light (L)`, `Heavy (H)`, `Special (S)`, `Grab (G)`, `Block (B)`, `Dash/Vanish (D)`, `Jump`, `Item/Interact (I)`.
Special moves = direction + S. Supers = **S + H** (needs meter). Finisher = **L + H + S** (needs finisher meter and state). Matches roster notation: `5/2/4/6`, `66`, `44`, `j.`, `xx` cancel, `>` link, `~Nf` delay.

### 5.3 Hit detection in 3D with side-view sprites (core tradeoff)
- Hitboxes are **3D volumes** (box or capsule) authored in sprite space (x forward, y up) with an added **depth thickness** (lane tolerance, default +-0.6 m, per-move override).
- Attacks travel along the fighter's **facing axis toward their target**. Targets slightly off-axis still get hit inside the tolerance cone, giving "forgiving but dodgeable" 3D (sidestep to avoid, like Power Stone and Tenkaichi).
- **Soft auto-turn** during startup frames on lock-on (cap 25 degrees) so links stay reliable; no auto-turn during active/recovery (so sidestep punishes work).
- Hurtboxes: head/torso/legs stacked per cel (stored in a data file, not drawn into PNGs).

### 5.4 Hit properties (every move carries these)
`damage, chip_damage, hitstop_attacker, hitstop_defender, hitstun, blockstun, pushback, launch_vector, juggle_cost, wall_bounce, ground_bounce, knockdown_type, meter_gain_attacker, meter_gain_defender, hit_level (high/mid/low/unblockable/grab), cancel_into[], on_hit/on_block/on_whiff events, vfx_id, sfx_id, camera_shake_id`.

### 5.5 Combo rules (Mortal Kombat-style linking)
- **Links** (next normal must land after hitstop ends and before hitstun ends) and **special-cancels** (confirmed hit, buffer window) both supported; each roster route defines its own window numbers, e.g. `2L > 5L > 5H xx [Byte Kick]; link 4f; cancel <=7f`.
- **Damage scaling**: 100%, 90%, 80%, 70%, 60% (floor 40%) per hit; supers have lower scaling and a floor of 60%.
- **Juggle system:** each launch gives a juggle budget (default 3); each air hit spends `juggle_cost`; budget 0 = target is untouchable until grounded.
- **Wall bounce / ground bounce** extend combos once per combo.
- **Hit-stop:** light 6f, heavy 10f, special 12f, super hit 14f, finisher final hit 30f plus slow-mo. Both players freeze; camera/screen shake and VFX still animate.
- **Meter:** 3 super bars (1000 each) plus a separate **Finisher gauge** that fills over a round and by damage taken. **Break** (2 bars) escapes a combo once.
- Each route in the roster becomes a **data entry** with `verified_in_engine=false` until an automated test replays it (section 12.4) and flips the flag.

### 5.6 Defense and counters
- **Block:** hold B (hold back is not used because 360-degree movement); blocks high/mid, low needs crouch+B. Chip damage on specials.
- **Perfect Block (2f window):** feeds meter and opens a counter window.
- **Roster parry moves** (Console Parry, Identity Guard, Focus Guard, etc.) are implemented as **counter states** with their own `on_catch` effects.
- **Vanish-teleport (Tenkaichi flavor):** costs 1/2 bar or has a cooldown; evades one attack; enters the opponent's rear arc.
- **Throw tech** within 7f.

### 5.7 Speed and flash (Tenkaichi flavor)
- **Chase-dash:** after a launcher, hold D to dash to the airborne opponent and continue the combo.
- **Beam clash / super clash:** when two beam supers collide, a mash-vs-mash minigame decides push direction. Zoom camera and radial blur.
- **Transformations / Surge state (Power Stone flavor):** collecting 3 **Power Chips** triggers a timed **Surge** (about 12 s): +speed, +damage, glow shader, unique super available. Duration and cost are tuning variables.
- **Cinematic supers and finishers:** camera cuts, slow motion, sprite zoom, screen-space effects; each of the roster's 20 finishers is a separate cinematic script.

### 5.8 Character-specific systems called out by your roster
- **Commodious Spells, Borrowed Face:** implement exactly per `BorrowedFace_Gameplay_Contract.json` (900 ticks, retain HP/meter/position, switch animation bank and move data to the opponent's, visible countdown, finisher locked). Needs a **sprite bank swap that preserves root and ground line**.
- **Algorithm, If-Then Counter / Zero-Day Forecast:** needs input-history exposure in the sim.
- **Inkwraith, Wallfade / Blackbook Riot:** needs stage-surface markers (paintable points).
- Buff supers are explicit **status effects with duration** in the sim, not special cases.

---

## 6. Game modes

| Mode | Players | Notes |
|---|---|---|
| **Versus** | 1v1 local or online | Best-of-3 rounds; stage select |
| **Team Brawl (3v3)** | 3 vs 3 on the field, up to 6 humans or AI fill | Power Stone style chaos, shared pickups, friendly fire off |
| **Tag Team (3v3)** | 3 characters per side, 1 active | Tag cancel, assist call, shared health pool or separate (tuning flag) |
| **Free-for-all** | 3 to 4 players | Item-heavy |
| **Arcade / Story** | solo | AI ladder |
| **Training** | solo | Frame data display, hitbox overlay, input display, combo recorder, **combo verifier** |
| **Online ranked / casual / lobby / private room** | see section 9 | |

---

## 7. Team modes in detail
- **Team Brawl:** team colors, respawn tokens (team stock of 3, one per fighter), revive pickups, team supers (two or more teammates trigger a **Syndicate Combo** if both have a bar and are within range).
- **Tag Team:** active fighter fights, benched fighters regain partial health slowly. **Assist** = benched fighter does a short move (1 of 2 variants per fighter). Tag-in during combo possible (costs 1 bar).
- Camera for 6 fighters: group framing with importance weights (local player, nearest threat, active supers).
- Online cost (section 9): 6 players is the dimension that drives netcode choice.

---

## 8. Items, weapons, powerups

Spawn rules: weighted spawn tables per stage, spawn points visible in editor, cooldown per spawn, announcer cue plus beam of light before a rare spawn (Power Stone style).

**Powerups (consumable on pickup)**
- Health Pack (small/large), Meter Cell, Speed Boost (8 s), Damage Boost (8 s), Shield (absorbs 1 hit), Magnet, **Power Chip** (3 = Surge), Finisher Charge.

**Held weapons (pick up, swing, throw, break after N uses)**
- One-handed: pipe, bat, bottle, skateboard, mic stand, trash-can lid.
- Two-handed: sledgehammer, street sign, chain, speaker box.
- Ranged: spray can (blind), firecracker pack, boombox (sound wave).
- **Throwables:** crates, bottles, tires, scooters (car-fight props in big maps).
- Combos: a weapon changes a fighter's normal attacks (reach, damage, hitstop) via a **weapon moveset overlay** sharing the fighter's existing animations plus a prop sprite attached to a **hand socket** per cel (data file: `hand_socket.json`). This avoids needing new sprite art per weapon.

Rules: items obey the same fixed-tick sim, with deterministic IDs and spawn RNG seeded per match.

---

## 9. Online design (the high-risk part)

### 9.1 Principles
- **Deterministic sim** with integer/fixed-point math, no engine physics, fixed 60 Hz, all RNG seeded.
- **Rollback netcode** for Versus (1v1), with input delay of 1 to 3 frames, rollback up to 7 to 8 frames, per-player ping-based adjust.
- **Sim state is a plain struct snapshot** (cheap save/load) so rollback and replays are trivial.

### 9.2 Team Brawl (up to 6 humans) options
| Option | Pros | Cons |
|---|---|---|
| A. **P2P rollback** for all 6 | Same code as 1v1 | Mispredictions grow with players and weakest connection hurts everyone |
| B. **Dedicated or host authoritative server + client prediction + rollback of local player only** | Scales, cheat-resistant | Needs hosting, more code |
| **Recommendation** | Ship **A for 1v1 and 2v2**, build **B for 3v3 Team Brawl** | Revisit after M6 prototype |

### 9.3 Services (small custom backend)
- Matchmaking and lobbies, relay (TURN-style fallback because home NAT traversal fails often), room codes, ranked ladder, reconnect, desync detection (state hash exchanged each N frames), replay upload.
- Hosting decision is the user's cost/ops call; list on the roadmap, keep protocol host-agnostic.
- Godot gives ENet and WebRTC; **no ready rollback in core**, so I'd write a lean custom rollback layer for the deterministic sim (existing community addons will be evaluated first, not assumed).

### 9.4 Testing plan for online
Headless **N-instance simulation test** with simulated latency, jitter, packet loss; desync fuzzing; soak tests; replay determinism checks in CI before any real network testing.

---

## 10. Maps and levels (Def Jam Icon vibe)

### 10.1 Rules
- **Size:** 1v1 arenas ~**40 x 40 m** playable floor, 3v3 arenas ~**60 x 50 m**, with vertical layers (ledges, rooftops, stairs).
- **Bounds:** soft walls (props, fences, railings) plus a few **breakable wall zones** that change the arena (Icon's signature: stage reacts to you).
- **Beat-reactive:** each stage has a BPM and a per-stage track. Lights pulse, screens flash, the crowd reacts. **Heavy hits on a wall trigger a "bang" that spikes the stage**, adds meter, or opens a path. (Idea inspiration only.)
- **Hazards and interactives** per stage (electrified rail, falling crates, passing train, traffic lanes), all deterministic and rollback-safe (timers in sim state).
- **Readability:** floor tone contrasts with sprite palettes; no busy floor patterns under fighters.

### 10.2 Launch stages (original names, tied to your roster)
1. **Rooftop Block Party:** skyline, DJ rig, crowd edge, breakable speaker stacks
2. **Subway Yard Tag Wars** (Inkwraith's home): graffiti walls, moving train hazard
3. **Gold Vault Penthouse** (Gold Jackal): marble floors, glass walls that shatter
4. **Chop Shop Lot:** cars, hydraulic lifts, oil slicks
5. **Kitchen Alley** (Sauce Boss): steam vents, dumpsters, fire exits
6. **Neon Cathedral** (Nocturne): gothic arches, stained-glass lights
7. **Cargo Dock Night:** cranes, containers, water edge
8. **Rec Center Court:** gym floor, bleachers, scoreboard that reacts
9. **Swamp Shack Run** (Mudjaw): boardwalk, glowing mud
10. **Server Farm Rave** (Algorithm / Chrome Fang): cyan racks, floor panels
11. **Studio Control Room** (Ampstorm / Bass Riot): mixing desks, speaker walls
12. **Pier Midway:** neon carnival, bumper ride hazards

Each stage ships with: terrain mesh, collision data for the sim (simple boxes/ramps), item spawn table, camera bounds, BPM, music, ambience, and a set of 3 to 5 interactive objects.

### 10.3 Production plan for stages
- Stage **kit**: modular meshes and materials (concrete, metal, neon signage, crowd cards), assembled in Godot scenes. Start with 3 stages in the vertical slice (Rooftop, Subway Yard, Kitchen Alley), the rest after combat is locked.
- Geometry, textures, and audio come from **original or licensed sources** only.

---

## 11. Art/animation gaps and asset requests (for your generation workflow)

For each of the 20 characters, in this priority order, using the roster's **fixed canvas rule** (512x512, origin 256,430, no recentering):

1. **Run loop** (6-8 cels) distinct from Walk.
2. **Grab / throw** (startup, hold, throw) and **grabbed reaction**.
3. **Air hit / launch / tumble / ground bounce / wall bounce / getup / wake-up**.
4. **Pickup, carry-idle, throw** (items), plus **weapon swing** variants share existing normal clips with a prop socket.
5. **Transformation (Surge) activation** short clip, plus glow effect layer.
6. **Intro / taunt** clip (`intro`, 6 cels) plus mixable kit `taunt0` at round start. Victory pose still pending.
7. **Sidestep left/right** (can reuse Dash with mirrored motion if acceptable).
8. **Hurtbox/hitbox data**: I can derive initial boxes from alpha bounding boxes (already in each `MANIFEST.json`) and hand-tune per move.

Sound and music (your direction needed): hit impacts layered by weight (light/heavy/special/finisher), whooshes, vocal grunts per character, crowd, announcer, per-stage music loops and a menu track.

---

## 12. Technical architecture (Godot 4)

### 12.1 Repo layout (proposed)
```
syndicate/
  godot/                 # Godot project
    sim/                 # deterministic gameplay core (pure data + integer math)
    render/              # sprite billboards, VFX, camera, HUD
    net/                 # rollback, transport, lobby client
    data/
      characters/<id>/   # normalized: character.json, moves.json, hurtboxes.json, frames/, fx/
      stages/<id>/
      items/
    tools/
  tools/                 # Python: importer, normal-map generator, validators
  server/                # matchmaking/relay (language TBD)
  docs/
```

### 12.2 Importer (first tool built)
- Reads any of your 7 pack layouts (flat, nested, Iron-Bastion-style with no JSON) and emits the **normalized character folder**; validates canvas size, origin, cel counts vs `cel_duration_ticks`, missing clips, alpha bbox drift. Produces a **QA report per character**.
- Auto-generates **normal/depth maps** per frame and **sprite atlases** (or texture arrays) for fast GPU use.
- Combines the roster markdown with each pack's JSON to produce `moves.json` skeletons (with TODO frame data for the designer to tune).

### 12.3 Sim data model
Move = `{id, clip, startup, active[], recovery, hitboxes[per active cel], properties, cancels, meter}`. Everything referenced by integer IDs; no runtime string lookups in the sim loop.

### 12.4 Automated verification
- **Headless sim runner** (no rendering) replays input scripts.
- **Combo verifier:** feeds each of the 200 roster routes (10 per character) against standing, crouching, airborne, blocking, and recovering dummies; flips `verified_in_engine`; writes a **frame-data report** that surfaces routes that are not true combos (roster already says to label those pressure/reset).
- **Determinism test:** run the same inputs twice (and across two OS processes); hash must match.
- **Performance gate:** 6 fighters plus VFX at 60 fps on the target GPU.

### 12.5 Tooling
Godot MCP / editor automation if available, otherwise CLI (`godot --headless`, GDScript tests via GUT or a custom runner), Python for tools, `ffmpeg` for audio/video capture (already installed), `uv` for Python tooling (already installed).

---

## 13. Roadmap (vertical slices, each ends playable and tested)

| Milestone | Deliverable | Exit test |
|---|---|---|
| **M0 Foundation** | Install Godot, repo skeleton, importer v1 for 2 packs, sprite billboard on a gray floor | Both characters idle/walk in lit 3D scene |
| **M1 Movement** | 360 movement, jump, dash, camera, lock-on, one stage blockout | Run around with 2 fighters, camera stays framed |
| **M2 Combat core** | Hitboxes, hitstop, hitstun, damage, block, L/H chains, one regular move each, HUD | A full round can be won |
| **M3 Combo layer** | Links, cancels, juggle, scaling, wall bounce, meter, supers, 10 routes verified per fighter | Combo verifier passes on the 2 fighters |
| **M4 Roster to 7** | All 7 sprite fighters complete, parry/teleport/buff states, Borrowed Face | Every fighter passes verifier and determinism |
| **M5 Items & Surge** | Pickups, weapon overlays, Power Chip / Surge, 3 stages with interactives | Item-heavy FFA match runs |
| **M6 Online 1v1** | Rollback, lobby, relay, desync detection | Two PCs over real network, no desyncs in 100 matches |
| **M7 Team modes** | Team Brawl and Tag Team offline, AI teammates | 3v3 vs AI full match |
| **M8 Online teams** | Authoritative or P2P mode per section 9.2 | 6-client soak test |
| **M9 Presentation** | Finisher cinematics, VFX/SFX pass, menus, select screen, audio | Visual and audio review |
| **M10 Content scale** | Remaining fighters and stages as art arrives, ranked, replays, polish | Release candidate |

The first thing I'd build after you approve this: **M0 and M1 (Godot install, importer, lit billboard fighters, camera)**.

---

## 14. Reference-study protocol (what I will and will not do)

| Reference | What it is on disk | Plan |
|---|---|---|
| **Jump Force Mugen V14** | Plain-text `.cmd/.cns/.air` fighter data, 1,374 character folders, 565 stage files | **Study with normal file tools:** typical startup/active/recovery distributions, hitpause and hitstun values, cancel structures, stage sizes, combo systems. These are community fan files built on third-party assets; I read them for **numbers and structure only** and never copy characters, sprites, or sounds. |
| **Power Stone 2** (Dreamcast CUE/BIN) | Disc image | **Not analyzed.** Feel targets come from documented gameplay design (free movement, items, transformations, destructible stages). |
| **Def Jam Icon** (PS3, extracted `PS3_GAME`) | Encrypted console executable | **Not decrypted.** Used only as a vibe/pacing target (beat-reactive stages, crowd, wall-bang interactions) and for public-facing structure like file names. |
| **Tenkaichi 4 mod** (PS2 ISO) | Fan mod of a commercial game | **Not analyzed.** Pacing/flash targets from public gameplay knowledge. |
| **Mortal Kombat (USA)** | 10 GB disc image (platform not yet confirmed; likely protected) | **Not decrypted.** Link and juggle conventions from public gameplay knowledge. |
| **Def Jam: Fight for NY** | Disc folder | Not analyzed. |

- **REA's role:** it is installed and connected. It is the right tool for **your own** shipped builds later (for example inspecting the final game or verifying packaged output), and for any reference artifact that is legitimately unprotected. For consoles it has no disc-image workflow, and decrypting protected executables is off the table.
- **Legal posture:** everything shipped is original (code, names, stages, audio, VFX). The roster already replaces real-world names with fictional identities; I'll keep that rule for stages, items, and moves.

---

## 15. Risks

1. **2D sprites in a 3D free-roam world** is the biggest design/visual risk. Mitigations: lane tolerance (5.3), normal-map lighting (3.1), camera that favors sprite readability. Prototype in M0/M1 before committing.
2. **Online 3v3** (6 humans) is the biggest technical risk; deterministic sim from day one is the mitigation.
3. **Content volume:** 20 fighters x ~25 clips x ~7 cels; 13 fighters still need art. The game is data-driven so the code can finish before the art does.
4. **Combo data realism:** the 200 roster routes are *design targets*; many will need re-tuning once real frame data exists (roster states this).
5. **Scope:** this is a studio-scale game. The slice-based roadmap is designed so each milestone is playable and the project can ship at any slice boundary.
