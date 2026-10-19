"""Live roster + moveset catalog for Sprite Studio.

Merges the animation-bible skeleton, each fighter JSON, sprite-brief notes,
and local drafts. Extra / unknown clips stay visible so the same engine can
author fighters that are not in the Syndicate roster yet.
"""
from __future__ import annotations

import json
import os
import re
from datetime import datetime, timezone
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
GAME = ROOT / "game"
FIGHTERS = GAME / "data" / "fighters"
ASSETS = GAME / "assets" / "fighters"
ROSTER_PATH = GAME / "data" / "roster.json"
COMBOS_PATH = GAME / "data" / "combo_routes.json"
BRIEFS = ROOT / "docs" / "sprite_briefs"
SCHEMA = HERE / "schema" / "templates.json"
WORK = HERE / "workspace"
CUSTOM = WORK / "_custom"
SESSION_PATH = WORK / "session.json"
LIVE_PATH = GAME / "data" / "studio_live.json"
ALLOWED_CANVAS = (256, 384, 512, 640, 768, 1024)

# [name, hue_shift, sat_mul, val_mul, neutral_hue, neutral_amt] — mirrors game/scripts/view/palettes.gd
PALETTES = {
    "byte_brawler": [["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0], ["INFERNO", 0.42, 1.05, 1.0, 0.0, 0.0], ["TOXIC", -0.27, 1.0, 1.0, 0.0, 0.0], ["MIDNIGHT", 0.18, 0.9, 0.85, 0.72, 0.25]],
    "iron_bastion": [["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0], ["ARCTIC", 0.0, 1.0, 1.1, 0.58, 0.55], ["CRIMSON", 0.0, 1.0, 1.0, 0.0, 0.6], ["DESERT", 0.0, 1.0, 1.15, 0.10, 0.5]],
    "sauce_boss": [["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0], ["GREEN LINE", 0.33, 1.0, 1.0, 0.33, 0.25], ["BLUE PLATE", 0.62, 1.0, 1.0, 0.60, 0.28], ["NIGHT SHIFT", 0.83, 1.0, 0.95, 0.80, 0.32]],
    "nocturne": [["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0], ["FROST", 0.55, 0.9, 1.05, 0.58, 0.30], ["VENOM", 0.33, 1.0, 1.0, 0.33, 0.28], ["GILDED", 0.12, 0.85, 1.1, 0.12, 0.30]],
    "silent_verse": [["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0], ["INDIGO", 0.0, 1.0, 1.0, 0.66, 0.50], ["JADE", 0.0, 1.0, 1.0, 0.42, 0.45], ["EMBER", 0.0, 1.0, 1.0, 0.02, 0.50]],
    "tidal_captain": [["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0], ["DEEP SEA", 0.58, 1.0, 1.0, 0.58, 0.18], ["KELP", 0.33, 1.0, 1.0, 0.33, 0.20], ["VIOLET TIDE", 0.78, 1.0, 1.0, 0.78, 0.22]],
    "commodious_spells": [["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0], ["EMERALD", 0.60, 1.0, 1.15, 0.36, 0.50], ["CRIMSON", 0.25, 1.05, 1.15, 0.0, 0.55], ["AZURE", -0.20, 1.0, 1.15, 0.58, 0.50]],
    "mudjaw": [["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0], ["BAYOU", 0.28, 1.05, 1.0, 0.28, 0.22], ["NIGHT", 0.72, 0.9, 0.85, 0.72, 0.28], ["RUST", 0.05, 1.1, 1.05, 0.04, 0.30]],
    "chrome_fang": [["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0], ["CYAN", 0.48, 1.0, 1.1, 0.52, 0.40], ["BLOOD", 0.0, 1.05, 1.0, 0.0, 0.45], ["VOID", 0.72, 0.7, 0.75, 0.72, 0.35]],
    "ampstorm": [["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0], ["PURPLE HAZE", 0.78, 1.1, 1.05, 0.78, 0.28], ["GOLD", 0.12, 1.0, 1.1, 0.12, 0.30], ["BLACKOUT", 0.0, 0.4, 0.7, 0.0, 0.22]],
    "gold_jackal": [["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0], ["BLACK SUIT", 0.0, 0.6, 0.7, 0.0, 0.55], ["ROSE", 0.92, 1.0, 1.05, 0.92, 0.35], ["EMERALD", 0.36, 1.0, 1.05, 0.36, 0.32]],
    "redline": [["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0], ["HOT", 0.0, 1.1, 1.05, 0.02, 0.28], ["ACID", 0.32, 1.1, 1.05, 0.32, 0.25], ["NIGHT RACE", 0.72, 0.85, 0.85, 0.72, 0.30]],
    "pink_noir": [["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0], ["IVORY", 0.0, 0.3, 1.15, 0.1, 0.4], ["MIDNIGHT", 0.66, 0.8, 0.85, 0.66, 0.35], ["GOLD LEAF", 0.12, 1.0, 1.1, 0.12, 0.32]],
    "candy_crash": [["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0], ["LIME", 0.32, 1.15, 1.05, 0.32, 0.22], ["BLUE RAVE", 0.58, 1.1, 1.05, 0.58, 0.25], ["BLACKOUT", 0.82, 0.7, 0.8, 0.82, 0.28]],
    "bass_knuckle": [["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0], ["MAGENTA", 0.86, 1.1, 1.05, 0.86, 0.25], ["ICE", 0.55, 0.9, 1.1, 0.55, 0.28], ["GOLD", 0.12, 1.0, 1.1, 0.12, 0.28]],
    "iron_empress": [["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0], ["OBSIDIAN", 0.0, 0.5, 0.7, 0.0, 0.5], ["ROYAL", 0.78, 0.9, 1.0, 0.78, 0.4], ["GOLDEN", 0.12, 1.05, 1.1, 0.12, 0.45]],
    "razor_veil": [["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0], ["GOLD", 0.12, 1.05, 1.1, 0.12, 0.32], ["ICE", 0.55, 0.85, 1.1, 0.55, 0.30], ["NOIR", 0.0, 0.4, 0.7, 0.0, 0.4]],
    "bass_riot": [["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0], ["VIOLET", 0.78, 1.1, 1.05, 0.78, 0.28], ["CYAN", 0.52, 1.1, 1.1, 0.52, 0.25], ["GOLD", 0.12, 1.0, 1.1, 0.12, 0.28]],
    "algorithm": [["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0], ["MAGENTA", 0.86, 1.15, 1.1, 0.86, 0.35], ["GOLD", 0.12, 1.05, 1.15, 0.12, 0.35], ["REDSHIFT", 0.0, 1.1, 1.05, 0.0, 0.4]],
    "inkwraith": [["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0], ["ULTRA", 0.72, 1.2, 1.1, 0.72, 0.3], ["TOXIC", 0.32, 1.15, 1.05, 0.32, 0.28], ["BLOOD", 0.0, 1.1, 1.0, 0.0, 0.32]],
}
DEFAULT_PALETTE = [
    ["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0],
    ["VERDANT", 0.30, 1.0, 1.0, 0.30, 0.25],
    ["EMBER", -0.22, 1.1, 1.0, 0.0, 0.30],
    ["ARCTIC", 0.55, 1.0, 1.0, 0.58, 0.30],
]


def normalize_palettes(rows) -> list:
    out = []
    for i in range(4):
        src = rows[i] if isinstance(rows, list) and i < len(rows) else None
        if isinstance(src, (list, tuple)) and len(src) >= 6:
            out.append([
                str(src[0] or f"ALT {i + 1}"),
                float(src[1] or 0),
                float(src[2] if src[2] not in (None, "") else 1),
                float(src[3] if src[3] not in (None, "") else 1),
                float(src[4] or 0),
                float(src[5] or 0),
            ])
        else:
            out.append(list(DEFAULT_PALETTE[i]))
    return out


def resolve_palettes(fid: str, raw=None, manifest=None) -> list:
    manifest = manifest if manifest is not None else load_manifest(fid)
    raw = raw if raw is not None else load_fighter_raw(fid)
    if manifest.get("palettes"):
        return normalize_palettes(manifest["palettes"])
    if raw.get("palettes"):
        return normalize_palettes(raw["palettes"])
    return normalize_palettes(PALETTES.get(fid, DEFAULT_PALETTE))

LOCO = {"idle", "intro", "walk_forward", "walk_backward", "run", "crouch", "jump", "dash", "charge", "teleport", "counter_parry"}
GUARDS = {"stand_block", "crouch_block", "light_hit_reaction", "heavy_hit_reaction", "knockout"}
SYSTEM = {"chase", "crash", "exchange", "reflect", "surge"}


def load_json(path: Path, default=None):
    if not path.is_file():
        return default
    with path.open("r", encoding="utf-8") as f:
        return json.load(f)


def save_json(path: Path, data) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(path.suffix + ".tmp")
    with tmp.open("w", encoding="utf-8") as f:
        json.dump(data, f, indent=1, ensure_ascii=False)
        f.write("\n")
    tmp.replace(path)


def touch_live(fighters=None, extra=None) -> dict:
    """Bump the stamp Godot watches after a push into game files."""
    prev = load_json(LIVE_PATH, {}) or {}
    ids: list[str] = []
    for fighter in fighters or []:
        name = str(fighter or "").strip()
        if name and name not in ids:
            ids.append(name)
    payload = {
        "gen": int(prev.get("gen", 0) or 0) + 1,
        "at": datetime.now(timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z"),
        "fighters": ids,
        "root": str(ROOT),
    }
    if extra:
        payload.update(extra)
    save_json(LIVE_PATH, payload)
    save_json(WORK / "live.json", payload)
    return payload


def live_status() -> dict:
    data = load_json(LIVE_PATH, {}) or {}
    return {
        "gen": int(data.get("gen", 0) or 0),
        "at": data.get("at") or "",
        "fighters": list(data.get("fighters") or []),
        "root": str(data.get("root") or ROOT),
    }


def templates() -> dict:
    return load_json(SCHEMA, {})


def budget_for(cls: str, tmpl: dict | None = None) -> int:
    tmpl = tmpl or templates()
    return int(tmpl.get("budgets", {}).get(cls, 8))


def snake(name: str) -> str:
    s = re.sub(r"[^A-Za-z0-9]+", "_", name.strip())
    s = re.sub(r"(?<=[a-z0-9])(?=[A-Z])", "_", s)
    return re.sub(r"_+", "_", s).strip("_").lower()


def natural_key(p: str):
    return [int(t) if t.isdigit() else t.lower() for t in re.split(r"(\d+)", os.path.basename(p))]


def game_clip_dir(fid: str, clip: str, kind: str = "clip") -> Path:
    if kind == "fx":
        return ASSETS / fid / "fx" / clip
    return ASSETS / fid / clip


def draft_clip_dir(fid: str, clip: str, kind: str = "clip") -> Path:
    if kind == "fx":
        return WORK / fid / "fx" / clip
    return WORK / fid / clip


def manifest_path(fid: str) -> Path:
    return WORK / fid / "manifest.json"


def load_manifest(fid: str) -> dict:
    m = load_json(manifest_path(fid), {}) or {}
    m.setdefault("clips", {})
    m.setdefault("fx", {})
    m.setdefault("params", {})
    return m


def save_manifest(fid: str, data: dict) -> None:
    save_json(manifest_path(fid), data)


def normalize_session(data=None) -> dict:
    data = dict(data or {})
    try:
        speed = float(data.get("speed") or 1)
    except (TypeError, ValueError):
        speed = 1.0
    try:
        alt = int(data.get("alt") or 0)
    except (TypeError, ValueError):
        alt = 0
    views = {}
    raw_views = data.get("views") if isinstance(data.get("views"), dict) else {}
    for fid, view in raw_views.items():
        if not isinstance(view, dict):
            continue
        key = str(fid or "").strip()
        if not key:
            continue
        try:
            cel = int(view.get("cel") or 0)
        except (TypeError, ValueError):
            cel = 0
        views[key] = {
            "clipId": str(view.get("clipId") or view.get("clip") or ""),
            "kind": str(view.get("kind") or "clip"),
            "cel": max(0, cel),
        }
    return {
        "name": str(data.get("name") or "Studio session"),
        "canvas": 512,
        "fighter": str(data.get("fighter") or ""),
        "clip": str(data.get("clip") or ""),
        "kind": str(data.get("kind") or "clip"),
        "loop": bool(data.get("loop", True)),
        "speed": max(0.1, min(4.0, speed)),
        "alt": max(0, min(3, alt)),
        "views": views,
    }


def load_session() -> dict:
    return normalize_session(load_json(SESSION_PATH, {}) or {})


def save_session(data) -> dict:
    sess = normalize_session({**load_session(), **(data or {})})
    save_json(SESSION_PATH, sess)
    return sess


def session_canvas() -> int:
    return int(load_session().get("canvas") or 512)


def fighter_json_path(fid: str) -> Path:
    custom = CUSTOM / fid / "character.json"
    if custom.is_file() and not (FIGHTERS / f"{fid}.json").is_file():
        return custom
    return FIGHTERS / f"{fid}.json"


def load_fighter_raw(fid: str) -> dict:
    return load_json(fighter_json_path(fid), {}) or {}


def load_combos() -> dict:
    return load_json(COMBOS_PATH, {}) or {}


def load_roster() -> list:
    rows = load_json(ROSTER_PATH, []) or []
    seen = {r.get("id") for r in rows}
    if CUSTOM.is_dir():
        for p in CUSTOM.iterdir():
            if not p.is_dir():
                continue
            cj = p / "character.json"
            if not cj.is_file() or p.name in seen:
                continue
            raw = load_json(cj, {}) or {}
            rows.append({
                "id": raw.get("id", p.name),
                "name": raw.get("name", p.name),
                "archetype": raw.get("archetype"),
                "stats": raw.get("stats", {}),
                "custom": True,
            })
    return rows


def _count_pngs(folder: Path) -> int:
    if not folder.is_dir():
        return 0
    return len([p for p in folder.iterdir() if p.suffix.lower() == ".png"])


def _resolve_game_frames(fid: str, clip: str, kind: str, raw_clip: dict | None) -> list[str]:
    frames = []
    if raw_clip:
        for p in raw_clip.get("frames", []):
            name = os.path.basename(str(p))
            frames.append(name)
    if frames:
        folder = game_clip_dir(fid, clip, kind)
        existing = [n for n in frames if (folder / n).is_file()]
        if existing:
            return existing
    folder = game_clip_dir(fid, clip, kind)
    if folder.is_dir():
        return [p.name for p in sorted(folder.glob("*.png"), key=lambda x: natural_key(x.name))]
    return []


def _ticks_of(raw_clip: dict | None, n: int, loop: bool) -> list[int]:
    if not raw_clip:
        return ([8] * n) if loop else ([3] * max(n - 1, 0) + ([8] if n else []))
    tk = raw_clip.get("ticks", [])
    if isinstance(tk, (int, float)):
        return [max(1, int(tk))] * n
    out = [max(1, int(t)) for t in tk]
    if len(out) < n:
        pad = out[-1] if out else (8 if loop else 3)
        out.extend([pad] * (n - len(out)))
    return out[:n]


def _brief_notes(fid: str) -> dict[str, str]:
    notes = {}
    if not BRIEFS.is_dir():
        return notes
    hit = None
    for p in BRIEFS.glob("*.md"):
        if p.name == "README.md":
            continue
        if fid in p.stem:
            hit = p
            break
    if hit is None:
        return notes
    text = hit.read_text(encoding="utf-8", errors="ignore")
    for m in re.finditer(r"\|\s*`([a-z0-9_]+)`\s*\|[^|\n]*\|\s*([^|\n]+)", text):
        notes[m.group(1)] = m.group(2).strip()
    for m in re.finditer(r"\|\s*\*\*[^*]+\*\*\s*\|\s*`([a-z0-9_]+)`\s*\|[^|\n]+\|[^|\n]+\|[^|\n]*\|\s*([^|\n]+)", text):
        notes[m.group(1)] = m.group(2).strip()
    return notes


def _slot_base(slot: dict, tmpl: dict) -> dict:
    cls = slot.get("class", "quick")
    return {
        "id": slot["id"],
        "kind": slot.get("kind", "clip"),
        "label": slot.get("label", slot["id"].replace("_", " ").title()),
        "input": slot.get("input", ""),
        "command": slot.get("command", ""),
        "budget": int(slot.get("budget") or budget_for(cls, tmpl)),
        "class": cls,
        "loop": bool(slot.get("loop", False)),
        "level": slot.get("level", ""),
        "tier": slot.get("tier", ""),
        "move_kind": slot.get("move_kind", ""),
        "startup": slot.get("startup"),
        "active": slot.get("active"),
        "recovery": slot.get("recovery"),
        "air_only": bool(slot.get("air_only", False)),
        "desc": slot.get("desc", ""),
        "params": {},
        "cels": 0,
        "filled": False,
        "draft": False,
        "dirty": False,
        "missing_files": 0,
        "total_ticks": 0,
        "speed": 1.0,
    }


def _apply_live(slot: dict, fid: str, raw: dict, manifest: dict, notes: dict) -> dict:
    clip = slot["id"]
    kind = slot.get("kind", "clip")
    bucket = "fx" if kind == "fx" else "clips"
    raw_clip = (raw.get("fx" if kind == "fx" else "clips") or {}).get(clip)
    draft = (manifest.get("fx" if kind == "fx" else "clips") or {}).get(clip)

    if draft is not None and "frames" in draft:
        frames = draft.get("frames") or []
        slot["cels"] = len(frames)
        slot["filled"] = slot["cels"] > 0
        slot["draft"] = True
        slot["dirty"] = bool(draft.get("dirty", True))
        slot["loop"] = bool(draft.get("loop", slot["loop"]))
        slot["total_ticks"] = int(sum(int(f.get("ticks", 3)) for f in frames))
        if draft.get("desc"):
            slot["desc"] = draft["desc"]
        slot["params"] = draft.get("params") or {}
        slot["speed"] = float(draft.get("speed", 1.0))
        if draft.get("startup") is not None:
            slot["startup"] = draft["startup"]
        if draft.get("active") is not None:
            slot["active"] = draft["active"]
        if draft.get("recovery") is not None:
            slot["recovery"] = draft["recovery"]
        if draft.get("command"):
            slot["command"] = draft["command"]
        if draft.get("budget"):
            slot["budget"] = int(draft["budget"])
    elif raw_clip:
        frames = _resolve_game_frames(fid, clip, kind, raw_clip)
        expected = list(raw_clip.get("frames") or [])
        slot["cels"] = len(frames)
        slot["filled"] = slot["cels"] > 0
        slot["missing_files"] = max(0, len(expected) - len(frames))
        slot["loop"] = bool(raw_clip.get("loop", slot["loop"]))
        ticks = _ticks_of(raw_clip, len(frames), slot["loop"])
        slot["total_ticks"] = int(sum(ticks))
        if raw_clip.get("desc"):
            slot["desc"] = raw_clip["desc"]
        studio = raw_clip.get("studio") or {}
        slot["params"] = studio.get("params") or {}
        slot["speed"] = float(studio.get("speed", 1.0))
    else:
        folder = game_clip_dir(fid, clip, kind)
        n = _count_pngs(folder)
        slot["cels"] = n
        slot["filled"] = n > 0

    if notes.get(clip) and (not slot["desc"] or slot["desc"] == clip):
        slot["desc"] = notes[clip]
    return slot


def _special_group(tier: str) -> str:
    if tier in ("super", "finisher"):
        return "supers"
    return "specials"


def build_fighter(fid: str) -> dict:
    tmpl = templates()
    raw = load_fighter_raw(fid)
    if not raw:
        raw = {"id": fid, "name": fid.replace("_", " ").title(), "clips": {}, "specials": [], "fx": {}, "normals": {}}
    manifest = load_manifest(fid)
    notes = _brief_notes(fid)
    family = set(tmpl.get("family_clips") or [])
    slot_clip = tmpl.get("slot_clip") or {}
    budgets = tmpl.get("budgets") or {}

    groups = []
    claimed = set()
    by_id = {}

    for g in tmpl.get("groups") or []:
        if g["id"] in ("specials", "supers", "fx", "extra"):
            groups.append({"id": g["id"], "label": g["label"], "slots": []})
            continue
        slots = []
        for spec in g.get("slots") or []:
            slot = _slot_base(spec, tmpl)
            # live frame data from normals
            for inp, clip in slot_clip.items():
                if clip == slot["id"]:
                    slot["input"] = slot["input"] or inp
                    nrm = (raw.get("normals") or {}).get(inp)
                    if nrm:
                        slot["startup"] = nrm.get("startup")
                        slot["active"] = nrm.get("active")
                        slot["recovery"] = nrm.get("recovery")
                        slot["level"] = nrm.get("level") or slot["level"]
            _apply_live(slot, fid, raw, manifest, notes)
            slots.append(slot)
            claimed.add(slot["id"])
            by_id[slot["id"]] = slot
        groups.append({"id": g["id"], "label": g["label"], "slots": slots})

    gmap = {g["id"]: g for g in groups}

    for s in raw.get("specials") or []:
        clip = str(s.get("clip") or "")
        if not clip or clip in family or clip in LOCO or clip in GUARDS or clip in SYSTEM:
            continue
        if clip in claimed:
            # already a skeleton slot; attach command / frame data
            slot = by_id[clip]
            slot["command"] = s.get("command") or slot["command"]
            slot["move_kind"] = s.get("kind") or slot["move_kind"]
            slot["tier"] = s.get("tier") or slot["tier"]
            slot["startup"] = s.get("startup", slot["startup"])
            slot["active"] = s.get("active", slot["active"])
            slot["recovery"] = s.get("recovery", slot["recovery"])
            slot["label"] = s.get("name") or slot["label"]
            continue
        tier = str(s.get("tier") or "regular")
        cls = "super" if tier in ("super", "finisher") else "long"
        slot = _slot_base({
            "id": clip,
            "label": s.get("name") or clip.replace("_", " ").title(),
            "command": s.get("command", ""),
            "class": cls,
            "tier": tier,
            "move_kind": s.get("kind", "strike"),
            "startup": s.get("startup"),
            "active": s.get("active"),
            "recovery": s.get("recovery"),
            "air_only": s.get("air_only", False),
            "budget": budgets.get(cls, 20),
        }, tmpl)
        _apply_live(slot, fid, raw, manifest, notes)
        gmap[_special_group(tier)]["slots"].append(slot)
        claimed.add(clip)
        by_id[clip] = slot

    for name, fx in (raw.get("fx") or {}).items():
        slot = _slot_base({
            "id": name,
            "kind": "fx",
            "label": name.replace("_", " ").title(),
            "class": "loco_pose",
            "loop": True,
            "budget": max(6, len(fx.get("frames") or [])),
            "desc": "Separate effect. Not on the character sheet.",
        }, tmpl)
        _apply_live(slot, fid, raw, manifest, notes)
        gmap["fx"]["slots"].append(slot)
        claimed.add(name)

    # draft-only clips / fx that are not in the fighter JSON yet
    for kind, bucket in (("clip", "clips"), ("fx", "fx")):
        for clip, draft in (manifest.get(bucket) or {}).items():
            if clip in claimed:
                continue
            slot = _slot_base({
                "id": clip,
                "kind": kind,
                "label": draft.get("label") or clip.replace("_", " ").title(),
                "class": draft.get("class", "long"),
                "loop": draft.get("loop", False),
                "command": draft.get("command", ""),
                "tier": draft.get("tier", ""),
                "move_kind": draft.get("move_kind", ""),
                "startup": draft.get("startup"),
                "active": draft.get("active"),
                "recovery": draft.get("recovery"),
                "budget": draft.get("budget") or 16,
            }, tmpl)
            _apply_live(slot, fid, raw, manifest, notes)
            dest = "fx" if kind == "fx" else (draft.get("group") or "extra")
            if dest not in gmap:
                dest = "extra"
            gmap[dest]["slots"].append(slot)
            claimed.add(clip)

    # leftover JSON clips (legacy aerial_attack, etc.)
    for clip, raw_clip in (raw.get("clips") or {}).items():
        if clip in claimed:
            continue
        slot = _slot_base({
            "id": clip,
            "label": clip.replace("_", " ").title(),
            "class": "medium",
            "loop": bool(raw_clip.get("loop", False)),
            "desc": raw_clip.get("desc") or "Extra clip from the live fighter JSON.",
            "budget": max(8, len(raw_clip.get("frames") or [])),
        }, tmpl)
        _apply_live(slot, fid, raw, manifest, notes)
        gmap["extra"]["slots"].append(slot)
        claimed.add(clip)

    filled = 0
    total = 0
    dirty = 0
    for g in groups:
        for s in g["slots"]:
            total += 1
            if s["filled"]:
                filled += 1
            if s["draft"] and s["dirty"]:
                dirty += 1

    style = raw.get("style") or {}
    combos = (load_combos().get(fid) or [])
    return {
        "id": raw.get("id", fid),
        "name": raw.get("name", fid.replace("_", " ").title()),
        "identity": raw.get("identity", ""),
        "archetype": raw.get("archetype", ""),
        "appearance": raw.get("appearance", ""),
        "stats": raw.get("stats") or {},
        "canvas": raw.get("canvas") or [512, 512],
        "origin": raw.get("origin") or [256, 430],
        "scale": float(raw.get("scale", 1.0)),
        "idle_top": float(raw.get("idle_top", 320)),
        "custom": bool(raw.get("custom") or not (FIGHTERS / f"{fid}.json").is_file()),
        "palettes": resolve_palettes(fid, raw, manifest),
        "style": {"name": style.get("name", ""), "steps": style.get("steps") or [], "cost": style.get("cost", 500)},
        "combos": combos,
        "portrait": _portrait_info(fid, raw, manifest),
        "groups": groups,
        "progress": {"filled": filled, "total": total, "dirty": dirty, "pct": int(100 * filled / total) if total else 0},
        "open_fields": tmpl.get("open_fields") or [],
        "schema": {
            "kinds": tmpl.get("kinds") or [],
            "levels": tmpl.get("levels") or [],
            "tiers": tmpl.get("tiers") or [],
            "budgets": budgets,
            "can_add_clip": True,
            "can_add_character": True,
        },
    }


def build_catalog() -> dict:
    tmpl = templates()
    roster = []
    for row in load_roster():
        fid = str(row.get("id") or "")
        if not fid:
            continue
        info = build_fighter(fid)
        roster.append({
            "id": info["id"],
            "name": info["name"],
            "archetype": info["archetype"] or info["identity"] or "Fighter",
            "stats": info["stats"],
            "custom": info["custom"],
            "progress": info["progress"],
            "portrait": (
                f"/portrait/{fid}?thumb=1&v={info['progress']['pct']}"
                if (info.get("portrait") or {}).get("has_shot") or info["progress"]["filled"]
                else ""
            ),
        })
    return {
        "version": tmpl.get("version", 1),
        "canvas": tmpl.get("canvas") or [512, 512],
        "origin": tmpl.get("origin") or [256, 430],
        "locked_height": tmpl.get("locked_height", 320),
        "tick_rate": tmpl.get("tick_rate", 60),
        "fighters": roster,
        "session": load_session(),
        "open_fields": tmpl.get("open_fields") or [],
        "schema": {
            "kinds": tmpl.get("kinds") or [],
            "levels": tmpl.get("levels") or [],
            "tiers": tmpl.get("tiers") or [],
            "budgets": tmpl.get("budgets") or {},
            "can_add_clip": True,
            "can_add_character": True,
        },
    }


def _portrait_info(fid: str, raw: dict, manifest: dict) -> dict:
    crop = dict(manifest.get("portrait") or raw.get("portrait") or {})
    idle_top = float(raw.get("idle_top", 320))
    scale = max(float(raw.get("scale", 1.0)), 0.01)
    if "x" not in crop or "s" not in crop:
        tex_h = idle_top / scale
        side = max(96.0, min(tex_h * 0.42, 400.0))
        cx, cy = 256.0, 430.0 - tex_h + side * 0.42
        crop = {
            "x": max(0.0, cx - side * 0.5),
            "y": max(0.0, cy - side * 0.5),
            "s": side,
            "clip": "idle",
            "cel": 0,
        }
    draft = WORK / fid / "portrait.png"
    game = ASSETS / fid / "portrait.png"
    path = draft if draft.is_file() else (game if game.is_file() else None)
    return {
        "x": float(crop.get("x", 171)),
        "y": float(crop.get("y", 90)),
        "s": float(crop.get("s", 170)),
        "clip": crop.get("clip") or "idle",
        "cel": int(crop.get("cel", 0)),
        "has_shot": path is not None,
        "url": f"/portrait/{fid}?v={int(path.stat().st_mtime)}" if path else "",
        "dirty": bool(crop.get("dirty")),
    }


def find_slot(fighter: dict, clip: str) -> dict | None:
    for g in fighter.get("groups") or []:
        for s in g["slots"]:
            if s["id"] == clip:
                return s
    return None
