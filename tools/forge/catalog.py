"""Clip registry. Shared slots come from the handoff catalog.

Inkwraith's named specials are not the universal special list. A custom
fighter takes specials from the sealed roster template instead.
"""
from __future__ import annotations

import json

from paths import DATA, FIGHTERS

INK_ONLY = {
    "tag_slash", "drip_trip", "paste_up_pounce", "wildstyle_rise", "wallfade",
    "fresh_coat_counter", "whole_car", "blackbook_riot", "last_piece",
}

SHARED = [
    "idle", "walk_forward", "walk_backward", "run", "crouch", "jump", "jump_forward", "jump_backward", "dash",
    "charge", "teleport", "counter_parry", "light_quick", "light_b", "light_c",
    "elbow", "heavy_b", "heavy_normal", "crouch_light", "low_sweep", "crouch_heavy",
    "uppercut", "air_l", "air_m", "air_h", "air_k", "stand_block", "crouch_block",
    "light_hit_reaction", "heavy_hit_reaction", "knockout", "chase", "crash",
    "exchange", "reflect", "surge", "throw", "grabbed", "thrown", "thrown_up",
    "air_parry", "parry_stun", "air_hit_light", "air_hit_heavy", "air_tumble", "select",
]

DIAGNOSTIC = [
    "idle", "crouch", "light_quick", "light_b", "heavy_b",
    "air_hit_light", "air_hit_heavy", "air_tumble", "knockout",
]

PLAY = [
    "idle", "walk_forward", "walk_backward", "crouch", "jump", "jump_forward", "jump_backward",
    "light_quick", "light_b", "heavy_b", "heavy_normal", "low_sweep", "uppercut",
    "stand_block", "crouch_block", "light_hit_reaction", "heavy_hit_reaction", "knockout",
    "air_hit_light", "air_hit_heavy", "air_tumble", "throw",
]

# Enough real art to pick the fighter in Versus / Arcade and open them in Sprite Studio.
SELECT_MIN = [
    "idle", "walk_forward", "walk_backward", "crouch", "jump",
    "light_quick", "light_b", "heavy_b", "knockout",
]

DROP_KINDS = {"transform", "revert", "cashout", "copy"}

AIR_KEYS = {
    "air_l", "air_m", "air_h", "air_k", "air_hit_light", "air_hit_heavy",
    "air_tumble", "air_parry", "thrown_up", "jump_forward", "jump_backward",
}
CROUCH_KEYS = {"crouch", "crouch_light", "low_sweep", "crouch_heavy", "crouch_block"}

ACTIONS = {
    "idle": "Guarded standing loop. Feet planted. Right-facing side view. Seamless poses.",
    "walk_forward": "In-place forward walk, still facing right. Feet return to the ground.",
    "walk_backward": "Guarded retreat, still facing right.",
    "run": "Faster in-place run, facing right.",
    "crouch": "Compact crouch. Feet stay on the ground. The body is shorter than standing.",
    "jump": "Neutral straight-up jump in exactly 6 cels. Cel 1: crouch load, feet planted. Cel 2: takeoff, feet leaving the floor. Cel 3: apex, knees tucked, feet off the floor. Cel 4: descending, legs reaching down. Cel 5: landing compression, feet planted. Cel 6: recover to guard, feet planted.",
    "jump_forward": "Forward diagonal jump in 14 cels. Cels 0-2: rise with torso and head leaning forward and both legs trailing behind the body. Cel 3: tuck. Cels 4-7: one full 360 degree forward somersault, four poses about 90 degrees apart, rotating forward. Cel 8: open out. Cels 9-10: fall, legs reaching down. Cels 11-13: land with legs extended slightly forward and torso leaning slightly back, then compress, then recover to stance. Feet off the floor until the landing cels. Face RIGHT.",
    "jump_backward": "Backward diagonal jump in 14 cels. The character still faces RIGHT toward the opponent. Cels 0-2: rise with torso leaning back and both legs thrown forward in front of the body. Cel 3: tuck. Cels 4-7: one full 360 degree backflip, four poses about 90 degrees apart, rotating backward. Cel 8: open out, facing the opponent again. Cels 9-10: fall, torso back, legs reaching down. Cels 11-13: land with legs forward and torso back, then compress, then recover to stance. Feet off the floor until the landing cels.",
    "dash": "Forward burst, brake, recover. Facing right.",
    "charge": "Forward pressure lean.",
    "teleport": "Vanish pose. One figure. No second body.",
    "counter_parry": "Ground parry brace. No opponent.",
    "light_quick": "Short straight jab. Unique opening. Startup, contact, recovery.",
    "light_b": "Rear-hand straight punch from the opposite shoulder, a boxing cross. The fist hits. Not a crucifix, plus sign, or an object pulled out. Not the jab.",
    "light_c": "Wide hook. Not the jab or the cross.",
    "elbow": "Close rising elbow. Not a kick.",
    "heavy_b": "Hip-driven kick. The leg strikes. Not a punch.",
    "heavy_normal": "Committed heavy blow with a wind-up.",
    "crouch_light": "Low straight from the crouch.",
    "low_sweep": "Grounded sweep along the floor.",
    "crouch_heavy": "Low rising heavy strike thrown from the crouch. The fighter STAYS crouched the whole clip: knees bent, hips low, head never reaches standing height. The strike rises diagonally up and forward from a low guard and the clip ends back in the same low crouch guard. Not a sweep, not a standing move.",
    "uppercut": "Rising uppercut. Feet may leave the floor at the top.",
    "air_l": "Air jab. Feet off the floor. Distinct from the other air attacks.",
    "air_m": "Airborne rear-hand straight punch. Feet off the floor. Not a held cross.",
    "air_h": "Biggest air swing. Feet off the floor.",
    "air_k": "Air kick. The leg strikes. Feet off the floor.",
    "stand_block": "High guard, slight lean back. Loop.",
    "crouch_block": "Compact low guard. Not the standing block.",
    "light_hit_reaction": "Grounded small flinch. Head snaps, shoulders fold, then catch balance. Drawn hit pose, not a spun idle.",
    "heavy_hit_reaction": "Grounded strong stagger. Body folds, weight shifts back, then catch balance. Drawn hit pose, not a spun idle.",
    "knockout": "Grounded fall and settle. Stays down. Not an air pose.",
    "air_hit_light": "Small involuntary airborne pop. Loose arms, folding legs. Feet suspended. New drawing each cel. The game will not rotate this sprite.",
    "air_hit_heavy": "Launched crumple. Body folds through the hips. Feet off the floor. Drawn fold, never a stiff board the engine spins.",
    "air_tumble": "Looping ragdoll fall. Each cel is a new crumpled pose. Limbs flop out of phase. Feet off the floor. Do not draw one pose for the engine to spin.",
    "throw": "Close grab and toss. No opponent body in the art.",
    "grabbed": "Victim hold. Lifted, caught. No opponent body.",
    "thrown": "Victim tumble after a toss. Drawn crumpled poses. The game will not rotate this sprite.",
    "thrown_up": "Straight-up launch. Feet off the floor. Drawn launch poses, not a spun still.",
    "air_parry": "Airborne parry brace. Feet off the floor.",
    "parry_stun": "Hands-open surprise. Short. Not a dizzy swirl.",
    "chase": "Homing approach dash.",
    "crash": "Command-grab lunge. No opponent body.",
    "exchange": "Guard-cancel vanish.",
    "reflect": "Projectile turn gesture.",
    "surge": "Comeback flash. Power-up pose.",
    "select": "Character-select showcase loop.",
}

# Full SHARED + specials lands near 800 unique cels per fighter. Jump cel
# counts stay locked to the pose briefs. heavy_b stays 14 (self_check).
BUDGET = {
    "idle": 12, "select": 12, "walk_forward": 8, "walk_backward": 8, "run": 8,
    "crouch": 10, "jump": 6, "jump_forward": 14, "jump_backward": 14, "dash": 8, "charge": 8, "teleport": 8, "counter_parry": 8,
    "light_quick": 10, "light_b": 10, "light_c": 10, "crouch_light": 10,
    "air_l": 10, "stand_block": 10, "crouch_block": 10, "light_hit_reaction": 10,
    "air_parry": 10, "parry_stun": 10, "air_hit_light": 10,
    "elbow": 16, "heavy_b": 14, "low_sweep": 16, "air_m": 16, "air_k": 16,
    "heavy_hit_reaction": 16, "air_hit_heavy": 16, "air_tumble": 16,
    "grabbed": 16, "thrown": 16, "thrown_up": 16,
    "heavy_normal": 24, "crouch_heavy": 24, "uppercut": 24, "air_h": 24,
    "chase": 20, "crash": 20, "exchange": 20, "reflect": 20, "surge": 20,
    "throw": 20, "knockout": 20,
}


def load_templates() -> dict:
    return json.loads((DATA / "play_templates.json").read_text(encoding="utf-8"))


def allowlist() -> dict[str, str]:
    out = {}
    for row in load_templates().get("templates", []):
        out[row["id"]] = row["class"]
    return out


def load_fighter(fid: str) -> dict:
    return json.loads((FIGHTERS / f"{fid}.json").read_text(encoding="utf-8"))


def kept_specials(template: dict) -> list[dict]:
    out = []
    for s in template.get("specials", []):
        if str(s.get("kind", "")) in DROP_KINDS:
            continue
        out.append(s)
    return out


def cel_count(template: dict, key: str) -> int:
    """How many PNGs to draw. Bible budgets win over short template packs.

    Combat ticks stay on the fighter JSON. More cels do not slow the move.
    """
    if key in BUDGET:
        return int(BUDGET[key])
    for s in kept_specials(template):
        if s.get("clip") == key:
            return 28 if str(s.get("tier") or "") in ("super", "finisher") else 24
    clip = (template.get("clips") or {}).get(key) or {}
    frames = clip.get("frames") or []
    if len(frames) >= 4:
        return len(frames)
    return 8


def mode_for(key: str) -> str:
    if key in AIR_KEYS or key in ("thrown", "thrown_up"):
        return "air"
    if key in CROUCH_KEYS:
        return "crouch"
    if key in ("jump",):
        return "ground"
    if key in ("jump_forward", "jump_backward"):
        return "air"
    return "ground"


def action_for(template: dict, key: str) -> str:
    for s in kept_specials(template):
        if s.get("clip") == key:
            return (
                "%s. A %s attack. Startup, readable contact, recovery. "
                "Right-facing side view. One biped. No opponent. No scenery. No text."
                % (s.get("name", key), s.get("kind", "strike"))
            )
    base = ACTIONS.get(key, key.replace("_", " "))
    return base + " One biped with two arms and two legs. No opponent. No scenery. No text. No labels."


def build_queue(template: dict) -> tuple[list[str], list[str]]:
    specials = kept_specials(template)
    regular = [s["clip"] for s in specials if s.get("tier") == "regular"]
    supers = [s["clip"] for s in specials if s.get("tier") in ("super", "finisher")]
    play: list[str] = []
    for key in DIAGNOSTIC + PLAY + regular + supers[:1]:
        if key and key not in play and key not in INK_ONLY and key != "intro":
            play.append(key)
    full = list(play)
    for key in SHARED:
        if key not in full and key not in INK_ONLY and key != "intro":
            full.append(key)
    for s in specials:
        clip = s.get("clip")
        if clip and clip not in full and clip not in INK_ONLY:
            full.append(clip)
    return play, full
