"""Blow a short Create-Fighter / commission text box into a full fight language.

The player types a drop of water. This file fills every button: what the X
jab actually is, what a mentioned coffee cup becomes, and a finisher that
belongs to those words. Used by in-app gen AND the commission order.
"""
from __future__ import annotations

import re

# Held objects. A person *with* these is not the object.
HELD = {
    "mug", "cup", "coffee", "espresso", "latte", "trident", "sword", "katana",
    "staff", "spear", "hammer", "axe", "scythe", "shield", "bow", "gun",
    "pistol", "revolver", "rifle", "cane", "umbrella", "book", "scroll",
    "briefcase", "backpack", "whip", "chainsaw", "mic", "microphone", "guitar",
    "boombox",
}

_ELEMENT_KEYS = (
    (("aquaman", "aqua man", "atlantean", "atlantis", "water", "ocean", "sea",
      "tide", "tidal", "wave", "splash", "trident"), "water"),
    (("fire", "flame", "lava", "inferno", "magma"), "fire"),
    (("electric", "electricity", "spark", "lightning", "shock", "volt"), "electric"),
    (("ink",), "ink"),
    (("shadow", "darkness", "void"), "shadow"),
    (("ice", "frost", "snow"), "ice"),
    (("coffee", "espresso", "latte"), "coffee"),
)

_PROP_KEYS = (
    (("cup of coffee", "giant cup of coffee", "coffee cup", "coffee mug"), "cup of coffee"),
    (("espresso", "latte", "coffee"), "cup of coffee"),
    (("mug", "cup"), "cup"),
    (("trident",), "trident"),
    (("jetpack", "jet pack"), "jetpack"),
    (("revolver", "pistol", "gun", "rifle"), "gun"),
    (("sword", "katana"), "sword"),
    (("staff", "spear"), "staff"),
    (("hammer", "axe", "scythe"), "hammer"),
    (("shield",), "shield"),
    (("bow",), "bow"),
    (("cape", "cloak"), "cape"),
    (("mask",), "mask"),
    (("wings",), "wings"),
    (("tail",), "tail"),
    (("boombox", "mic", "microphone", "guitar"), "boombox"),
    (("skateboard",), "skateboard"),
    (("chainsaw",), "chainsaw"),
    (("whip",), "whip"),
    (("cane", "umbrella"), "cane"),
    (("book", "scroll"), "book"),
    (("briefcase", "backpack"), "briefcase"),
    (("fan", "folding fan"), "fan"),
)

_WORD = re.compile(r"[a-z0-9]+(?:[ '-][a-z0-9]+)*")


def _norm(text: str) -> str:
    return " ".join(str(text or "").lower().split())


def _has(hay: str, needle: str) -> bool:
    return re.search(r"(?<![a-z])%s(?![a-z])" % re.escape(needle), hay) is not None


def _element(low: str) -> str:
    for keys, name in _ELEMENT_KEYS:
        if any(_has(low, k) for k in keys):
            return name
    return ""


def _props(low: str) -> list[str]:
    out: list[str] = []
    for keys, name in _PROP_KEYS:
        if any(_has(low, k) for k in keys) and name not in out:
            out.append(name)
    return out


_STOP = frozenset({
    "a", "an", "the", "of", "and", "or", "as", "to", "in", "on", "at", "for",
    "with", "that", "this", "they", "them", "who", "from", "into", "than",
    "like", "just", "very", "really", "some", "any", "all", "his", "her", "its",
    "their", "people", "person", "guy", "man", "woman", "fighter", "character",
    "standing", "roster", "normal", "generic", "human", "body", "full", "side",
    "view", "facing", "right", "left", "one", "two", "the", "onto", "over",
    "under", "around", "about", "when", "then", "also", "only",
})
_ATTACK_VERBS = (
    "shoot", "shoots", "shooting", "spit", "spits", "blast", "blasts",
    "throw", "throws", "punch", "punches", "kick", "kicks", "slam", "slams",
)
_PROJECTILE_VERBS = (
    "shoot", "shoots", "shooting", "spit", "spits", "blast", "blasts",
    "throw", "throws", "fires", "fire",
)
_MOOD = ("angry", "mad", "furious", "rage", "raging")


def _read_subject(concept: str, name: str) -> dict:
    """Turn the typed box into the body, the hitting matter, and whether they shoot."""
    raw = " ".join(str(concept or "").split())
    low = _norm(raw)
    element = _element(low)
    props = _props(low)
    words = re.findall(r"[a-z0-9]+", low)
    shoots = any(_has(low, v) for v in _PROJECTILE_VERBS)
    angry = any(_has(low, w) for w in _MOOD)
    hit = re.search(
        r"(?:punch(?:es)?|kick(?:s)?|shoot(?:s)?|spit(?:s)?|blast(?:s)?|throw(?:s)?)\s+"
        r"(?:hot\s+|giant\s+|a\s+|the\s+)*([a-z]+)",
        low,
    )
    attack = (hit.group(1) or "").strip() if hit else ""
    if attack in _STOP or attack in _ATTACK_VERBS:
        attack = ""
    matter = [
        w for w in words
        if w not in _STOP and w not in _ATTACK_VERBS and w not in _MOOD and len(w) > 2
    ]
    substance = attack or (matter[-1] if matter else "") or (name.strip() if name else "this fighter")
    if element and not attack:
        # "punches water" already set attack. Otherwise the keyword element is the hit.
        if element in ("water", "fire", "electric", "ink", "ice", "shadow", "coffee"):
            attack = attack or element
    attack = attack or substance
    if any(_has(low, w) for w in ("aquaman", "atlantean", "atlantis")):
        body = "an ocean-king fighter, humanoid, wet, regal, not a generic boxer"
    elif "toaster" in low:
        body = "a toaster standing as a biped"
    else:
        mood = "angry, snarling, " if angry else ""
        body = (
            "The whole body IS %s: %s%s standing as a biped fighter. "
            "Readable head, two arms, two legs, planted feet, made of %s. "
            "Side view facing right. Not a human holding the object."
            % (substance, mood, raw or substance, substance)
        )
    return {
        "raw": raw,
        "element": element,
        "props": props,
        "substance": substance,
        "attack": attack,
        "shoots": shoots,
        "angry": angry,
        "body": body,
    }


def _body(low: str, name: str) -> str:
    return _read_subject(low, name)["body"]


def _bits(subject: dict) -> str:
    stuff = str(subject.get("attack") or subject.get("substance") or "this body")
    if stuff in ("coffee", "espresso", "latte") or "coffee" in stuff:
        return "hot coffee, steam, and slosh"
    if stuff in ("poo", "poop", "shit", "turd") or "poo" in stuff:
        return "globs and flecks of living poo"
    if stuff == "water":
        return "spray, splash, and a wet sheet"
    if stuff == "fire":
        return "contained fire on the striking limb"
    if stuff == "electric":
        return "sparks and arcs from this body"
    if stuff == "ink":
        return "ink ribbons off the striking limb"
    return "chunks of %s" % stuff


def _hand(subject: dict) -> str:
    stuff = str(subject.get("attack") or subject.get("substance") or "this body")
    if stuff in ("coffee", "espresso", "latte") or "coffee" in stuff:
        return (
            "the near hand SHAPES INTO a coffee mug and slams scalding coffee into the face"
        )
    if stuff in ("poo", "poop", "shit", "turd") or "poo" in stuff:
        return "the near fist is a packed lump of angry poo that smears and splatters on contact"
    if stuff == "water":
        return "the striking fist shears into a splash — water is the punch, not a second arm"
    return "the near fist is made of %s and carries %s into the hit" % (stuff, _bits(subject))


def _material(element: str, props: list[str], subject: dict | None = None) -> str:
    bits = []
    stuff = str((subject or {}).get("attack") or (subject or {}).get("substance") or "")
    if element == "water" or stuff == "water":
        bits.append(
            "Water is this fighter's striking material: spray, splash, wet hair, "
            "a sheeting arm. The splash rides THIS limb — not a second body, not scenery."
        )
    elif element == "fire" or stuff == "fire":
        bits.append("Fire rides the striking limb or named prop. Contained. No second body.")
    elif element == "electric":
        bits.append("Sparks and arcs from the body and cord. Not fire-hair. Not a phoenix.")
    elif element == "ink":
        bits.append("Ink ribbons follow the motion. Contained. One body.")
    elif element == "shadow":
        bits.append("Shadow stretch on the striking side. One body.")
    elif element == "ice":
        bits.append("Frost and shattered ice on the striking limb. One body.")
    elif element == "coffee" or "coffee" in stuff:
        bits.append("Hot coffee slosh and steam. The hitting limb is coffee — not a generic boxing glove.")
    elif stuff:
        bits.append(
            "%s IS the striking material. %s fly off the hitting limb on contact. "
            "One body. No leftover gag they did not type."
            % (stuff[:1].upper() + stuff[1:], _bits(subject or {"attack": stuff}))
        )
    if "cup of coffee" in props or "cup" in props:
        bits.append("The giant cup of coffee is a held prop unless the clip is the cup special.")
    if "trident" in props:
        bits.append("The trident stays this fighter's weapon when the clip uses it.")
    if not bits:
        bits.append(
            "This fighter's own costume, hair, tail, and named props follow the motion. "
            "No new body parts. No leftover gag they did not type."
        )
    return " ".join(bits)


def _faces(element: str) -> dict[str, str]:
    if element == "water":
        return {
            "startup": "Face loads: jaw set, eyes on the opponent to the right.",
            "contact": "Face flashes — grit or a wet shout — still THIS person.",
            "recover": "Face settles back to a wet, guarded look.",
        }
    if element == "electric":
        return {
            "startup": "Face tight, anticipating the spark.",
            "contact": "Face lit by the arc, still this character.",
            "recover": "Face eases, leftover sparks in the hair or slots.",
        }
    return {
        "startup": "Face loads for this move. Eyes right.",
        "contact": "Face commits — this hit belongs to this body.",
        "recover": "Face returns to guard.",
    }


def _impact(element: str, kind: str, subject: dict | None = None) -> str:
    sub = subject or {}
    stuff = str(sub.get("attack") or sub.get("substance") or element or "")
    bits = _bits(sub) if sub else ""
    if element == "water" or stuff == "water":
        if kind == "kick":
            return "The kicking shin throws a sheet of water. Water is the hit, still one body."
        if kind == "finisher":
            return "A tidal wall of water rises in front of THIS body only, then crashes forward."
        return "The striking fist shears into a splash. Water is the punch, not a second arm."
    if element == "fire" or stuff == "fire":
        return "A contained burst of fire rides the striking limb at contact."
    if element == "electric":
        return "Sparks burst at the point of contact from this body's own materials."
    if element == "coffee" or "coffee" in stuff:
        if kind == "finisher":
            return "A geyser of scalding coffee erupts from THIS body only and crashes forward."
        if kind == "kick":
            return "The shin kicks a wave of hot coffee. Steam and slosh, still one body."
        return "Coffee sloshes and sprays on contact. The hitting limb is the coffee."
    if element == "ink":
        return "An ink ribbon snaps off the striking limb at contact."
    if stuff and kind == "finisher":
        return (
            "The biggest %s attack: a crashing wave of %s rises in front of THIS body only, "
            "then slams forward. One body. No opponent."
            % (stuff, bits or stuff)
        )
    if stuff and kind == "kick":
        return "The LEG is the hit. %s fly off the shin." % (bits or stuff)
    if stuff:
        return "%s. %s fly off the hitting limb." % (_hand(sub), bits or stuff)
    if kind == "kick":
        return "The LEG is the hit. This body's own materials follow the shin."
    return "The striking limb is the hit. This body's own materials follow through."


def _normal_story(key: str, element: str, body: str, props: list[str], subject: dict | None = None) -> dict:
    sub = subject or {"body": body, "substance": body, "attack": element}
    stuff = str(sub.get("attack") or sub.get("substance") or body)
    bits = _bits(sub)
    kick = "kick" in key or key in ("heavy_b", "low_sweep", "air_k")
    impact = _impact(element, "kick" if kick else "punch", sub)
    cup = "cup of coffee" in props or "cup" in props
    titles = {
        "idle": "Guarded living idle — this is %s, breathing, facing right." % stuff,
        "select": "Select showcase. Same %s, slightly more posed." % stuff,
        "walk_forward": "%s walks forward on its own legs. Facing right." % stuff,
        "walk_backward": "%s retreats, still facing right." % stuff,
        "run": "%s runs. Same body, bigger stride." % stuff,
        "crouch": "%s drops into a crouch. Same body." % stuff,
        "jump": "%s jumps: load, takeoff, apex, land." % stuff,
        "jump_forward": "%s forward flip. Drawn poses, never a rotated sticker." % stuff,
        "jump_backward": "%s backflip. Still facing right." % stuff,
        "dash": "%s dash burst. Same matter, stretched." % stuff,
        "charge": "%s pressure lean." % stuff,
        "teleport": "%s vanishes and re-forms from its own %s." % (stuff, bits),
        "light_quick": "X / 5L — %s light punch. Not a generic jab." % stuff,
        "light_b": "5L2 — the other hand throws a straight rear-fist punch made of %s. Fist only, not a cross symbol." % stuff,
        "light_c": "5L3 — a wider %s hook ender." % stuff,
        "elbow": "Close rising elbow. Bent arm. %s." % bits,
        "heavy_b": "5K — standing kick. The LEG hits. %s on the shin." % bits,
        "heavy_normal": "5H — committed %s heavy. Big wind-up, full follow-through." % stuff,
        "crouch_light": "Low %s jab from crouch." % stuff,
        "low_sweep": "Floor-line sweep. %s on the kicking leg." % bits,
        "crouch_heavy": "Low rising %s heavy from crouch." % stuff,
        "uppercut": "Rising %s uppercut. Dip, rise, hang. %s climb with the fist." % (stuff, bits),
        "air_l": "Air jab. Feet off the floor. %s." % bits,
        "air_m": "Airborne rear-fist punch. Stronger rotation. %s. Not a held cross." % bits,
        "air_h": "Air heavy. Committed airborne %s swing." % stuff,
        "air_k": "Air kick. The LEG hits. %s." % bits,
        "stand_block": "High guard — %s braced, facing right." % stuff,
        "crouch_block": "Low guard from crouch. Same %s." % stuff,
        "light_hit_reaction": "Small flinch. This %s face, this body." % stuff,
        "heavy_hit_reaction": "Hard stagger. This %s face, this body." % stuff,
        "knockout": "This %s falls and stays down." % stuff,
        "intro": "Round-start taunt that only %s would do." % stuff,
        "throw": "Grab and toss. Empty hands — no opponent in the art. %s." % bits,
        "surge": "Comeback pulse of %s." % bits,
        "reflect": "%s turns a projectile with its own gesture." % stuff,
        "chase": "Homing chase. Same %s body." % stuff,
        "crash": "Reaching grab lunge. No opponent body. %s." % bits,
        "exchange": "Guard-cancel vanish in %s." % bits,
        "counter_parry": "Brace and release. %s flashes on the parry." % bits,
        "air_parry": "Airborne brace. Feet off the floor. %s." % bits,
        "parry_stun": "Hands-open surprise. This %s face." % stuff,
    }
    how = {
        "light_quick": (
            "Chamber the near fist. %s. Snap a short straight to the right. "
            "On the hit cel: %s Face grit, then flash. Snap the arm back to guard."
        ) % (_hand(sub), impact),
        "light_b": (
            "Load the far shoulder. Drive the opposite fist straight, a boxing cross made of %s. "
            "On contact: %s The fist is the hit. Do not pull out a cross, crucifix, or plus sign. Recover that hand. Do not copy the jab."
        ) % (stuff, impact),
        "light_c": (
            "Coil for a wide hook. The near fist loops. On contact: %s "
            "Bigger arc than the jab or cross. %s fly off the fist."
        ) % (impact, bits),
        "elbow": (
            "Chamber a bent near elbow made of %s. Drive it up and in. %s. Recover to guard."
            % (stuff, bits)
        ),
        "heavy_b": (
            "Hip loads. The LEG chambers, then extends. On contact: %s "
            "Never a punch."
        ) % impact,
        "heavy_normal": (
            "Big wind-up — both sides load. Step in. Full committed %s blow. On contact: %s "
            "Follow through, then recover."
        ) % (stuff, impact),
        "uppercut": (
            "Deep dip. The near fist packs %s. Hips drive. Fist climbs past the chin. "
            "%s fly off the rising hand and flash around the body. On the hang: %s "
            "Then drop back to guard."
        ) % (stuff, bits, impact),
        "crouch_light": "From crouch, a short %s jab. On contact: %s Recover low." % (stuff, impact),
        "low_sweep": "Sweep the floor line with a %s leg. On contact: %s Recover." % (stuff, impact),
        "crouch_heavy": "From crouch, a rising %s launcher. On contact: %s Recover." % (stuff, impact),
        "air_l": "In the air, a short %s jab. On contact: %s" % (stuff, impact),
        "air_m": "In the air, a rear-fist punch made of %s. On contact: %s Not a held cross." % (stuff, impact),
        "air_h": "In the air, a committed %s swing. On contact: %s" % (stuff, impact),
        "air_k": "In the air, the LEG hits. On contact: %s" % impact,
        "intro": (
            "A signature gesture that only this %s body would do"
            % stuff
            + (", the cup of coffee raised" if cup else ", %s flung off a pose" % bits)
            + ", then settle to guard."
        ),
        "idle": (
            "Small living motion. This is %s — the body jiggles, drips, or steams as %s. "
            "Feet planted. Face alive and %s."
            % (stuff, bits, "angry" if sub.get("angry") else "awake")
        ),
    }
    title = titles.get(key) or ("This clip is %s, drawn as %s." % (key.replace("_", " "), stuff))
    return {
        "title": title,
        "how": how.get(key) or title,
        "impact": impact if key in (
            "light_quick", "light_b", "light_c", "heavy_b", "heavy_normal",
            "uppercut", "crouch_light", "crouch_heavy", "low_sweep",
            "air_l", "air_m", "air_h", "air_k", "elbow",
        ) else "",
        "face": _faces(element),
        "name": "",
    }


def _special_story(kind: str, tier: str, element: str, prop: str, body: str, subject: dict | None = None) -> dict:
    prop = prop or "signature"
    if tier == "finisher" and element == "water":
        return {
            "name": "Tidal Wave",
            "title": "Finisher — tidal wave. The last move of this pack.",
            "how": (
                "Deep load, both arms gather water around %s. A wall of water rises "
                "in front of THIS body only. Crash it forward. Face from focus to roar "
                "to settle. Recover to guard. No opponent in the art."
            ) % body,
            "impact": _impact("water", "finisher", subject),
            "face": _faces("water"),
        }
    if tier == "finisher":
        stuff = str((subject or {}).get("attack") or (subject or {}).get("substance") or prop or body)
        bits = _bits(subject or {"attack": stuff})
        name = "Last %s" % stuff.replace("cup of coffee", "Brew").title()
        return {
            "name": name[:48],
            "title": "ULTIMATE — %s. The last move of this pack." % name,
            "how": (
                "Long load. This %s body gathers a crashing wave of %s around itself only. "
                "The wave hangs, then slams forward to the right. Face from focus to roar to settle. "
                "Long recovery back to guard. One body. No opponent in the art."
            ) % (stuff, bits),
            "impact": _impact(element, "finisher", subject),
            "face": _faces(element),
        }
    if prop == "cup of coffee" or (element == "coffee" and kind in ("strike", "projectile", "grab")):
        if kind == "projectile":
            name, how = "Coffee Toss", (
                "Heaves the giant cup. Coffee sloshes. A contained wave of coffee leaves "
                "the cup toward the right. Face committed. Recovers the cup. No opponent."
            )
        elif kind == "grab":
            name, how = "Mug Snatch", (
                "Reaches with the giant cup. Slams it down as the catch. Coffee sloshes. "
                "No opponent body in the art. Recovers the cup."
            )
        else:
            name, how = "Mug Slam", (
                "Heaves the giant cup of coffee. Sloshes. Slams it on a wide arc. "
                "Coffee sprays on contact. Face committed. Recovers the cup."
            )
        return {
            "name": name,
            "title": "%s — the cup they mentioned, even if they did not call it a special." % name,
            "how": how,
            "impact": _impact("coffee", "punch", subject),
            "face": _faces("coffee"),
        }
    stuff = str((subject or {}).get("attack") or (subject or {}).get("substance") or prop or body)
    bits = _bits(subject or {"attack": stuff})
    label = prop if prop not in ("signature",) else stuff
    names = {
        "strike": "%s Smash" % label.title(),
        "dash": "%s Rush" % label.title(),
        "divekick": "%s Drop" % label.title(),
        "rising": "%s Rise" % label.title(),
        "teleport": "%s Fade" % label.title(),
        "parry": "%s Guard" % label.title(),
        "projectile": "%s Shot" % label.title(),
        "grab": "%s Snatch" % label.title(),
    }
    name = names.get(kind, "%s Special" % label.title())
    if tier == "super":
        name = "%s Ruin" % label.title()
    if kind == "projectile":
        how = (
            "This is the shot they typed. Wind-up. A readable stream of %s leaves THIS body "
            "toward the right. Face committed. Recover. No opponent in the art. Unique from every punch."
            % bits
        )
    else:
        how = (
            "Special %s using %s. Wind-up, readable contact or vanish, %s on the hit, recovery. "
            "Unique from every normal."
            % (kind, stuff, bits)
        )
    return {
        "name": name[:48],
        "title": "%s (%s)." % (name, kind),
        "how": how,
        "impact": _impact(element, kind, subject),
        "face": _faces(element),
    }


_AI_KEYS = (
    "idle", "intro", "light_quick", "light_b", "light_c", "elbow",
    "heavy_b", "heavy_normal", "crouch_light", "low_sweep", "crouch_heavy",
    "uppercut", "air_l", "air_m", "air_h", "air_k", "stand_block",
    "walk_forward", "run", "dash", "throw",
)


def kit_schema() -> dict:
    move = {
        "type": "object",
        "additionalProperties": False,
        "required": ["key", "name", "how", "impact", "face_hit"],
        "properties": {
            "key": {"type": "string"},
            "name": {"type": "string"},
            "how": {"type": "string"},
            "impact": {"type": "string"},
            "face_hit": {"type": "string"},
        },
    }
    return {
        "type": "object",
        "additionalProperties": False,
        "required": ["body", "vibe", "element", "props", "material", "moves"],
        "properties": {
            "body": {"type": "string"},
            "vibe": {"type": "string"},
            "element": {"type": "string"},
            "props": {"type": "array", "items": {"type": "string"}},
            "material": {"type": "string"},
            "moves": {"type": "array", "items": move},
        },
    }


def _overlay(kit: dict, data: dict) -> dict:
    kit = dict(kit)
    if data.get("body"):
        kit["body"] = str(data["body"]).strip()
    if data.get("vibe"):
        kit["vibe"] = str(data["vibe"]).strip()
    if data.get("element"):
        kit["element"] = str(data["element"]).strip()
    if isinstance(data.get("props"), list) and data["props"]:
        kit["props"] = [str(p).strip() for p in data["props"] if str(p).strip()]
    if data.get("material"):
        kit["material"] = str(data["material"]).strip()
    clips = dict(kit.get("clips") or {})
    specials = dict(kit.get("specials") or {})
    for mv in data.get("moves") or []:
        if not isinstance(mv, dict):
            continue
        key = str(mv.get("key") or "").strip()
        if not key:
            continue
        row = dict(clips.get(key) or {})
        if mv.get("name"):
            row["name"] = str(mv["name"]).strip()[:48]
        if mv.get("how"):
            row["how"] = str(mv["how"]).strip()
            row["title"] = row.get("name") or row.get("title") or ""
        if mv.get("impact"):
            row["impact"] = str(mv["impact"]).strip()
        if mv.get("face_hit"):
            faces = dict(row.get("face") or {})
            faces["contact"] = str(mv["face_hit"]).strip()
            row["face"] = faces
        clips[key] = row
        if key in specials:
            specials[key] = row
    kit["clips"] = clips
    kit["specials"] = specials
    kit["charged"] = True
    kit["source"] = "ai"
    return kit


def analyze(
    name: str,
    concept: str,
    fight: str = "",
    specials: list[dict] | None = None,
    cfg: dict | None = None,
) -> dict:
    """Read the text box. Prefer an AI blow-up; fall back to the keyword kit."""
    kit = bind_specials(infer(concept, name, fight), specials or [])
    cfg = cfg or {}
    import director

    if not director.can_plan(cfg):
        kit["source"] = "local"
        return kit
    keys = list(_AI_KEYS)
    for s in specials or []:
        clip = str((s or {}).get("clip") or "")
        if clip and clip not in keys:
            keys.append(clip)
    listing = []
    for s in specials or []:
        listing.append(
            "%s (%s, %s)" % (s.get("clip"), s.get("kind") or "strike", s.get("tier") or "regular")
        )
    user = (
        "Read the player's short fighter concept. Blow it up. If they were vague, invent cooler "
        "specifics that still look like their words. Keep every named prop (a coffee cup stays a cup). "
        "Do not replace the subject with a different character.\n"
        "Name: %s\nConcept: %s\nFight notes: %s\n"
        "You must write a unique move for every key: %s\n"
        "Special / super / finisher slots that already exist (do not invent extra clip ids): %s\n"
        "light_quick is the X / 5L button — if they are coffee, the hand TURNS INTO coffee / a mug "
        "and slams it into the face. If they are poo, the fist is packed poo and chunks fly off. "
        "uppercut must show THIS body's matter flying off the rising fist and flashing around them. "
        "The finisher / last special is the ULTIMATE — invent the biggest version of their words "
        "(tidal wave, coffee geyser, poo storm). "
        "Each `how` is 2–4 sentences a sprite artist can draw. `impact` is what the hitting limb does "
        "on the contact cel. `face_hit` is the expression on that cel. "
        "body = 40–90 words of the standing fighter. vibe = how they fight, cooler than the box. "
        "No opponent in any move. No combat numbers."
        % (
            name,
            concept,
            fight or "(none)",
            ", ".join(keys),
            ", ".join(listing) or "(none)",
        )
    )
    try:
        data = director.complete(
            cfg, director.director_text(), user, kit_schema(), "fight_kit", planning=True,
        )
    except Exception as exc:
        kit["plan_error"] = str(exc)[:200]
        data = None
    if not data:
        kit["source"] = "local"
        return kit
    out = _overlay(kit, data)
    out["source"] = "ai"
    return out


def infer(concept: str, name: str = "", fight: str = "") -> dict:
    """Expand the text box (+ optional fight notes) into a kit every clip can use."""
    raw = " ".join(p for p in (str(concept or ""), str(fight or "")) if p).strip()
    subject = _read_subject(raw, name)
    element = subject["element"]
    props = subject["props"]
    body = subject["body"]
    charged = True
    clips: dict[str, dict] = {}
    for key in (
        "idle", "select", "walk_forward", "walk_backward", "run", "crouch",
        "jump", "jump_forward", "jump_backward", "dash", "charge", "teleport",
        "light_quick", "light_b", "light_c", "elbow", "heavy_b", "heavy_normal",
        "crouch_light", "low_sweep", "crouch_heavy", "uppercut",
        "air_l", "air_m", "air_h", "air_k",
        "stand_block", "crouch_block", "light_hit_reaction", "heavy_hit_reaction",
        "knockout", "intro", "throw", "surge", "reflect", "chase", "crash",
        "exchange", "counter_parry", "air_parry", "parry_stun",
        "grabbed", "thrown", "thrown_up", "air_hit_light", "air_hit_heavy", "air_tumble",
    ):
        clips[key] = _normal_story(key, element, body, props, subject)
    return {
        "raw": raw,
        "name": str(name or "").strip(),
        "body": body,
        "element": element,
        "props": props,
        "substance": subject["substance"],
        "attack": subject["attack"],
        "shoots": subject["shoots"],
        "charged": charged,
        "material": _material(element, props, subject),
        "clips": clips,
        "specials": {},
        "subject": subject,
    }


def bind_specials(kit: dict, specials: list[dict]) -> dict:
    """Fill every special / super / finisher slot from mentioned props + invented finish."""
    kit = dict(kit)
    clips = dict(kit.get("clips") or {})
    bound: dict[str, dict] = {}
    claimed: list[str] = []
    props = list(kit.get("props") or [])
    element = str(kit.get("element") or "")
    body = str(kit.get("body") or "this fighter")

    def take_prop(kind: str) -> str:
        prefer = []
        if kind in ("projectile", "strike", "grab") and "cup of coffee" in props:
            prefer.append("cup of coffee")
        if kind in ("projectile", "strike") and element == "water" and "trident" in props:
            prefer.append("trident")
        if element and element not in ("coffee",):
            prefer.append(element)
        prefer.extend(props)
        for p in prefer:
            if p and p not in claimed:
                claimed.append(p)
                return p
        return props[0] if props else (element or "signature")

    rows = [s for s in specials if isinstance(s, dict) and s.get("clip")]
    rows.sort(key=lambda s: (0 if str(s.get("tier")) == "finisher" else 1 if str(s.get("tier")) == "super" else 2))
    for s in rows:
        clip = str(s.get("clip"))
        kind = str(s.get("kind") or "strike")
        tier = str(s.get("tier") or "regular")
        if tier == "finisher" and element == "water":
            prop = "water"
            if prop not in claimed:
                claimed.append(prop)
        else:
            prop = take_prop(kind)
        prev = dict((kit.get("specials") or {}).get(clip) or clips.get(clip) or {})
        if prev.get("how") and prev.get("name") and str(kit.get("source") or "") in ("ai", "fal"):
            prev["tier"] = tier
            clips[clip] = prev
            bound[clip] = prev
            continue
        story = _special_story(kind, tier, element, prop, body, kit.get("subject"))
        story["tier"] = tier
        clips[clip] = story
        bound[clip] = story
    kit["clips"] = clips
    kit["specials"] = bound
    return kit


def story(kit: dict, key: str) -> str:
    row = (kit.get("clips") or {}).get(key) or {}
    title = str(row.get("title") or "").strip()
    how = str(row.get("how") or "").strip()
    bits = [b for b in (title, how) if b]
    if kit.get("material"):
        bits.append(str(kit["material"]))
    return " ".join(bits)


def label(kit: dict, key: str, fallback: str = "") -> str:
    row = (kit.get("clips") or {}).get(key) or {}
    return str(row.get("name") or fallback or key.replace("_", " ")).strip()[:48]


def stamp(frames: list[dict], key: str, kit: dict | None) -> list[dict]:
    """Write this fighter's story onto each cel without collapsing unique limbs."""
    if not kit or not frames:
        return frames
    row = (kit.get("clips") or {}).get(key) or {}
    title = str(row.get("title") or "").strip()
    how = str(row.get("how") or "").strip()
    impact = str(row.get("impact") or "").strip()
    faces = row.get("face") or {}
    material = str(row.get("material") or kit.get("material") or "").strip()
    n = len(frames)
    out = []
    for i, fr in enumerate(frames):
        dest = dict(fr)
        beat = str(dest.get("visual_beat") or "")
        low = beat.lower()
        if "contact" in low or "readable" in low or "hit cel" in low:
            phase = "contact"
        elif "recover" in low or "back to guard" in low:
            phase = "recover"
        elif i < max(1, n // 3):
            phase = "startup"
        elif i < max(2, (2 * n) // 3):
            phase = "contact"
        else:
            phase = "recover"
        extra = []
        if i == 0 and title:
            extra.append(title)
        if i == 0 and how:
            extra.append(how)
        if phase == "contact" and impact and impact.lower() not in low:
            extra.append(impact)
            arm = str(dest.get("near_arm") or "").rstrip(".")
            dest["near_arm"] = ("%s. %s" % (arm, impact)).strip() if arm else impact
        face = str(faces.get(phase) or "").strip()
        if face:
            torso = str(dest.get("torso_and_head") or "").rstrip(".")
            dest["torso_and_head"] = ("%s. %s" % (torso, face)).strip() if torso else face
        if extra:
            dest["visual_beat"] = (beat.rstrip(".") + ". " + " ".join(extra)).strip()
        if material:
            dest["material_follow_through"] = material
        out.append(dest)
    return out


def summary_lines(kit: dict) -> list[str]:
    """One lock line per unique move so the character plan is actually readable."""
    if not kit:
        return []
    lines = [
        "Fight language blown up from the typed words — not a generic boxing pack.",
        "Body: %s." % (kit.get("body") or "this fighter"),
    ]
    if kit.get("element"):
        lines.append("Element: %s. Put it on the striking limb of every attack that should show it." % kit["element"])
    if kit.get("props"):
        lines.append(
            "Mentioned props that must appear (even if they did not call them specials): %s."
            % ", ".join(kit["props"])
        )
    if kit.get("vibe"):
        lines.append("How they fight: %s" % kit["vibe"])
    clips = kit.get("clips") or {}
    for key, label in (
        ("light_quick", "X / light punch"),
        ("heavy_b", "5K / standing kick"),
        ("uppercut", "Uppercut"),
    ):
        row = clips.get(key) or {}
        if row.get("how"):
            lines.append("%s: %s" % (label, row["how"]))
    for clip, row in (kit.get("specials") or {}).items():
        tier = str(row.get("tier") or "")
        tag = "ULTIMATE" if tier == "finisher" else ("SUPER" if tier == "super" else "Special")
        lines.append("%s `%s`: %s — %s" % (tag, clip, row.get("name") or clip, row.get("how") or ""))
    if kit.get("material"):
        lines.append(str(kit["material"]))
    return lines


def summary(kit: dict) -> str:
    """Short block for the commission order and the in-app guide lock."""
    return " ".join(summary_lines(kit))
