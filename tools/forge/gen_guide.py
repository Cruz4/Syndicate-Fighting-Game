"""Per-fighter sprite generation guide.

Same job as Inkwraith_Sprite_Generation_Guide.md: lock identity from the player's
typed concept, copy ANIMATION_BIBLE + sprite-brief rules, write a unique action
for every engine clip, then keep updating status as clips are drawn.
"""
from __future__ import annotations

import json
import re
from pathlib import Path

import catalog
import fight_kit
import redraw_specs

GUIDE_JSON = "guide.json"
GUIDE_MD = "SPRITE_GENERATION_GUIDE.md"

INPUTS = {
    "idle": "—",
    "walk_forward": "6",
    "walk_backward": "4",
    "run": "66 hold",
    "crouch": "2",
    "jump": "8",
    "jump_forward": "9",
    "jump_backward": "7",
    "dash": "66",
    "charge": "hold 6",
    "teleport": "System",
    "counter_parry": "R3",
    "light_quick": "5L",
    "light_b": "5L2",
    "light_c": "5L3",
    "elbow": "5M",
    "heavy_b": "5K",
    "heavy_normal": "5H",
    "crouch_light": "2L",
    "low_sweep": "2K",
    "crouch_heavy": "2H",
    "uppercut": "2M / Down+Y",
    "air_l": "j.L",
    "air_m": "j.M",
    "air_h": "j.H",
    "air_k": "j.K",
    "stand_block": "Hold back",
    "crouch_block": "Down + back",
    "light_hit_reaction": "—",
    "heavy_hit_reaction": "—",
    "knockout": "—",
    "chase": "System",
    "crash": "System",
    "exchange": "System",
    "reflect": "System",
    "surge": "System",
    "throw": "L+K / X+A",
    "grabbed": "victim",
    "thrown": "victim",
    "thrown_up": "victim",
    "air_parry": "Parry in air",
    "parry_stun": "parried",
    "select": "select screen",
    "intro": "round start",
}

# Unique button families from ANIMATION_BIBLE / sprite briefs. Never collapse these
# into the same punch. Concept flavor is appended, not used as a replacement.
FAMILIES = {
    "idle": "Guarded standing loop. Small living motion from this body's own idle language. Feet planted. Seamless loop.",
    "walk_forward": "In-place forward walk, facing right. Clear contact, compression, passing, lift. Not a slide.",
    "walk_backward": "Guarded retreat while still facing right. Distinct backward footwork. Not a mirrored walk.",
    "run": "Faster in-place run. Real stride, not a sped-up walk.",
    "crouch": "Compact crouch. Feet on the ground. Body shorter than standing. Head readable.",
    "jump": redraw_specs.EXTRA_ACTIONS["jump"],
    "jump_forward": redraw_specs.JUMP_ARC["jump_forward"],
    "jump_backward": redraw_specs.JUMP_ARC["jump_backward"],
    "dash": "Forward burst, brake, recover. Distinct from run and from the named dash special.",
    "charge": "Forward pressure lean. Build and hold tension. Not a dash.",
    "teleport": "Generic vanish and re-form at the fixed root. One body per cel. Different from the named teleport special.",
    "counter_parry": "Generic brace and release. Different from the named counter special.",
    "light_quick": "Short straight jab. Compact near-side extension. First three cels unique — not a hook, not a kick, not the cross.",
    "light_b": "Rear-hand straight punch, the boxing cross. Opposite shoulder, opposite fist. Not a crucifix, plus sign, or anything held up. Opening must not match the jab.",
    "light_c": "Wide hook ender. Curved swing bigger than 5L/5L2. Not another jab.",
    "elbow": "Close rising elbow. Bent-arm in-fighting silhouette. Not a punch-chain copy.",
    "heavy_b": "Hip-driven standing kick. The LEG strikes. Never a punch.",
    "heavy_normal": "Committed heavy blow with a large wind-up and full follow-through. Not a bigger jab.",
    "crouch_light": "Low straight from crouch toward the opponent's legs. Fighter stays crouched.",
    "low_sweep": "Grounded sweep along the floor line. Clear trip reach. Not a punch.",
    "crouch_heavy": "Low rising heavy from crouch. Launcher silhouette. Stays crouched. Not a sweep.",
    "uppercut": "Unique rising uppercut. Dip, rise, hang at the top so a jump-cancel reads. Not crouch heavy.",
    "air_l": "Compact airborne jab. Feet off the floor. Distinct from the other three air attacks.",
    "air_m": "Airborne rear-hand straight punch. Stronger torso rotation. Not a held cross. Distinct from j.L and j.H.",
    "air_h": "Biggest airborne heavy swing with committed follow-through. Distinct from j.M.",
    "air_k": "Airborne hip-and-leg kick. Readable leg extension. Never a punch.",
    "stand_block": "High guard loop, slight lean back. Living loop, not a freeze of idle.",
    "crouch_block": "Compact low guard from crouch. Own drawings — do not reuse stand-block frames.",
    "light_hit_reaction": "Grounded small flinch. Head snaps, catch balance, guarded recovery. Drawn hit, not a spun idle.",
    "heavy_hit_reaction": "Grounded strong stagger. Body folds, weight back, catch balance. Not knockout.",
    "knockout": "Grounded fall and settle. Stays down. No getup. Not an air pose.",
    "chase": "Homing approach dash after a launcher. Distinct from normal dash.",
    "crash": "Committed reaching grab lunge. No opponent body.",
    "exchange": "Guard-cancel vanish and re-form. No second solid body.",
    "reflect": "Distinct projectile-turning gesture. Contained effect. No opponent.",
    "surge": "Comeback power-up stance. Controlled pulse of this fighter's materials.",
    "throw": "Close grab and toss. Stick aims the throw. No opponent body in the art.",
    "grabbed": "Victim hold. Lifted, caught. No opponent body.",
    "thrown": "Victim tumble after a toss. Drawn crumpled poses. The game will not rotate this sprite.",
    "thrown_up": "Straight-up launch. Feet off the floor. Drawn launch poses, not a spun still.",
    "air_parry": "Airborne parry brace. Feet off the floor. No opponent.",
    "air_hit_light": "Small involuntary airborne pop. Loose arms, folding legs. Not a stand-flinch. Not knockout.",
    "air_hit_heavy": "Launched crumple. Body folds through the hips. Never a stiff board the engine spins.",
    "air_tumble": "Looping ragdoll fall. Each cel a new crumpled pose. Limbs flop out of phase. Not knockout.",
    "parry_stun": "Hands-open surprise. Short. Not a dizzy swirl.",
    "select": "Character-select showcase loop. Same fighter, slightly more posed than idle. Loops cleanly.",
    "intro": "Round-start pose and taunt. Signature gesture, then settle toward guard. Feet planted.",
}

KIND_ACTION = {
    "strike": "Named strike special. Unique weapon or body smash using this fighter's signature prop. Wind-up, full extension, recovery. Not a copy of 5H.",
    "dash": "Named traveling dash special. Low unique travel. Not run, not chase, not the system dash.",
    "divekick": "Named leaping overhead. Rise, then descending strike. Distinct from j.K.",
    "rising": "Named rising special. Dragon-punch silhouette. Distinct from the 2M uppercut.",
    "teleport": "Named vanish. Flatten or dissolve and re-form at the same root. One body per cel. Distinct from generic teleport.",
    "parry": "Named counter. Brief defensive stance then a unique blast-away. No opponent. Distinct from system parry.",
    "projectile": "Named projectile. Fighter stays planted; a contained effect leaves the body. No opponent, no scenery.",
    "grab": "Named command grab. Committed reaching slam pose. No opponent body.",
}

KIND_NAME = {
    "strike": "{prop} Smash",
    "dash": "{prop} Rush",
    "divekick": "{prop} Drop",
    "rising": "{prop} Rise",
    "teleport": "{prop} Fade",
    "parry": "{prop} Guard",
    "projectile": "{prop} Volley",
    "grab": "{prop} Snatch",
}

KIND_PROP_PREF = {
    "strike": ("revolver", "pistol", "gun", "sword", "hammer", "axe", "scythe"),
    "dash": ("jetpack", "jet pack", "cape", "wings", "skateboard"),
    "divekick": ("jetpack", "jet pack", "tail", "wings"),
    "rising": ("jetpack", "jet pack", "wings", "staff"),
    "teleport": ("cape", "cloak", "mask", "jetpack"),
    "parry": ("revolver", "shield", "tail", "cane"),
    "projectile": ("revolver", "pistol", "gun", "bow", "staff"),
    "grab": ("tail", "whip", "chainsaw", "jetpack"),
}

PROP_WORDS = (
    "jetpack", "revolver", "pistol", "gun", "rifle", "sword", "katana", "staff", "spear",
    "hammer", "axe", "scythe", "shield", "bow", "cape", "cloak", "mask", "wings", "tail",
    "boombox", "mic", "microphone", "guitar", "skateboard", "chainsaw", "whip", "cane",
    "umbrella", "book", "scroll", "briefcase", "backpack", "jet pack", "revolver",
)

RULES = [
    "Final cels are 512×512 PNG with real transparent alpha. Background pixels must be alpha 0 — no painted black/gray/white/navy studio, no oval cyclorama, no checkerboard, no floor, no drop shadow. Feet origin (256, 430). Standing height locks to 320 px idle crown. The game scales the cel — a bigger generation canvas does not make the fighter taller.",
    "Cels are unique drawings. Ticks (startup / active / recovery) come from the live template JSON. More drawings do not slow a move. Fewer drawings do not make it safer.",
    "This is sprite N of M of THIS clip. Cel N must progress from cel N-1. Do not redraw the last picture. Do not start a different move. Every extra frame is a new solid pose.",
    "Always face RIGHT, including backward walk and backflip.",
    "One clip per generation. One body per cel. No opponent, floor, HUD, text, watermark, or scenery.",
    "Every attack and both blocks need a unique first-three-cel silhouette. A fade or reused punch is not a new move.",
    "Startup, then readable contact, then recovery. Loops wrap. Knockout stays down.",
    "The game never rotates a sprite. Hits, launches, tumbles, and flips are drawn poses.",
    "Keep named species, costume, and props from the player's concept on every cel. Do not swap in a generic human or another roster fighter.",
]


def folder_of(jobs_root: Path, job_id: str) -> Path:
    return Path(jobs_root) / job_id


def path_json(folder: Path) -> Path:
    return folder / GUIDE_JSON


def path_md(folder: Path) -> Path:
    return folder / GUIDE_MD


def load(folder: Path) -> dict:
    p = path_json(folder)
    if not p.is_file():
        return {}
    try:
        data = json.loads(p.read_text(encoding="utf-8"))
    except (json.JSONDecodeError, OSError):
        return {}
    return data if isinstance(data, dict) else {}


def _has_word(hay: str, needle: str) -> bool:
    """Whole word only. 'cat' must not match 'intricate'; 'bow' must not match 'elbow'."""
    return re.search(r"(?<![a-z])%s(?![a-z])" % re.escape(needle), hay) is not None


def hooks_from(concept: str, fight: str = "", name: str = "") -> dict:
    kit = fight_kit.infer(concept, name, fight)
    text = str(concept or "").strip()
    low = text.lower()
    props = list(kit.get("props") or [])
    for word in PROP_WORDS:
        if _has_word(low, word) and word not in props:
            props.append(word)
    species = ""
    m = re.search(r"\bas an?\s+([a-z]+)", low)
    if m:
        species = m.group(1).strip()
    if not species:
        for bit in ("zombie", "vampire", "robot", "demon", "angel", "ghost", "dog", "cat", "wolf"):
            if _has_word(low, bit):
                species = bit
                break
    return {
        "props": props,
        "species": species,
        "raw": text,
        "element": kit.get("element") or "",
        "body": kit.get("body") or "",
        "kit": kit,
    }


def _title_prop(word: str) -> str:
    return str(word or "Signature").replace("jet pack", "jetpack").replace("-", " ").title()


def _pick_prop(kind: str, hooks: dict, claimed: set[str]) -> str:
    props = [str(p).lower() for p in (hooks.get("props") or [])]
    for pref in KIND_PROP_PREF.get(kind, ()):
        if pref in props and pref not in claimed:
            claimed.add(pref)
            return pref
    for p in props:
        if p not in claimed:
            claimed.add(p)
            return p
    if hooks.get("species") and str(hooks["species"]) not in claimed:
        claimed.add(str(hooks["species"]))
        return str(hooks["species"])
    return props[0] if props else "signature"


def _special_name(kind: str, tier: str, hooks: dict, used: set[str], claimed: set[str]) -> str:
    prop = _title_prop(_pick_prop(kind, hooks, claimed))
    if str(tier) == "finisher":
        name = "Last %s" % _title_prop(str(hooks.get("species") or prop))
    elif str(tier) == "super" and kind == "strike":
        name = "%s Ruin" % prop
    else:
        name = KIND_NAME.get(kind, "{prop} Special").format(prop=prop)
    base = name
    n = 2
    while name.lower() in used:
        name = "%s %d" % (base, n)
        n += 1
    used.add(name.lower())
    return name[:48]


def _timing_label(template: dict, key: str) -> str:
    t = redraw_specs.timing_for(template, key)
    if not t:
        if key in {"idle", "walk_forward", "walk_backward", "run", "stand_block", "crouch_block", "select", "air_tumble", "charge"}:
            return "Loop"
        return "—"
    su, ac, total = t
    rc = max(0, total - su - ac)
    return "%d / %d / %d" % (su, ac, rc)


def _action_for(key: str, template: dict, job: dict, hooks: dict, names: dict, kit: dict | None = None) -> str:
    family = FAMILIES.get(key, catalog.ACTIONS.get(key, key.replace("_", " ")))
    kit = kit or hooks.get("kit") or {}
    told = fight_kit.story(kit, key) if kit else ""
    bits = [told or family]
    for s in catalog.kept_specials(template):
        if s.get("clip") != key:
            continue
        shown = names.get(key) or fight_kit.label(kit, key, s.get("name") or key)
        bits = [
            "%s (%s). %s" % (shown, s.get("command") or "special", told or KIND_ACTION.get(str(s.get("kind") or "strike"), KIND_ACTION["strike"])),
            "Keep this silhouette unique from every normal and from the other specials.",
        ]
        break
    bits.append(
        "Button family lock (do not replace the silhouette): %s" % family
    )
    return " ".join(bits)


def build(job: dict, template: dict, queue: list[str] | None = None, previous: dict | None = None) -> dict:
    hooks = hooks_from(
        str(job.get("concept") or ""),
        str(job.get("fight") or ""),
        str(job.get("display_name") or ""),
    )
    stored = job.get("fight_kit")
    if isinstance(stored, dict) and stored.get("clips"):
        kit = fight_kit.bind_specials(dict(stored), catalog.kept_specials(template))
    else:
        kit = fight_kit.bind_specials(
            fight_kit.infer(
                str(job.get("concept") or ""),
                str(job.get("display_name") or ""),
                str(job.get("fight") or ""),
            ),
            catalog.kept_specials(template),
        )
    hooks["kit"] = kit
    order = list(queue or job.get("queue") or [])
    if not order:
        _play, order = catalog.build_queue(template)
    names: dict[str, str] = {}
    used: set[str] = set()
    claimed: set[str] = set()
    for s in catalog.kept_specials(template):
        clip = str(s.get("clip") or "")
        if not clip:
            continue
        labeled = fight_kit.label(kit, clip)
        if labeled and labeled.lower() != clip.replace("_", " "):
            names[clip] = labeled
            used.add(labeled.lower())
            continue
        names[clip] = _special_name(
            str(s.get("kind") or "strike"),
            str(s.get("tier") or "regular"),
            hooks,
            used,
            claimed,
        )
    prev_clips = ((previous or {}).get("clips") or {}) if previous else {}
    clips = {}
    for key in order:
        old = prev_clips.get(key) if isinstance(prev_clips.get(key), dict) else {}
        cels = catalog.cel_count(template, key)
        clips[key] = {
            "clip": key,
            "input": INPUTS.get(key) or (next((str(s.get("command") or "") for s in catalog.kept_specials(template) if s.get("clip") == key), "—")),
            "cels": cels,
            "timing": _timing_label(template, key),
            "name": names.get(key) or key.replace("_", " "),
            "action": _action_for(key, template, job, hooks, names, kit),
            "status": str(old.get("status") or "pending"),
            "note": str(old.get("note") or ""),
        }
    concept = str(job.get("concept") or "").strip()
    spoken = str(job.get("art_spoken") or "").strip()
    lock = [
        "Identity: %s — %s" % (job.get("display_name") or "Fighter", concept),
    ]
    if spoken and spoken != concept:
        lock.append("Draw lock: %s" % spoken)
    try:
        import concept_expand

        lock.append(concept_expand.forbid(concept))
    except Exception:
        pass
    lock += [
        "Class: %s. Stats STR %s / SPD %s / DEF %s / TECH %s."
        % (
            job.get("play_class") or "—",
            (job.get("stats") or {}).get("STR", "-"),
            (job.get("stats") or {}).get("SPD", "-"),
            (job.get("stats") or {}).get("DEF", "-"),
            (job.get("stats") or {}).get("TECH", "-"),
        ),
        "Style: premium crisp cel-shaded anime game art. Side view. Face RIGHT.",
        "Reference: once identity.png is approved, reuse that exact image for every later clip. Do not borrow another fighter.",
    ]
    for line in fight_kit.summary_lines(kit):
        if line:
            lock.append(line)
    if hooks.get("props"):
        lock.append("Named props that must stay visible: %s." % ", ".join(hooks["props"]))
    if hooks.get("species"):
        lock.append("Species lock: %s. Do not substitute a generic human." % hooks["species"])
    if kit.get("element"):
        lock.append("Element lock: %s. Show it on the striking limb of the attacks that use it." % kit["element"])
    notes = list((previous or {}).get("notes") or [])
    guide = {
        "version": 1,
        "display_name": job.get("display_name") or "",
        "concept": str(job.get("concept") or "").strip(),
        "play_class": job.get("play_class") or "",
        "template_id": job.get("template_id") or "",
        "lock": lock,
        "rules": list(RULES),
        "hooks": hooks,
        "kit": kit,
        "names": names,
        "order": order,
        "clips": clips,
        "notes": notes[-24:],
        "bible": "ANIMATION_BIBLE.md + sprite brief families + player's concept fields",
    }
    return guide


def render_md(guide: dict) -> str:
    clips = guide.get("clips") or {}
    order = list(guide.get("order") or clips.keys())
    total_cels = sum(int((clips.get(k) or {}).get("cels") or 0) for k in order)
    accepted = sum(1 for k in order if str((clips.get(k) or {}).get("status") or "") == "accepted")
    lines = [
        "# %s — Sprite Generation Guide" % (guide.get("display_name") or "Fighter"),
        "",
        "Version: 1.0",
        "Scope: **%d main animation clips · %d planned unique cels · one clip per generation.**"
        % (len(order), total_cels),
        "Status: %d / %d clips accepted. This file is the factory's follow-along. It updates as each clip is drawn."
        % (accepted, len(order)),
        "",
        "Source: player's Create Fighter fields, `%s`, `ANIMATION_BIBLE.md`, and the shared sprite-brief families. "
        "Combat numbers stay on the live template. Art follows this guide."
        % (guide.get("template_id") or "template"),
        "",
        "## Character and size lock",
        "",
    ]
    for row in guide.get("lock") or []:
        lines.append("- %s" % row)
    lines += [
        "- **Final cel target:** 512 × 512 PNG, origin (256, 430), idle height 320 px. Generation sheet size is only an intermediate; the fighter is not smaller in Versus because a sheet was 768 or 1024.",
        "- Never auto-fit, trim, rescale, or recenter cels independently.",
        "",
        "## Rules applied to every clip",
        "",
    ]
    for row in guide.get("rules") or []:
        lines.append("- %s" % row)
    lines += [
        "",
        "## Numbered generation queue",
        "",
        "Cels are unique drawings, not gameplay ticks. An 8-cel light and a 24-cel super have different drawing counts because the actions differ.",
        "",
        "| # | Engine clip | Input | Cels | Gameplay timing | Action / silhouette | Status |",
        "| --- | --- | --- | ---: | --- | --- | --- |",
    ]
    for i, key in enumerate(order, 1):
        row = clips.get(key) or {}
        action = str(row.get("action") or "").replace("|", "/")
        if len(action) > 160:
            action = action[:157] + "..."
        lines.append(
            "| %02d | `%s` | %s | %s | %s | %s | %s |"
            % (
                i,
                key,
                row.get("input") or "—",
                row.get("cels") or "—",
                row.get("timing") or "—",
                action,
                row.get("status") or "pending",
            )
        )
    lines += [
        "",
        "## How each clip is built",
        "",
        "1. Announce the next queue number, clip name, and cel target (sprite N of M of this clip).",
        "2. Use the approved identity image as the character lock.",
        "3. Generate only that clip, using the planned number of distinct ordered poses.",
        "4. Each later cel must progress from the previous cel of this clip. Show the last pose (or attach it) and change the body. Do not redraw the same picture.",
        "5. For attacks, show anticipation, readable contact, then recovery. First three cels must be unique vs every other attack.",
        "6. Background is real transparent alpha. No studio, floor, oval, checkerboard, or drop shadow.",
        "7. Review count, silhouette, identity, scale, and alpha. Mark complete only after acceptance.",
        "8. Write what was learned into Observed, then continue.",
        "",
        "## Observed (updated from generated art)",
        "",
    ]
    notes = list(guide.get("notes") or [])
    if notes:
        for n in notes[-16:]:
            lines.append("- %s" % n)
    else:
        lines.append("- Nothing observed yet. The first accepted clip becomes the appearance and scale reference for the rest.")
    lines.append("")
    return "\n".join(lines)


def save(folder: Path, guide: dict) -> dict:
    folder.mkdir(parents=True, exist_ok=True)
    path_json(folder).write_text(json.dumps(guide, indent=2), encoding="utf-8")
    path_md(folder).write_text(render_md(guide), encoding="utf-8")
    return guide


def ensure(folder: Path, job: dict, template: dict, queue: list[str] | None = None, rebuild: bool = False) -> dict:
    prev = load(folder)
    concept = str(job.get("concept") or "").strip()
    if prev and not rebuild and str(prev.get("concept") or "").strip() == concept and prev.get("clips") and prev.get("kit"):
        order = list(queue or job.get("queue") or prev.get("order") or [])
        if order and list(prev.get("order") or []) != order:
            prev = build(job, template, order, previous=prev)
            return save(folder, prev)
        return prev
    try:
        import clip_plan

        clip_plan.drop_all(folder)
    except Exception:
        pass
    guide = build(job, template, queue, previous=prev)
    return save(folder, guide)


def mark(folder: Path, key: str, status: str, note: str = "") -> dict:
    guide = load(folder)
    if not guide:
        return {}
    clips = dict(guide.get("clips") or {})
    row = dict(clips.get(key) or {"clip": key})
    row["status"] = status
    if note:
        row["note"] = note[:240]
        notes = list(guide.get("notes") or [])
        notes.append("%s — %s: %s" % (key, status, note[:180]))
        guide["notes"] = notes[-24:]
    clips[key] = row
    guide["clips"] = clips
    return save(folder, guide)


def patch_clip(folder: Path, key: str, **fields) -> dict:
    """Write fields onto one clip in the guide (action, spoken prompt, player edit)."""
    guide = load(folder)
    if not guide:
        return {}
    clips = dict(guide.get("clips") or {})
    row = dict(clips.get(key) or {"clip": key})
    for name, value in fields.items():
        if value is None:
            continue
        row[name] = value
    clips[key] = row
    guide["clips"] = clips
    return save(folder, guide)


def clip_row(guide: dict, key: str) -> dict:
    return dict((guide.get("clips") or {}).get(key) or {})


def clip_action(guide: dict, key: str) -> str:
    row = clip_row(guide, key)
    return str(row.get("action") or "")


def why_redraw(key: str, action: str = "") -> str:
    """What the last pictures got wrong, stated so the next draw can correct it.

    The player hit redraw instead of writing an essay. The move itself says why:
    a 'cross' that came out as an object, a loop whose body changed size, a pink rim.
    """
    parts = []
    if key in ("light_b", "air_m"):
        parts.append(
            "The redraw is because the last pictures treated cross as an object. "
            "This is a boxing cross punch: the rear fist drives straight from the opposite shoulder. "
            "Do not draw a crucifix, a plus sign, an X, or anything pulled out and held up. Fists only."
        )
    if key in ("idle", "select", "walk_forward", "walk_backward", "run", "stand_block", "crouch", "crouch_block"):
        parts.append(
            "The redraw is because the body changed size inside this same move. "
            "Every cel is one height. Breathing and weight shift do not zoom the character."
        )
    parts.append(
        "The redraw is also because a pink rim was left on the outline and under the feet. "
        "Ink is the character's own dark line. Magenta is only the flat background, never a halo."
    )
    if action and "cross" in action.lower() and key not in ("light_b", "air_m"):
        parts.append("Where the write-up says cross, it means the rear-fist punch, not an object.")
    return " ".join(parts)


def silhouette(guide: dict, key: str) -> str:
    """Queue action without the long identity dump. Identity already lives in lock."""
    row = clip_row(guide, key)
    action = str(row.get("action") or "").strip()
    if row.get("edited") and action:
        return action
    action = re.sub(r"\s*This fighter is\s+.*$", "", action, flags=re.S).strip()
    return action or FAMILIES.get(key) or catalog.ACTIONS.get(key, key.replace("_", " "))


def clip_header(guide: dict, key: str) -> str:
    row = clip_row(guide, key)
    order = list(guide.get("order") or [])
    n = order.index(key) + 1 if key in order else 0
    return (
        "Clip %02d: `%s` (%s). Cels %s. Timing %s. Name: %s."
        % (
            n,
            key,
            row.get("input") or "—",
            row.get("cels") or "—",
            row.get("timing") or "—",
            row.get("name") or key.replace("_", " "),
        )
    )


def spoken_plan(guide: dict, key: str, plan: dict) -> str:
    frames = list(plan.get("frames") or [])
    lines = [
        clip_header(guide, key),
        "Action / silhouette: %s" % silhouette(guide, key),
        "Sequential: cel N of %d of this clip. Each cel is a NEW solid pose that progresses from the last." % max(1, len(frames)),
        "",
        "Plan (one new pose per cel):",
    ]
    for fr in frames:
        lines.append("%s. %s" % (fr.get("index"), fr.get("visual_beat") or ""))
        nxt = str(fr.get("must_change") or "").strip()
        if nxt:
            lines.append("    progress: %s" % nxt)
    return "\n".join(lines)


def _one_clause(text: str) -> str:
    """One pose, not a blend. '67% from A toward B' is how the edit copies A."""
    raw = " ".join(str(text or "").split())
    for pat in (
        r"Mostly \((.+?)\), still leaving",
        r"starting toward \((.+?)\)\.?$",
        r"becoming \((.+?)\)\.?$",
    ):
        hit = re.search(pat, raw)
        if hit:
            raw = hit.group(1).strip()
            break
    raw = re.sub(r"^(Leaving|Halfway: was) \(.+\)$", "", raw)
    raw = re.sub(
        r"\s*(Early in this phase|Middle of this phase|End of this phase):.*$",
        "",
        raw,
    )
    raw = re.sub(r"^Cel \d+ of \d+ of this [^.]+\.\s*", "", raw)
    raw = re.sub(r"\s*[—-]\s*step \d+ of \d+ through this phase \(\d+%\).*$", "", raw)
    raw = re.sub(r"^In-between pose \([^)]*\)\.\s*From \(.*$", "", raw)
    return raw.strip().rstrip(".")


def studio_line(cfg: dict | None = None) -> str:
    import concept_expand

    return concept_expand.studio_ask(cfg)


def fal_cel_prompt(
    guide: dict,
    key: str,
    frame: dict,
    index: int,
    count: int,
    repair: str = "",
    cfg: dict | None = None,
) -> str:
    """Single-reference edit. FLUX.2 changes a pose when the prompt says what changed and what stayed."""
    n = index + 1
    action = silhouette(guide, key) or key.replace("_", " ")
    action = re.split(r"\s+This fighter is\s+", action, 1)[0].strip()
    action = action.split(". ")[0][:180]
    beat = _one_clause(frame.get("visual_beat") or "")
    if beat.lower().startswith("from ("):
        beat = ""
    beat_low = beat.lower()
    if key in catalog.AIR_KEYS and not any(word in beat_low for word in ("land", "compress", "recover")):
        feet = "Both feet off the floor."
    elif any(word in beat_low for word in ("off the floor", "airborne", "apex", "tumble", "somersault", "backflip")):
        feet = "Both feet off the floor."
    else:
        feet = "Feet on the ground."
    lines = [
        "Edit the reference. Change only the pose. Keep the same person, face, colors, costume, and props.",
        "Do not keep the stance shown in the reference.",
        "Cel %d of %d. %s." % (n, count, action.rstrip(".")),
    ]
    if beat and "in-between" not in beat.lower() and len(beat) < 220:
        lines.append(beat + ".")
    material = _one_clause(frame.get("material_follow_through") or "")
    lines += [
        "Torso and head: %s." % (_one_clause(frame.get("torso_and_head")) or "fighting lean, facing RIGHT"),
        "Near arm, closer to the camera: %s." % (_one_clause(frame.get("near_arm")) or "guard"),
        "Far arm: %s." % (_one_clause(frame.get("far_arm")) or "guard"),
        "Near leg: %s." % (_one_clause(frame.get("near_leg")) or "planted"),
        "Far leg: %s." % (_one_clause(frame.get("far_leg")) or "planted"),
        feet + " Full body, side view, facing RIGHT. One person.",
        "Same body size as the reference. Do not zoom. Idle breathing is the chest and hands, not a bigger or smaller character.",
        "Crisp ink in this character's own dark line. Studio fill is never a rim or a line under the feet.",
        studio_line(cfg) + " No floor, no text, no second body.",
    ]
    if material:
        lines.append("Material on this cel: %s." % material)
    if repair:
        lines.append(repair)
    return "\n".join(lines)


def _pose_line(frame: dict) -> str:
    return (
        "Torso: %s. Near arm: %s. Far arm: %s. Near leg: %s. Far leg: %s."
        % (
            frame.get("torso_and_head") or "fighting lean, facing RIGHT",
            frame.get("near_arm") or "guard",
            frame.get("far_arm") or "guard",
            frame.get("near_leg") or "planted",
            frame.get("far_leg") or "planted",
        )
    )


def cel_request(
    guide: dict,
    key: str,
    frame: dict,
    index: int,
    count: int,
    repair: str = "",
    prev_frame: dict | None = None,
    has_prev_image: bool = False,
    cfg: dict | None = None,
) -> str:
    """Pose first. The character lock must not replace the action with a gag."""
    n = index + 1
    prev_frame = prev_frame or {}
    beat = str(frame.get("visual_beat") or "").strip()
    projectile = key in ("zen_palm",) or "projectile" in beat.lower() or "effect leaves" in beat.lower()
    lines = [
        "POSE ORDER. Draw this exact fighting pose. The limbs matter more than the costume gag.",
        "Cel %d of %d. %s" % (n, count, beat),
        _pose_line(frame),
        "The torso costume stays rigid and closed. Do not hinge it, flip it like a book, or change its shape to fake the attack.",
        "Do not draw words, letters, numbers, labels, or the move name.",
        "Face RIGHT. One full body. Feet on the ground unless this pose says airborne.",
        studio_line(cfg) + " No floor, no studio oval, no text.",
    ]
    kit = guide.get("kit") or {}
    if kit.get("element") or kit.get("props"):
        lines.append(
            "A contained effect of THIS fighter's own materials (%s) may ride the striking limb or named prop. "
            "No opponent. No scenery. Do not invent cash, coins, or a second body."
            % (kit.get("element") or ", ".join(kit.get("props") or []))
        )
    elif not projectile:
        lines.append(
            "Do not spit cash, coins, bills, or leftover gags they did not type. "
            "The action is the fists, elbows, knees, and feet in the pose order."
        )
    else:
        lines.append("A contained effect may leave the body. The body itself still hits the pose order.")
    lines.append("")
    if has_prev_image:
        lines += [
            "Image 1 is the IDENTITY. Keep that face, colors, and costume. Do not redesign the character.",
            "Image 2 is the PREVIOUS POSE. Do not repeat it. Move the limbs to the pose order. "
            "Same body scale and same feet line. A copied pose is wrong.",
            "",
        ]
    else:
        lines += [
            "Image 1 is the IDENTITY. Keep that character. Change only the pose to the pose order.",
            "",
        ]
    lines.append("## Character and size lock")
    for row in guide.get("lock") or []:
        lines.append("- %s" % row)
    lines += [
        "- Same character as the identity image. Pose changes. Costume shape does not become the attack.",
        "- Final cel target: 512 × 512 PNG, origin (256, 430), idle height 320 px.",
        "- Full body. Never crop tails, quills, cables, or props.",
        "",
        "## Rules applied to every clip",
    ]
    for row in guide.get("rules") or []:
        lines.append("- %s" % row)
    lines += [
        "",
        "## This clip (numbered queue)",
        clip_header(guide, key),
        "Action / silhouette: %s" % silhouette(guide, key),
        "",
        "## How this clip is built",
        "1. This request is sprite %d of %d of this action — a fighting-game animation frame, not a portrait."
        % (n, count),
        "2. Use the identity image as the character lock.",
        "3. If a previous pose is attached, do not copy it. Progress the limbs.",
        "4. Anticipation, then readable contact, then recovery.",
        "",
        "## Progress from the last cel",
        "from_last: %s"
        % (
            frame.get("from_last")
            or prev_frame.get("visual_beat")
            or ("No previous cel. Opening pose of this clip." if index == 0 else "Progress from the previous drawing of this clip.")
        ),
        "must_change: %s"
        % (
            frame.get("must_change")
            or "This is a NEW drawing of the SAME clip. Limbs, torso tilt, and weight must visibly change."
        ),
        "",
        "## This cel (plan)",
        "index: %d" % (frame.get("index") or n),
        "visual_beat: %s" % beat,
        "torso_and_head: %s" % (frame.get("torso_and_head") or ""),
        "near_arm: %s" % (frame.get("near_arm") or ""),
        "far_arm: %s" % (frame.get("far_arm") or ""),
        "near_leg: %s" % (frame.get("near_leg") or ""),
        "far_leg: %s" % (frame.get("far_leg") or ""),
        "material_follow_through: %s"
        % (
            frame.get("material_follow_through")
            or "Costume and hair follow the body. They are not a substitute for the limb pose."
        ),
        "",
        "Transparent alpha. Side view facing RIGHT. One body.",
    ]
    if repair:
        lines.append("Repair only this defect, keep identity and this cel's plan: %s" % repair)
    return "\n".join(lines)


def public_view(guide: dict, current_key: str = "") -> dict:
    if not guide:
        return {}
    order = list(guide.get("order") or [])
    clips = guide.get("clips") or {}
    queue = []
    for i, key in enumerate(order, 1):
        row = clips.get(key) or {}
        queue.append({
            "n": i,
            "clip": key,
            "input": row.get("input") or "—",
            "cels": int(row.get("cels") or 0),
            "timing": row.get("timing") or "—",
            "name": row.get("name") or key,
            "action": row.get("action") or "",
            "spoken": row.get("spoken") or "",
            "note": row.get("note") or "",
            "edited": bool(row.get("edited")),
            "status": row.get("status") or "pending",
        })
    current = {}
    if current_key and current_key in clips:
        current = dict(clips[current_key])
        current["n"] = order.index(current_key) + 1 if current_key in order else 0
    elif order:
        for key in order:
            st = str((clips.get(key) or {}).get("status") or "pending")
            if st not in ("accepted",):
                current = dict(clips.get(key) or {})
                current["n"] = order.index(key) + 1
                break
    return {
        "lock": list(guide.get("lock") or []),
        "rules": list(guide.get("rules") or []),
        "current": current,
        "queue": queue,
        "notes": list(guide.get("notes") or [])[-8:],
        "clip_total": len(order),
        "cel_total": sum(int((clips.get(k) or {}).get("cels") or 0) for k in order),
        "accepted": sum(1 for k in order if str((clips.get(k) or {}).get("status") or "") == "accepted"),
        "bible": str(guide.get("bible") or ""),
    }
