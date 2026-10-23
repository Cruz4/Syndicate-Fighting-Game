"""What to draw for each clip of an existing roster fighter.

Everything comes from the fighter's own sprite brief (sprite_briefs/NN_<id>.md), the live
fighter JSON (timings, tiers) and the shared catalog. Nothing here changes combat numbers.
"""
from __future__ import annotations

import json
import re
from pathlib import Path

import catalog
from paths import FIGHTERS, ROOT

BRIEF_DIRS = [
    ROOT / "Characters" / "ChatGPT w Bible for characters and moveset" / "sprite_briefs",
    ROOT / "docs" / "sprite_briefs",
]

SLOT_CLIP = {
    "5L": "light_quick", "5L2": "light_b", "5L3": "light_c", "5M": "elbow", "5K": "heavy_b",
    "5H": "heavy_normal", "2L": "crouch_light", "2K": "low_sweep", "2H": "crouch_heavy",
    "2M": "uppercut", "j.L": "air_l", "j.M": "air_m", "j.H": "air_h", "j.K": "air_k",
}

# Clips that are not drawn: the legacy pack clip is only a reference.
SKIP = {"aerial_attack"}

LOOPING = {"idle", "walk_forward", "walk_backward", "run", "stand_block", "crouch_block", "air_tumble", "select", "charge"}
PRONE = {"knockout"}
AIR_CLIPS = {
    "air_l", "air_m", "air_h", "air_k", "air_hit_light", "air_hit_heavy", "air_tumble",
    "thrown", "thrown_up", "grabbed", "air_parry",
}
# Per-cel mode for the neutral and directional jumps: g = feet planted on the floor line,
# c = body centre pinned (the engine raises the sprite with the fighter).
JUMP_MODES = {
    "jump": "gccc" + "gg",
    "jump_forward": "g" + "c" * 10 + "ggg",
    "jump_backward": "g" + "c" * 10 + "ggg",
}

JUMP_ARC = {
    "jump_forward": (
        "Forward diagonal jump (up plus forward), exactly 14 cels, every cel a different drawing, the character "
        "always facing RIGHT. Cels 1-3: takeoff and rise, torso and head leaning FORWARD over the front foot, "
        "arms forward, both legs trailing BEHIND the body with knees bent, each cel higher than the last. "
        "Cel 4: tuck, knees pulled to the chest, chin down. Cels 5-8: one full 360 degree FRONT FLIP drawn as four "
        "poses about 90 degrees apart, head diving forward and down, upside-down tuck, coming back up the far "
        "side, nearly upright. Cel 9: open out, body unfolds, legs swing down. Cels 10-11: falling, legs reaching "
        "for the floor. Cel 12: landing contact, legs extended slightly forward of the body and torso leaning "
        "slightly BACK to brake. Cel 13: landing compression, knees bent deep. Cel 14: recover to the standing guard."
    ),
    "jump_backward": (
        "Backward diagonal jump (up plus back), exactly 14 cels, every cel a different drawing, the character "
        "ALWAYS FACING RIGHT toward the opponent even while moving left. Cels 1-3: takeoff and rise, torso and head "
        "leaning BACK away from the opponent, hips pushed back, both legs thrown FORWARD in front of the body. "
        "Cel 4: tuck, knees to the chest. Cels 5-8: one full 360 degree BACKFLIP drawn as four poses about 90 "
        "degrees apart, head going back and down, upside-down tuck, coming back up the far side, nearly upright. "
        "Cel 9: open out facing the opponent again, legs reaching down. Cels 10-11: falling, torso still back, "
        "legs forward and reaching down. Cel 12: landing contact, legs forward, torso back, a braced skid. "
        "Cel 13: landing compression, knees bent deep. Cel 14: recover to the standing guard."
    ),
}

EXTRA_ACTIONS = {
    "jump": (
        "Neutral straight-up jump in exactly 6 cels, each a different drawing. Cel 1: crouch load, knees bent, "
        "feet planted. Cel 2: takeoff, body stretching up, feet just leaving the floor. Cel 3: apex, knees "
        "tucked, feet well off the floor. Cel 4: descending, legs reaching down. Cel 5: landing contact, deep "
        "compression, knees bent, feet planted. Cel 6: recover to the standing guard, feet planted."
    ),
    "intro": (
        "Round-start intro pose and taunt. Short and confident: a signature showboat gesture that fits this "
        "character, then settling toward the guard. Feet planted. No opponent."
    ),
    "select": (
        "Character-select showcase loop. Same fighter, slightly more posed for the camera than idle: a proud "
        "signature stance with small living motion, loops cleanly. Feet planted."
    ),
}


def brief_path(fid: str) -> Path | None:
    for folder in BRIEF_DIRS:
        if not folder.is_dir():
            continue
        for p in sorted(folder.glob("*_%s.md" % fid)):
            return p
    return None


def load_fighter(fid: str) -> dict:
    return json.loads((FIGHTERS / ("%s.json" % fid)).read_text(encoding="utf-8"))


def _cells(row: str) -> list[str]:
    return [c.strip() for c in row.strip().strip("|").split("|")]


def parse_brief(fid: str, doc: dict) -> dict:
    """Returns {"master": str, "lock": str, "pose": {clip: text}, "action": {clip: text}}."""
    path = brief_path(fid)
    out = {"master": "", "lock": "", "pose": {}, "action": {}}
    if not path:
        return out
    text = path.read_text(encoding="utf-8")
    m = re.search(r"```text\n(.*?)```", text, re.S)
    if m:
        out["master"] = " ".join(m.group(1).split())
    lock = re.search(r"## Character lock.*?\n(.*?)\n---", text, re.S)
    if lock:
        out["lock"] = "\n".join(
            ln.strip("- ").strip() for ln in lock.group(1).splitlines()
            if ln.startswith("- ") and not ln.lower().startswith(("- **reference", "- **stats"))
        )
    names = {str(s.get("name", "")).lower(): str(s.get("clip", "")) for s in doc.get("specials", [])}
    for line in text.splitlines():
        if line.startswith("|"):
            cells = _cells(line)
            if len(cells) < 3:
                continue
            clip = ""
            for c in cells[:4]:
                mm = re.fullmatch(r"`([a-z0-9_]+)`", c)
                if mm:
                    clip = mm.group(1)
                    break
            if clip and clip in doc.get("clips", {}) or clip in ("intro", "select"):
                pose = cells[-1]
                if pose and not pose.startswith("---"):
                    out["pose"][clip] = re.sub(r"\*\*", "", pose)
            continue
        mm = re.match(r"^- \*\*(.+?)(?:\s*\((\d+)\))?:\*\*\s*`(.+)`\s*$", line)
        if not mm:
            continue
        label, _, body = mm.group(1), mm.group(2), mm.group(3)
        if label.lower().startswith("j.l"):
            for key in ("air_l", "air_m", "air_h", "air_k"):
                out["action"].setdefault(key, body)
            continue
        if "/" in label:
            clipname = label.split("/")[-1].strip()
            slot = label.split("/")[0].strip()
            clip = clipname if clipname in doc.get("clips", {}) else SLOT_CLIP.get(slot, "")
            if not clip:
                clip = SLOT_CLIP.get(clipname, "")
        else:
            lab = label.strip()
            if lab in SLOT_CLIP:
                clip = SLOT_CLIP[lab]
            elif lab.lower() in names:
                clip = names[lab.lower()]
            elif lab in doc.get("clips", {}):
                clip = lab
            elif lab.replace(" ", "_").lower() in doc.get("clips", {}):
                clip = lab.replace(" ", "_").lower()
            else:
                clip = ""
        if clip:
            out["action"][clip] = body
    return out


def clip_list(doc: dict) -> list[str]:
    keys = [k for k in doc.get("clips", {}) if k not in SKIP]
    for k in ("intro", "select", "jump_forward", "jump_backward"):
        if k not in keys:
            keys.append(k)
    return keys


def cel_count(doc: dict, key: str) -> int:
    if key in catalog.BUDGET:
        return int(catalog.BUDGET[key])
    if key == "intro":
        return 6
    for s in doc.get("specials", []):
        if s.get("clip") == key:
            return 24 if str(s.get("tier")) in ("super", "finisher") else 20
    prev = (doc.get("clips", {}).get(key) or {}).get("frames") or []
    return max(len(prev), 8)


def mode_for(key: str) -> str:
    if key in AIR_CLIPS:
        return "air"
    if key in PRONE:
        return "prone"
    return "ground"


def timing_for(doc: dict, key: str):
    """(startup, active, total) of the move that plays this clip, or None."""
    for slot, n in (doc.get("normals") or {}).items():
        if n.get("clip") == key:
            su, ac, rc = int(n.get("startup", 5)), int(n.get("active", 3)), int(n.get("recovery", 10))
            return su, ac, su + ac + rc
    for s in doc.get("specials", []):
        if s.get("clip") == key:
            su, ac, rc = int(s.get("startup", 5)), int(s.get("active", 0)), int(s.get("recovery", 10))
            if ac > 0:
                return su, ac, su + ac + rc
    return None


def windows(n: int, timing) -> tuple[int, int] | None:
    """0-based (first_active_cel, last_active_cel) for n cels, same maths the engine uses."""
    if not timing:
        return None
    su, ac, total = timing
    total = max(total, 1)
    lo = min(max(int(su * n / total), 1), n - 2)
    hi = max(lo, -(-((su + ac) * n) // total) - 1)
    hi = min(hi, n - 2)
    return lo, hi


def action_text(doc: dict, brief: dict, key: str) -> str:
    parts = []
    if key == "jump":
        return EXTRA_ACTIONS["jump"]
    if key in JUMP_ARC:
        return JUMP_ARC[key]
    if key in EXTRA_ACTIONS and key not in brief["action"]:
        parts.append(EXTRA_ACTIONS[key])
    pose = brief["pose"].get(key, "")
    act = brief["action"].get(key, "")
    if pose:
        parts.append(pose)
    if act and act != pose:
        parts.append(act)
    if not parts:
        parts.append(catalog.ACTIONS.get(key, key.replace("_", " ")))
    if key in catalog.ACTIONS and key not in ("jump",) and not (pose or act):
        pass
    return " ".join(parts)


def desc_for(doc: dict, key: str) -> str:
    return str((doc.get("clips", {}).get(key) or {}).get("desc", ""))
