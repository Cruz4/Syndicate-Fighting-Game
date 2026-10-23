"""Install ill Mask (base + Fire) fighter skeletons, briefs, and identity art."""
from __future__ import annotations

import json
import shutil
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
PACK = ROOT / "Characters" / "ChatGPT w Bible for characters and moveset" / "illMask_Chatgpt" / "IllMask_TwoInOne_Pack"
CHAT = ROOT / "Characters" / "ChatGPT w Bible for characters and moveset"
DOCS = ROOT / "docs"
FIGHTERS = ROOT / "game" / "data" / "fighters"
ASSETS = ROOT / "game" / "assets" / "fighters"
ROSTER = ROOT / "game" / "data" / "roster.json"
COMBOS = ROOT / "game" / "data" / "combo_routes.json"
GROUND = ROOT / "tools" / "ai_ground"

ORIGIN = (256, 430)
CANVAS = (512, 512)
IDLE_H = 320

BASE_NORMALS = {
    "5L": {"clip": "light_quick", "startup": 4, "active": 3, "recovery": 10, "level": "mid", "air": False, "cels": [2, 4], "tier": "L"},
    "5L2": {"clip": "light_b", "startup": 4, "active": 3, "recovery": 10, "level": "mid", "air": False, "cels": [2, 4], "tier": "L"},
    "5L3": {"clip": "light_c", "startup": 5, "active": 4, "recovery": 12, "level": "mid", "air": False, "cels": [2, 4], "tier": "L"},
    "5K": {"clip": "heavy_b", "startup": 7, "active": 4, "recovery": 14, "level": "mid", "air": False, "cels": [4, 7], "tier": "K"},
    "5H": {"clip": "heavy_normal", "startup": 10, "active": 5, "recovery": 16, "level": "mid", "air": False, "cels": [6, 10], "tier": "H"},
    "5M": {"clip": "elbow", "startup": 5, "active": 4, "recovery": 10, "level": "mid", "air": False, "cels": [3, 6], "tier": "M"},
    "2L": {"clip": "crouch_light", "startup": 4, "active": 3, "recovery": 10, "level": "low", "air": False, "cels": [2, 4], "tier": "L"},
    "2K": {"clip": "low_sweep", "startup": 8, "active": 4, "recovery": 16, "level": "low", "air": False, "cels": [4, 7], "tier": "K"},
    "2H": {"clip": "crouch_heavy", "startup": 10, "active": 4, "recovery": 18, "level": "mid", "air": False, "cels": [6, 10], "tier": "H"},
    "2M": {"clip": "uppercut", "startup": 7, "active": 4, "recovery": 18, "level": "mid", "air": False, "cels": [4, 8], "tier": "M"},
    "jL": {"clip": "air_l", "startup": 4, "active": 6, "recovery": 8, "level": "high", "air": True, "cels": [2, 4], "tier": "L"},
    "jM": {"clip": "air_m", "startup": 6, "active": 6, "recovery": 10, "level": "high", "air": True, "cels": [3, 6], "tier": "M"},
    "jH": {"clip": "air_h", "startup": 8, "active": 8, "recovery": 10, "level": "high", "air": True, "cels": [4, 8], "tier": "H"},
    "jK": {"clip": "air_k", "startup": 6, "active": 6, "recovery": 10, "level": "high", "air": True, "cels": [3, 6], "tier": "K"},
}

LOCO = [
    ("idle", True), ("intro", False), ("walk_forward", True), ("walk_backward", True),
    ("run", True), ("crouch", False), ("jump", False), ("dash", False), ("charge", True),
    ("teleport", False), ("counter_parry", False), ("air_parry", False),
]
GUARDS = [
    "stand_block", "crouch_block", "light_hit_reaction", "heavy_hit_reaction", "knockout",
    "grabbed", "thrown", "thrown_up", "parry_stun",
]
SYSTEM = ["chase", "crash", "throw", "exchange", "reflect", "surge"]
FAMILY = [
    "light_quick", "light_b", "light_c", "elbow", "heavy_b", "heavy_normal",
    "crouch_light", "low_sweep", "crouch_heavy", "uppercut", "air_l", "air_m", "air_h", "air_k",
]

BASE = {
    "id": "ill_mask",
    "name": "ill Mask",
    "identity": "Living surgical-mask loudmouth / rope-and-mic disruptor",
    "archetype": "Mid-Range Disruptor / Rope Control",
    "appearance": "Pink pleated mask body, black bandana, gold glasses, slim black limbs, boxing high-tops, one gold chain, one wired mic.",
    "stats": {"STR": 3, "SPD": 3, "DEF": 3, "TECH": 4},
    "form": "base",
    "form_base": "ill_mask",
    "form_alt": "ill_mask_fire",
    "selectable": True,
    "palettes": [
        ["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0],
        ["OLIVE", 0.28, 1.05, 1.0, 0.28, 0.22],
        ["MIDNIGHT", 0.72, 0.85, 0.82, 0.72, 0.30],
        ["GOLD MIC", 0.12, 1.05, 1.1, 0.12, 0.32],
    ],
    "style": {"name": "Mic Check", "steps": ["sick_cough", "yap", "overhead_mic"], "cost": 500},
    "specials": [
        {"clip": "sick_cough", "name": "Sick Cough", "command": "236L", "tier": "regular", "startup": 12, "active": 3, "recovery": 22, "kind": "projectile", "air_only": False, "tele_at": 12, "level": "mid", "dmg": 40, "cost": 0},
        {"clip": "overhead_mic", "name": "Overhead Mic", "command": "214H", "tier": "regular", "startup": 22, "active": 5, "recovery": 24, "kind": "strike", "air_only": False, "tele_at": 22, "level": "overhead", "dmg": 95, "cost": 0},
        {"clip": "yap", "name": "YAP!", "command": "236M", "tier": "regular", "startup": 16, "active": 5, "recovery": 24, "kind": "projectile", "air_only": False, "tele_at": 16, "level": "mid", "dmg": 65, "cost": 0},
        {"clip": "gold_rope_reel", "name": "Gold Rope Reel", "command": "63214H", "tier": "regular", "startup": 18, "active": 3, "recovery": 30, "kind": "grab", "air_only": False, "tele_at": 18, "level": "mid", "dmg": 100, "cost": 0},
        {"clip": "sole_check", "name": "Sole Check", "command": "214K", "tier": "regular", "startup": 14, "active": 4, "recovery": 22, "kind": "strike", "air_only": False, "tele_at": 14, "level": "low", "dmg": 70, "cost": 0},
        {"clip": "backstage_slip", "name": "Backstage Slip", "command": "22M", "tier": "regular", "startup": 8, "active": 0, "recovery": 16, "kind": "movement", "air_only": False, "tele_at": 8, "level": "mid", "dmg": 0, "cost": 0, "travel": 90},
        {"clip": "feedback_fever", "name": "Feedback Fever", "command": "236236L", "tier": "super", "startup": 12, "active": 10, "recovery": 28, "kind": "projectile", "air_only": False, "tele_at": 12, "level": "mid", "dmg": 150, "cost": 500},
        {"clip": "rope_a_dope", "name": "Rope-a-Dope", "command": "214214L", "tier": "super", "startup": 16, "active": 8, "recovery": 30, "kind": "strike", "air_only": False, "tele_at": 16, "level": "mid", "dmg": 170, "cost": 500},
        {"clip": "fever_break", "name": "FEVER BREAK", "command": "236236H", "tier": "finisher", "startup": 32, "active": 0, "recovery": 10, "kind": "transform", "air_only": False, "tele_at": 32, "level": "mid", "dmg": 0, "cost": 1000, "transform": "ill_mask_fire"},
    ],
    "fx": ["sick_cough_puff", "yap_wave", "feedback_ring", "fever_break_flare"],
    "extra": ["throw_left", "throw_up", "gold_rope_reel_left", "gold_rope_reel_up"],
    "combos": [
        {"name": "Mic Check One-Two", "route": "5L > 5L2 > 5L3 xx [Sick Cough]"},
        {"name": "Heavy Rotation", "route": "j.H > 5L > 5H xx [Overhead Mic]"},
        {"name": "Keep It Down", "route": "2L > 5M xx [Sole Check]"},
        {"name": "Hot Mic Climb", "route": "2M > jump-cancel > j.L > j.M > j.H"},
        {"name": "Personal Space", "route": "5L > 5M xx [YAP!]"},
        {"name": "Reel and Release", "route": "[Gold Rope Reel] + throw direction"},
        {"name": "Side-Stage Ambush", "route": "[Backstage Slip] > 5L > 5H xx [Sick Cough]"},
        {"name": "Feedback Check", "route": "2L > 5M xx SP-[Feedback Fever]"},
        {"name": "Gold Certified", "route": "5L > 5H xx SP-[Rope-a-Dope]"},
        {"name": "Fever Break Set", "route": "5L > 5H xx ULT-[FEVER BREAK]"},
    ],
}

FIRE = {
    "id": "ill_mask_fire",
    "name": "ill Mask (Fire)",
    "identity": "Living flame performer / elastic grappler. Same mind as ill Mask.",
    "archetype": "Elastic Pressure / Flame Grappler",
    "appearance": "Red/coral flame head and torso, soot-black vest, same bandana, glasses, chain and boxing boots. No microphone.",
    "stats": {"STR": 4, "SPD": 3, "DEF": 2, "TECH": 5},
    "form": "fire",
    "form_base": "ill_mask",
    "form_alt": "",
    "selectable": False,
    "hidden": True,
    "palettes": [
        ["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0],
        ["CYAN EDGE", 0.52, 1.1, 1.05, 0.52, 0.28],
        ["SOOT", 0.0, 0.55, 0.7, 0.0, 0.45],
        ["GOLD CROWN", 0.10, 1.05, 1.12, 0.12, 0.35],
    ],
    "style": {"name": "Pilot Light", "steps": ["stretch_furnace", "wick_whip", "furnace_rise"], "cost": 500},
    "specials": [
        {"clip": "firebreath", "name": "Firebreath", "command": "236L", "tier": "regular", "startup": 15, "active": 12, "recovery": 26, "kind": "projectile", "air_only": False, "tele_at": 15, "level": "mid", "dmg": 90, "cost": 0},
        {"clip": "stretch_furnace", "name": "Stretch Furnace", "command": "236H", "tier": "regular", "startup": 18, "active": 4, "recovery": 28, "kind": "strike", "air_only": False, "tele_at": 18, "level": "mid", "dmg": 100, "cost": 0},
        {"clip": "wick_whip", "name": "Wick Whip", "command": "214K", "tier": "regular", "startup": 16, "active": 5, "recovery": 25, "kind": "strike", "air_only": False, "tele_at": 16, "level": "low", "dmg": 80, "cost": 0},
        {"clip": "furnace_rise", "name": "Furnace Rise", "command": "623H", "tier": "regular", "startup": 10, "active": 7, "recovery": 30, "kind": "rising", "air_only": False, "tele_at": 10, "level": "mid", "dmg": 100, "cost": 0},
        {"clip": "flashmelt_step", "name": "Flashmelt Step", "command": "22M", "tier": "regular", "startup": 10, "active": 0, "recovery": 20, "kind": "movement", "air_only": False, "tele_at": 10, "level": "mid", "dmg": 0, "cost": 0, "travel": 110},
        {"clip": "hollow_head_clinch", "name": "Hollow-Head Clinch", "command": "63214H", "tier": "regular", "startup": 12, "active": 3, "recovery": 32, "kind": "grab", "air_only": False, "tele_at": 12, "level": "mid", "dmg": 120, "cost": 0},
        {"clip": "kiln_carousel", "name": "Kiln Carousel", "command": "236236L", "tier": "super", "startup": 14, "active": 12, "recovery": 30, "kind": "strike", "air_only": False, "tele_at": 14, "level": "mid", "dmg": 180, "cost": 500},
        {"clip": "chimney_choir", "name": "Chimney Choir", "command": "214214L", "tier": "super", "startup": 20, "active": 9, "recovery": 32, "kind": "projectile", "air_only": False, "tele_at": 20, "level": "mid", "dmg": 160, "cost": 500},
        {"clip": "last_ember", "name": "LAST EMBER", "command": "236236H", "tier": "finisher", "startup": 24, "active": 6, "recovery": 36, "kind": "cashout", "air_only": False, "tele_at": 24, "level": "mid", "dmg": 220, "cost": 0, "cashout": True},
    ],
    "fx": ["firebreath_cone", "stretch_furnace_edge", "chimney_pillar", "last_ember_burst"],
    "extra": ["throw_left", "throw_up", "hollow_head_clinch_left", "hollow_head_clinch_up", "revert_to_base"],
    "combos": [
        {"name": "Pilot to Piston", "route": "5L > 5L2 > 5L3 xx [Stretch Furnace]"},
        {"name": "Redline Breath", "route": "j.M > 5L > 5M xx [Firebreath]"},
        {"name": "Wick at the Ankles", "route": "2L > 5M xx [Wick Whip]"},
        {"name": "Furnace Ladder", "route": "2H xx [Furnace Rise] > j.L > j.H"},
        {"name": "Pilot-Light Climb", "route": "2M > jump-cancel > j.L > j.K"},
        {"name": "Empty Head, Full Heat", "route": "[Hollow-Head Clinch]"},
        {"name": "Melt Around", "route": "[Flashmelt Step] > 2L xx [Wick Whip]"},
        {"name": "Kiln Turn", "route": "5L > 5H xx SP-[Kiln Carousel]"},
        {"name": "Chimney Setup", "route": "2L > 5H xx SP-[Chimney Choir]"},
        {"name": "Last Word in Ash", "route": "5L > 5H xx ULT-[LAST EMBER]"},
    ],
}


def empty_clip(loop: bool = False) -> dict:
    return {"frames": [], "ticks": [], "loop": loop, "total": 0, "boxes": []}


def idle_clip(fid: str) -> dict:
    path = f"res://assets/fighters/{fid}/idle/00.png"
    return {
        "frames": [path],
        "ticks": [22],
        "loop": True,
        "total": 22,
        "boxes": [{"bbox": [-80, 10, 80, 320], "core": [-56, 10, 56, 320], "front": [60, 80, 80, 200], "top": [-10, 300, 10, 320]}],
    }


def place_identity(src: Path, dest: Path) -> None:
    dest.parent.mkdir(parents=True, exist_ok=True)
    im = Image.open(src).convert("RGBA")
    # Fit the visible sprite into 320px idle height, feet on origin.
    bbox = im.getbbox()
    if bbox is None:
        canvas = Image.new("RGBA", CANVAS, (0, 0, 0, 0))
        canvas.save(dest)
        return
    crop = im.crop(bbox)
    h = crop.height
    w = crop.width
    scale = IDLE_H / max(h, 1)
    if w * scale > 420:
        scale = 420 / w
    nw = max(1, int(round(w * scale)))
    nh = max(1, int(round(h * scale)))
    crop = crop.resize((nw, nh), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", CANVAS, (0, 0, 0, 0))
    x = ORIGIN[0] - nw // 2
    y = ORIGIN[1] - nh
    canvas.paste(crop, (x, y), crop)
    canvas.save(dest)


def build_fighter(spec: dict) -> dict:
    fid = spec["id"]
    clips: dict = {}
    for name, loop in LOCO:
        clips[name] = idle_clip(fid) if name == "idle" else empty_clip(loop)
    for name in GUARDS + SYSTEM + FAMILY + spec["extra"]:
        clips[name] = empty_clip(name in ("stand_block", "crouch_block"))
    for s in spec["specials"]:
        clips.setdefault(s["clip"], empty_clip(False))
    fx = {name: empty_clip(False) for name in spec["fx"]}
    return {
        "id": fid,
        "name": spec["name"],
        "identity": spec["identity"],
        "archetype": spec["archetype"],
        "appearance": spec["appearance"],
        "stats": spec["stats"],
        "canvas": list(CANVAS),
        "origin": list(ORIGIN),
        "scale": 1.0,
        "idle_top": IDLE_H,
        "form": spec["form"],
        "form_base": spec["form_base"],
        "form_alt": spec.get("form_alt", ""),
        "selectable": spec.get("selectable", True),
        "hidden": spec.get("hidden", False),
        "clips": clips,
        "specials": spec["specials"],
        "normals": BASE_NORMALS,
        "fx": fx,
        "style": spec["style"],
        "palettes": spec["palettes"],
        "portrait": {"file": f"res://assets/fighters/{fid}/portrait.png"},
    }


def save_json(path: Path, data) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")


def copy_text(src: Path, dest: Path) -> None:
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_text(src.read_text(encoding="utf-8"), encoding="utf-8")


def main() -> None:
    if not PACK.is_dir():
        raise SystemExit(f"missing pack: {PACK}")

    id_base = PACK / "identity_art" / "ill_mask_identity.png"
    id_fire = PACK / "identity_art" / "ill_mask_fire_identity.png"
    for spec, src in ((BASE, id_base), (FIRE, id_fire)):
        fid = spec["id"]
        idle = ASSETS / fid / "idle" / "00.png"
        portrait = ASSETS / fid / "portrait.png"
        place_identity(src, idle)
        shutil.copy2(idle, portrait)
        dest_ground = GROUND / f"{fid}_identity.png"
        GROUND.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src, dest_ground)
        raw = build_fighter(spec)
        save_json(FIGHTERS / f"{fid}.json", raw)

    roster = json.loads(ROSTER.read_text(encoding="utf-8"))
    by_id = {r.get("id"): r for r in roster}
    by_id["ill_mask"] = {
        "id": "ill_mask",
        "name": "ill Mask",
        "archetype": BASE["archetype"],
        "stats": BASE["stats"],
        "clips": len(build_fighter(BASE)["clips"]),
        "specials": 9,
        "fx": 4,
        "form_alt": "ill_mask_fire",
    }
    by_id["ill_mask_fire"] = {
        "id": "ill_mask_fire",
        "name": "ill Mask (Fire)",
        "archetype": FIRE["archetype"],
        "stats": FIRE["stats"],
        "clips": len(build_fighter(FIRE)["clips"]),
        "specials": 9,
        "fx": 4,
        "hidden": True,
        "selectable": False,
        "form_of": "ill_mask",
    }
    ordered = [r for r in roster if r.get("id") not in ("ill_mask", "ill_mask_fire")]
    ordered.append(by_id["ill_mask"])
    ordered.append(by_id["ill_mask_fire"])
    save_json(ROSTER, ordered)

    combos = json.loads(COMBOS.read_text(encoding="utf-8"))
    combos["ill_mask"] = BASE["combos"]
    combos["ill_mask_fire"] = FIRE["combos"]
    save_json(COMBOS, combos)

    copy_text(PACK / "sprite_briefs" / "21_ill_mask.md", CHAT / "sprite_briefs" / "21_ill_mask.md")
    copy_text(PACK / "sprite_briefs" / "21_ill_mask_fire.md", CHAT / "sprite_briefs" / "21_ill_mask_fire.md")
    copy_text(PACK / "ILL_MASK_TRANSFORMATION.md", CHAT / "ILL_MASK_TRANSFORMATION.md")
    copy_text(PACK / "sprite_briefs" / "21_ill_mask.md", DOCS / "sprite_briefs" / "21_ill_mask.md")
    copy_text(PACK / "sprite_briefs" / "21_ill_mask_fire.md", DOCS / "sprite_briefs" / "21_ill_mask_fire.md")
    copy_text(PACK / "ILL_MASK_TRANSFORMATION.md", DOCS / "ILL_MASK_TRANSFORMATION.md")
    print("installed ill_mask + ill_mask_fire")


if __name__ == "__main__":
    main()
