"""Turn a casual Create Fighter one-liner into a production identity.

Players type whatever they want. The image model never sees the bible.
This file is the translator: the typed subject IS the body.
Works offline. Optional director pass only if it is turned on.
"""
from __future__ import annotations

import re

PRODUCTION = (
    "Production 2D fighting-game sprite. Crisp cel-shaded anime game art, sharp ink outlines, "
    "flat colors, no photorealism, no product photo, no 3D render. Full body of ONE character, "
    "side view facing RIGHT, feet planted on one ground line. A readable head, two arms, two legs, "
    "all attached. Same height as a normal roster fighter. "
    "No text, no HUD, no opponent, no second body."
)

MAGENTA_STUDIO = (
    "SOLID FLAT MAGENTA BACKGROUND #FF00FF edge to edge — not white paper, not a gray oval, "
    "not a checkerboard, not a floor. Magenta is the cutout key, not costume."
)

TRANSPARENT_STUDIO = (
    "True transparent PNG background (alpha 0). No floor, no paper, no magenta screen, "
    "no gray oval, no checkerboard, no drop shadow."
)


def chroma_preset(cfg: dict | None = None) -> bool:
    """Fal / Horde / local SD cannot emit alpha — they need a punchable studio key."""
    preset = str((cfg or {}).get("preset") or "")
    if not preset:
        try:
            import policy

            preset = str(policy.load_config().get("preset") or "openai")
        except Exception:
            preset = "openai"
    return preset in ("horde", "fal", "flux", "flux_free", "http")


def studio_ask(cfg: dict | None = None) -> str:
    return MAGENTA_STUDIO if chroma_preset(cfg) else TRANSPARENT_STUDIO

# Object-as-character: anatomy only. Never add a canned joke the player did not type
# (no whiskey, no drunk, no fire-mohawk-as-hair). Player words stay in expand().
_OBJECT_BODIES = (
    (
        ("toaster",),
        "The whole body IS a kitchen two-slice toaster standing as a biped fighter. "
        "Torso is a rectangular metal toaster box. Bread SLOTS on top — those are slots, not hair, not feathers, not a flame crest. "
        "A face on the front plate. Pop-up lever on one side. Two arms and two legs made from the power cord and metal, "
        "plug feet planted on the ground. If they mentioned electricity, show SPARKS and shorting from the slots and cord "
        "(lightning/arcs), not fire-hair and not a phoenix.",
        "Do NOT draw a bird, phoenix, eagle, flame elemental, fire-crest creature, or a human holding a toaster. "
        "Do NOT draw a product photo of a toaster on a counter.",
    ),
    (
        ("keyboard", "keycap", "key board"),
        "The whole body is a mechanical keyboard standing as a fighter, not a person holding a keyboard. "
        "Torso is a keyboard on its short edge. Head is a big key with a face. Cable arms, plug or keycap feet planted.",
        "Do NOT draw a human typing. Do NOT draw a floating product keyboard.",
    ),
    (
        ("earbud", "ear bud", "earphone", "headphone", "aux"),
        "The whole body is a single wired in-ear earbud, not a human wearing buds. "
        "Head/torso are the earbud housing. Slim cord arms and legs, plug feet planted.",
        "Do NOT draw a person wearing earbuds. Do NOT draw a product shot of buds in a case.",
    ),
    (
        ("pencil",),
        "The whole body is a yellow wooden pencil standing as a person, not a pencil a human is holding. "
        "Shaft is the torso. Eraser/ferrule is the head with a face. Thin graphite arms and legs, tip as a planted foot.",
        "Do NOT draw a human holding a pencil. Do NOT draw a still-life pencil on a desk.",
    ),
    (
        ("blunt", "joint", "cigar", "cigarette"),
        "The whole body is a rolled smoke standing as a person, not a human smoking. "
        "Wrapped cylinder is the torso. Ember/ash can be the head. Thin twist arms and legs, planted feet.",
        "Do NOT draw a human smoking. Do NOT draw a still-life cigarette.",
    ),
    (
        ("mug", "cup", "coffee"),
        "The whole body is a coffee mug standing as a person. Ceramic mug is the torso, handle can be an arm. "
        "Face on the rim. Two legs that still read as planted feet. Full body, not a still-life mug.",
        "Do NOT draw a mug on a table with no body. Do NOT draw a human drinking.",
    ),
    (
        ("phone", "cellphone", "cell phone"),
        "The whole body is a smartphone standing as a person, not a hand holding a phone. "
        "Tall phone is the torso. Face on the screen. Charging-cable arms and legs, plug feet planted.",
        "Do NOT draw a hand holding a phone. Do NOT draw a product phone on a desk.",
    ),
    (
        ("lamp",),
        "The whole body is a desk lamp standing as a person. Shade is the head, jointed arm is torso and a striking arm. "
        "Extra lamp-arm legs with weighted-base feet planted.",
        "Do NOT draw a product photo of a lamp.",
    ),
)

_HUMAN_HINTS = (
    "man", "woman", "guy", "girl", "person", "dude", "lady", "fighter who", "kid",
    "he is", "she is", "they are", "wearing", "skin", "hair", "beard",
)

_PERSON_NOUNS = {
    "man", "woman", "guy", "girl", "person", "dude", "lady", "kid", "boy", "teen",
    "fighter", "warrior", "sorcerer", "wizard", "witch", "ninja", "boxer", "brawler",
}

_OBJECT_WHO = re.compile(r"\ba[n]?\s+([a-z][a-z0-9-]{2,})(?:\s+who|\s+that|\s+with)\b", re.I)


def _norm(text: str) -> str:
    return " ".join(str(text or "").lower().split())


def _held_object(low: str, keys: tuple) -> bool:
    """True when the object is a prop a person is holding, not the body."""
    import fight_kit

    if any(k in fight_kit.HELD for k in keys) and any(
        re.search(r"(?<![a-z])%s(?![a-z])" % re.escape(h), low) for h in _HUMAN_HINTS
    ):
        return True
    for k in keys:
        if re.search(
            r"\b(with|holding|has|have|carry|carrying|wielding)\b.{0,28}\b%s\b" % re.escape(k),
            low,
        ):
            return True
    return False


def _row_for(concept: str):
    low = _norm(concept)
    human = any(re.search(r"(?<![a-z])%s(?![a-z])" % re.escape(h), low) for h in _HUMAN_HINTS)
    for keys, body, forbid in _OBJECT_BODIES:
        if any(k in low for k in keys):
            if _held_object(low, keys):
                continue
            return keys[0], body, forbid
    if human:
        return "", "", ""
    m = _OBJECT_WHO.search(low)
    if m:
        noun = m.group(1).lower()
        if noun not in _PERSON_NOUNS:
            body = (
                "The whole body IS a %s standing as a biped fighter. That object is the torso. "
                "Invent a readable head, two arms, and two legs from its own materials. "
                "Planted feet. Not a product photo. Not a human holding a %s."
                % (noun, noun)
            )
            forbid = (
                "Do NOT replace the %s with a different animal, mascot, bird, phoenix, or generic human. "
                "The silhouette must read as a %s at a glance."
                % (noun, noun)
            )
            return noun, body, forbid
    return "", "", ""


def object_body(concept: str) -> str:
    _noun, body, _forbid = _row_for(concept)
    return body


def looks_like_object_mascot(concept: str) -> bool:
    return bool(object_body(concept))


def forbid(concept: str) -> str:
    _noun, _body, extra = _row_for(concept)
    bits = [
        "Do not substitute a different species, a generic mascot, or another roster fighter.",
        "Do not draw a product photo, a still life, a floating prop, or a human merely holding the object unless they clearly asked for a human.",
    ]
    if extra:
        bits.append(extra)
    return " ".join(bits)


def subject_line(concept: str) -> str:
    concept = " ".join(str(concept or "").split())
    noun, _body, _f = _row_for(concept)
    if noun:
        return "MUST DRAW: a %s fighter. Player's words: %s" % (noun, concept)
    return "MUST DRAW the character the player typed: %s" % concept


def _local_expand(name: str, concept: str) -> str:
    concept = " ".join(str(concept or "").split())
    name = " ".join(str(name or "").split()) or "the fighter"
    noun, body, extra = _row_for(concept)
    flavor = concept
    if len(flavor) > 280:
        flavor = flavor[:277] + "..."
    if body:
        return (
            "%s. SUBJECT is a %s. %s Player idea (keep these words, do not replace the body): %s. %s %s"
            % (name, noun or "object-mascot", body, flavor, extra, PRODUCTION)
        )
    return (
        "%s, the character the player described: %s. Turn that idea into a SINGLE standing biped fighter, "
        "not a product photo, not a floating prop, not a person merely holding the object unless they clearly asked "
        "for a human. If the idea is an object, the object IS the body: invent a readable head, two arms, two legs, "
        "and planted feet from its own materials. Idle is a guarded fighting stance facing right. %s"
        % (name, flavor, PRODUCTION)
    )


def _director_expand(cfg: dict, name: str, concept: str) -> str:
    import director

    schema = {
        "type": "object",
        "additionalProperties": False,
        "required": ["spoken"],
        "properties": {"spoken": {"type": "string"}},
    }
    user = (
        "The player typed a casual fighter idea. Read it. Blow it up into ONE cooler production "
        "identity paragraph for a 2D fighting-game sprite. If they were vague, invent specific "
        "costume, face, and material details that still look like their words. Do not ask them to rewrite it.\n"
        "Name: %s\nIdea: %s\n"
        "Rules: the typed subject must be recognizable at a glance. "
        "If they named an object (toaster, keyboard, earbud, pencil), that object IS the body — "
        "never a bird, phoenix, human holding it, or product photo. "
        "Keep their flavor words (electricity, sparks, coffee cup, water, etc). Do not add whiskey, drunk, fire-hair, "
        "or any gag they did not type. Full-body biped facing right. Cel-shaded anime game art. "
        "Transparent background. No bible dump, no clip list, no combat numbers. Return only spoken, 80 to 220 words."
        % (name, concept)
    )
    data = director.complete(cfg, director.director_text(), user, schema, "identity_expand", planning=True)
    if not data:
        return ""
    spoken = " ".join(str(data.get("spoken") or "").split())
    if len(spoken) < 80:
        return ""
    if PRODUCTION[:40].lower() not in spoken.lower():
        spoken = spoken.rstrip(".") + ". " + PRODUCTION
    return spoken[:1400]


def expand(name: str, concept: str, cfg: dict | None = None) -> str:
    """Always returns a draw-ready identity. Offline path is the default."""
    local = _local_expand(name, concept)
    cfg = cfg or {}
    import director

    if not director.can_plan(cfg):
        return local
    try:
        spoken = _director_expand(cfg, name, concept)
    except Exception:
        spoken = ""
    return spoken or local


def draw_prompt(
    name: str,
    concept: str,
    spoken: str = "",
    pose: str = "",
    repair: str = "",
    cfg: dict | None = None,
) -> str:
    """What the image model actually receives for the identity (and idle-like single poses)."""
    concept = " ".join(str(concept or "").split())
    spoken = " ".join(str(spoken or "").split()) or expand(name, concept)
    chroma = chroma_preset(cfg)
    if chroma:
        # Old jobs still say "transparent background". FLUX paints white paper for that.
        spoken = re.sub(
            r"(?:,\s*)?(?:true\s+)?transparent background[^.]*(?:\.|$)",
            " ",
            spoken,
            flags=re.I,
        )
        spoken = " ".join(spoken.split())
    pose = " ".join(str(pose or "").split())
    if pose.lower().startswith("neutral guarded"):
        pose = "Neutral guarded fighting stance, weight even, feet planted, side view facing right."
    repair = " ".join(str(repair or "").split())
    bad_repair = any(
        s in repair.lower()
        for s in ("gpu", "timed out", "not running", "model still", "finishing the last", "stalled", "credit")
    )
    lines = [
        subject_line(concept),
        "Name: %s." % (" ".join(str(name or "").split()) or "Fighter"),
        spoken,
        forbid(concept),
        PRODUCTION,
        studio_ask(cfg),
    ]
    if pose:
        lines.append("Pose: %s" % pose)
    else:
        lines.append("Pose: Neutral guarded fighting stance, weight even, feet planted, side view facing right.")
    lines.append("One continuous silhouette. " + studio_ask(cfg))
    if repair and not bad_repair:
        lines.append("Repair only this defect, keep the same subject and body: %s" % repair[:240])
    return "\n".join(lines)


def local_short(concept: str, action: str = "", repair: str = "") -> str:
    """SDXL Turbo only hears the first ~77 tokens. Lead with the subject."""
    concept = " ".join(str(concept or "").split())
    noun, body, extra = _row_for(concept)
    act = " ".join(str(action or "").split()).split(". ")[0][:80]
    if act.lower().startswith("neutral guarded"):
        act = ""
    head = ("%s fighter, the body IS a %s" % (noun, noun)) if noun else concept
    bits = [
        head,
        (body.split(". ")[0] if body else ""),
        extra.split(". ")[0] if extra else "",
        act,
        "one character, side view facing right, full body, cel-shaded sprite, solid magenta background",
    ]
    fix = ""
    if repair and not any(s in repair.lower() for s in ("gpu", "timed out", "not running")):
        fix = "Fix only this: " + " ".join(str(repair).split())[:80]
    text = ". ".join(b for b in bits if b)
    if fix:
        text += ". " + fix
    return " ".join(text.split()[:68])
