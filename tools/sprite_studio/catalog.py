"""Live roster + moveset catalog for Sprite Studio.

Merges the animation-bible skeleton, each fighter JSON, sprite-brief notes,
and local drafts. Extra / unknown clips stay visible so the same engine can
author fighters that are not in the Syndicate roster yet.
"""
from __future__ import annotations

import json
import os
import re
import threading
import time
import uuid
from contextlib import contextmanager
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
# PUSH-EXCLUDE (push_exclude_20261029): fighters that bulk "Push all" skips.
# Per-fighter Push to game / Push clip are NOT affected.
PUSH_EXCLUDE_PATH = WORK / "push_exclude.json"
PUSH_EXCLUDE_DEFAULT = ("carat_capo", "gelonaut")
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
    "ill_mask": [["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0], ["OLIVE", 0.28, 1.05, 1.0, 0.28, 0.22], ["MIDNIGHT", 0.72, 0.85, 0.82, 0.72, 0.30], ["GOLD MIC", 0.12, 1.05, 1.1, 0.12, 0.32]],
    "slipnote": [["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0], ["INK", 0.66, 0.35, 0.75, 0.62, 0.45], ["GOLD LEAF", 0.12, 1.05, 1.12, 0.12, 0.32], ["CYAN PAGE", 0.52, 1.1, 1.08, 0.52, 0.28]],
    "ill_mask_fire": [["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0], ["CYAN EDGE", 0.52, 1.1, 1.05, 0.52, 0.28], ["SOOT", 0.0, 0.55, 0.7, 0.0, 0.45], ["GOLD CROWN", 0.10, 1.05, 1.12, 0.12, 0.35]],
    "memo_the_stick": [["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0], ["MAGENTA TRACE", 0.86, 1.1, 1.05, 0.86, 0.28], ["TOXIC BUS", 0.32, 1.15, 1.05, 0.32, 0.25], ["VOID DIMM", 0.72, 0.55, 0.7, 0.72, 0.40]],
    "agent_404": [["CLASSIC", 0.0, 1.0, 1.0, 0.0, 0.0], ["PAPER", 0.08, 1.05, 1.1, 0.08, 0.25], ["TERMINAL", 0.33, 1.1, 1.05, 0.33, 0.20], ["NIGHT", 0.72, 0.55, 0.75, 0.72, 0.35]],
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

LOCO = {"idle", "select", "intro", "walk_forward", "walk_backward", "run", "crouch", "jump", "jump_forward", "jump_backward", "dash", "charge", "teleport", "counter_parry", "air_parry"}
GUARDS = {"stand_block", "crouch_block", "light_hit_reaction", "heavy_hit_reaction", "air_hit_light", "air_hit_heavy", "air_tumble", "knockout", "grabbed", "thrown", "thrown_up", "parry_stun"}
SYSTEM = {"chase", "crash", "throw", "exchange", "reflect", "surge"}
THROW_VARIANTS = {"throw_left": "Throw (left)", "throw_up": "Throw (up)", "throw_right": "Throw (right)"}
GENERIC_EXTRA = {"aerial_attack"}
# ill Mask skeleton ZIP keeps Inkwraith folder names as lookup keys only.
ILL_MASK_SKELETON_ALIASES = {
    "tag_slash": ("sick_cough", "Sick Cough"),
    "drip_trip": ("sole_check", "Sole Check"),
    "paste_up_pounce": ("overhead_mic", "Overhead Mic"),
    "wildstyle_rise": ("uppercut", "Hot Mic Rise"),
    "wallfade": ("backstage_slip", "Backstage Slip"),
    "fresh_coat_counter": ("counter_parry", "Mic Parry"),
    "whole_car": ("feedback_fever", "Feedback Fever"),
    "blackbook_riot": ("rope_a_dope", "Rope-a-Dope"),
    "last_piece": ("fever_break", "FEVER BREAK"),
    "aerial_attack": ("air_h", "Air Heavy Mic Club"),
}
# Memo The Stick pack keeps Nocturne folder names as lookup keys only.
MEMO_SKELETON_ALIASES = {
    "fang_slash": ("dimm_slash", "DIMM Slash"),
    "shadow_step": ("cache_dash", "Cache Dash"),
    "vamp_kick": ("pin_dive", "Pin Dive"),
    "goth_uppercut": ("stack_rise", "Stack Rise"),
    "mist_displace": ("page_fault", "Page Fault"),
    "low_spikes": ("gold_pins", "Gold Pins"),
    "rage_subgenre": ("overclock", "Overclock"),
    "crimson_stage": ("bus_storm", "Bus Storm"),
    "the_narcissist": ("total_recall", "TOTAL RECALL"),
}

_UNIQUE_OWNERS: dict[str, str] | None = None
_UNIQUE_STAMP = 0.0


_IO_GUARD = threading.Lock()
_PATH_LOCKS: dict[str, threading.RLock] = {}
_FIGHTER_LOCKS: dict[str, threading.RLock] = {}


def _lock_for(table: dict[str, threading.RLock], key: str) -> threading.RLock:
    with _IO_GUARD:
        lock = table.get(key)
        if lock is None:
            lock = threading.RLock()
            table[key] = lock
        return lock


def fighter_lock(fid: str) -> threading.RLock:
    return _lock_for(_FIGHTER_LOCKS, str(fid or ""))


@contextmanager
def fighter_io(fid: str):
    lock = fighter_lock(fid)
    lock.acquire()
    try:
        yield
    finally:
        lock.release()


def load_json(path: Path, default=None):
    if not path.is_file():
        return default
    last = None
    for attempt in range(8):
        try:
            with path.open("r", encoding="utf-8") as f:
                return json.load(f)
        except (OSError, json.JSONDecodeError) as err:
            last = err
            time.sleep(0.02 * (attempt + 1))
    if last:
        raise last
    return default


def save_json(path: Path, data) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    payload = json.dumps(data, indent=1, ensure_ascii=False) + "\n"
    tmp = path.with_name(f".{path.name}.{uuid.uuid4().hex[:8]}.tmp")
    last = None
    with _lock_for(_PATH_LOCKS, str(path)):
        tmp.write_text(payload, encoding="utf-8")
        for attempt in range(16):
            try:
                os.replace(tmp, path)
                return
            except PermissionError as err:
                last = err
                time.sleep(0.04 * (attempt + 1))
        try:
            tmp.unlink(missing_ok=True)
        except OSError:
            pass
    if last:
        raise last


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


# ---- Forge fighters (made in the game's creator) --------------------------------------------
# They live in the player's Godot user folder, never in game/ (that ships to everyone).
def forge_storage() -> Path | None:
    for src in (os.environ.get("SYNDICATE_FORGE_STORAGE", ""), _read_text(WORK / "forge_storage.txt")):
        src = (src or "").strip()
        if src and Path(src).is_dir():
            return Path(src)
    appdata = os.environ.get("APPDATA", "")
    if appdata:
        guess = Path(appdata) / "Godot" / "app_userdata" / "Syndicate Fighting Game"
        if guess.is_dir():
            return guess
    return None


def _read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8")
    except OSError:
        return ""


def forge_root() -> Path | None:
    base = forge_storage()
    if base is None:
        return None
    root = base / "forge"
    return root if root.is_dir() else None


_FORGE_CACHE: dict = {"at": 0.0, "ids": []}


def forge_ids() -> list[str]:
    now = time.time()
    if now - float(_FORGE_CACHE["at"]) < 1.5:
        return list(_FORGE_CACHE["ids"])
    ids = _scan_forge_ids()
    _FORGE_CACHE["at"] = now
    _FORGE_CACHE["ids"] = ids
    return list(ids)


def _scan_forge_ids() -> list[str]:
    root = forge_root()
    if root is None:
        return []
    out: list[str] = []
    seen: set[str] = set()
    index_path = root / "fighters" / "index.json"
    if index_path.is_file():
        for fid in (load_json(index_path, {}) or {}).get("ids", []):
            s = str(fid or "").strip()
            if s and s not in seen:
                seen.add(s)
                out.append(s)
    jobs = root / "jobs"
    if jobs.is_dir():
        for folder in sorted(jobs.iterdir()):
            fid = folder.name
            if fid in seen:
                continue
            fj = folder / "fighter.json"
            jj = folder / "job.json"
            if not fj.is_file() or not jj.is_file():
                continue
            job = load_json(jj, {}) or {}
            if job.get("state") == "cancelled":
                continue
            if (FIGHTERS / fid).is_file():
                continue
            if _forge_idle_frames(fj) <= 0:
                continue
            seen.add(fid)
            out.append(fid)
    return out


def is_forge(fid: str) -> bool:
    return bool(fid) and fid in forge_ids()


def forge_dir(fid: str) -> Path | None:
    root = forge_root()
    return (root / "fighters" / fid) if root else None


def forge_assets(fid: str) -> Path | None:
    base = forge_dir(fid)
    return (base / "v1") if base else None


def _forge_idle_frames(path: Path) -> int:
    raw = load_json(path, {}) or {}
    idle = (raw.get("clips") or {}).get("idle") or {}
    return len(idle.get("frames") or [])


def forge_json(fid: str) -> Path | None:
    base = forge_dir(fid)
    root = forge_root()
    if base is None or root is None:
        return None
    pub = base / "fighter.json"
    work = root / "jobs" / fid / "fighter.json"
    if work.is_file() and _forge_idle_frames(work) > 0:
        if pub.is_file() and _forge_idle_frames(pub) > 0:
            return pub
        return work
    return pub if pub.is_file() else (work if work.is_file() else None)


def assets_root(fid: str) -> Path:
    if is_forge(fid):
        got = forge_assets(fid)
        if got is not None:
            return got
    return ASSETS / fid


def fighter_save_path(fid: str) -> Path:
    if is_forge(fid):
        got = forge_json(fid)
        if got is not None:
            return got
    return FIGHTERS / f"{fid}.json"


def godot_asset_path(fid: str, clip: str, i: int, kind: str = "clip") -> str:
    if is_forge(fid):
        tail = f"fx/{clip}" if kind == "fx" else clip
        return f"user://forge/fighters/{fid}/v1/{tail}/{i:02d}.png"
    if kind == "fx":
        return f"res://assets/fighters/{fid}/fx/{clip}/{i:02d}.png"
    return f"res://assets/fighters/{fid}/{clip}/{i:02d}.png"


def game_clip_dir(fid: str, clip: str, kind: str = "clip") -> Path:
    base = assets_root(fid)
    if kind == "fx":
        return base / "fx" / clip
    return base / clip


def draft_clip_dir(fid: str, clip: str, kind: str = "clip") -> Path:
    if kind == "fx":
        return WORK / fid / "fx" / clip
    return WORK / fid / clip


def manifest_path(fid: str) -> Path:
    return WORK / fid / "manifest.json"


_MANIFEST_RO: dict = {}


def load_manifest_ro(fid: str) -> dict:
    """Parsed manifest for READ-ONLY callers (do not mutate the result).
    Cached on size+mtime so /cel requests do not re-parse 600 KB of JSON each."""
    p = manifest_path(fid)
    try:
        st = p.stat()
        sig = (st.st_size, st.st_mtime_ns)
    except OSError:
        return load_manifest(fid)
    try:  # fx_pin_fix_20261030: pins live in a sidecar too; refresh when it changes
        ps = fx_pins_path(fid).stat()
        sig = sig + (ps.st_size, ps.st_mtime_ns)
    except OSError:
        pass
    hit = _MANIFEST_RO.get(fid)
    if hit and hit[0] == sig:
        return hit[1]
    m = load_manifest(fid)
    _MANIFEST_RO[fid] = (sig, m)
    return m


def load_manifest(fid: str) -> dict:
    with fighter_io(fid):
        m = load_json(manifest_path(fid), {}) or {}
    m.setdefault("clips", {})
    m.setdefault("fx", {})
    m.setdefault("params", {})
    overlay_fx_pins(fid, m)
    return m


# ---- FX pin sidecar (fx_pin_fix_20261030) ------------------------------------
# A saved FX pin used to live ONLY in manifest.json (fx.<clip>.fx_origin). Every
# Studio Undo restores the whole manifest.json from its snapshot, and any edit that
# read the manifest before a pin save and wrote it after put the OLD pin back.
# Push then sent that old pin to the game ("pins revert"). Pins are now also kept in
# workspace/<fid>/.fx_pins.json (dotfile => never in undo snapshots) and re-applied
# on every manifest load and save, so nothing but a new pin save / reset changes them.
FX_PINS_NAME = ".fx_pins.json"


def fx_pins_path(fid: str) -> Path:
    return WORK / fid / FX_PINS_NAME


def load_fx_pins(fid: str) -> dict:
    got = load_json(fx_pins_path(fid), {}) or {}
    return got if isinstance(got, dict) else {}


def set_fx_pin_record(fid: str, clip: str, origin=None) -> None:
    """origin [x, y] (Studio draft px) = locked pin; None = pin was reset (unlocked)."""
    with fighter_io(fid):
        pins = load_fx_pins(fid)
        if isinstance(origin, (list, tuple)) and len(origin) >= 2:
            pins[str(clip)] = {"origin": [int(round(float(origin[0]))), int(round(float(origin[1])))], "at": time.time()}
        else:
            pins[str(clip)] = {"reset": True, "at": time.time()}
        fx_pins_path(fid).parent.mkdir(parents=True, exist_ok=True)
        save_json(fx_pins_path(fid), pins)


def overlay_fx_pins(fid: str, m: dict) -> dict:
    try:
        pins = load_fx_pins(fid)
    except Exception:
        return m
    fx = m.get("fx") if isinstance(m, dict) else None
    if not pins or not isinstance(fx, dict):
        return m
    for clip, rec in pins.items():
        ent = fx.get(clip)
        if not isinstance(ent, dict) or not isinstance(rec, dict):
            continue
        org = rec.get("origin")
        if isinstance(org, list) and len(org) >= 2:
            ent["fx_origin"] = [int(org[0]), int(org[1])]
            ent["fx_origin_locked"] = True
        elif rec.get("reset"):
            ent.pop("fx_origin", None)
            ent.pop("fx_origin_locked", None)
    return m


_XF_KEYS = (
    "sx", "sy", "rot", "mx", "my", "warp",
    "hue_shift", "sat_mul", "val_mul", "neutral_hue", "neutral_amt", "protect_skin",
)


def _xf_active(fr: dict) -> bool:
    if abs(float(fr.get("sx") or 1) - 1) > 0.001 or abs(float(fr.get("sy") or 1) - 1) > 0.001:
        return True
    if abs(float(fr.get("rot") or 0)) > 0.05:
        return True
    if abs(float(fr.get("mx") or 0)) >= 0.5 or abs(float(fr.get("my") or 0)) >= 0.5:
        return True
    if isinstance(fr.get("warp"), dict):
        return True
    if abs(float(fr.get("hue_shift") or 0)) > 0.0005 or abs(float(fr.get("neutral_amt") or 0)) > 0.001:
        return True
    sat = fr.get("sat_mul")
    val = fr.get("val_mul")
    if abs(float(1 if sat in (None, "") else sat) - 1) > 0.001:
        return True
    if abs(float(1 if val in (None, "") else val) - 1) > 0.001:
        return True
    return False


def _draft_source_paths(fid: str, clip: str, kind: str, filename: str) -> tuple[Path, Path]:
    if kind == "fx":
        return WORK / fid / "fx" / clip / filename, WORK / fid / "_source" / "fx" / clip / filename
    return WORK / fid / clip / filename, WORK / fid / "_source" / clip / filename


def _pngs_equal(a: Path, b: Path) -> bool:
    if not a.is_file() or not b.is_file():
        return False
    from PIL import Image

    with Image.open(a) as left, Image.open(b) as right:
        aa = left.convert("RGBA")
        bb = right.convert("RGBA")
        return aa.size == bb.size and aa.tobytes() == bb.tobytes()


def _merge_manifest(fid: str, prev: dict, data: dict, drop_clips: set[str], allow_empty_all: bool) -> list[dict]:
    """Keep clips, pictures, and baked moves that a stale save would throw away."""
    repaired: list[dict] = []
    for bucket, kind in (("clips", "clip"), ("fx", "fx")):
        old_bucket = prev.get(bucket) if isinstance(prev.get(bucket), dict) else {}
        new_bucket = data.setdefault(bucket, {})
        if not isinstance(new_bucket, dict):
            continue
        for key, old_entry in old_bucket.items():
            if key in drop_clips or not isinstance(old_entry, dict):
                continue
            if key not in new_bucket:
                if old_entry.get("frames"):
                    new_bucket[key] = old_entry
                continue
            new_entry = new_bucket.get(key)
            if not isinstance(new_entry, dict):
                continue
            allow_empty = allow_empty_all or bool(new_entry.pop("_allow_empty", False))
            strip_xf = bool(new_entry.pop("_strip_xf", False))
            old_frames = [fr for fr in (old_entry.get("frames") or []) if isinstance(fr, dict)]
            new_frames = new_entry.get("frames")
            if isinstance(new_frames, list) and not new_frames and old_frames and not allow_empty:
                new_entry["frames"] = old_frames
                new_frames = new_entry["frames"]
            if strip_xf or not isinstance(new_frames, list):
                continue
            old_by_id = {str(fr.get("id")): fr for fr in old_frames}
            for fr in new_frames:
                if not isinstance(fr, dict):
                    continue
                old = old_by_id.get(str(fr.get("id") or ""))
                if not old or not _xf_active(old) or any(k in fr for k in _XF_KEYS):
                    continue
                draft, source = _draft_source_paths(fid, key, kind, str(fr.get("file") or ""))
                if not _pngs_equal(draft, source):
                    continue
                for xf_key in _XF_KEYS:
                    if xf_key in old:
                        fr[xf_key] = old[xf_key]
                repaired.append({"kind": kind, "clip": key, "id": fr.get("id")})
        for entry in new_bucket.values():
            if isinstance(entry, dict):
                entry.pop("_allow_empty", None)
                entry.pop("_strip_xf", None)
    return repaired


def save_manifest(fid: str, data: dict) -> None:
    drop_clips = {str(x) for x in (data.pop("_drop_clips", []) or []) if str(x)}
    allow_empty_all = bool(data.pop("_allow_empty_all", False))
    repaired: list[dict] = []
    with fighter_io(fid):
        prev = load_json(manifest_path(fid), {}) or {}
        if not isinstance(prev, dict):
            prev = {}
        repaired = _merge_manifest(fid, prev, data, drop_clips, allow_empty_all)
        file_rev = int(prev.get("rev") or 0)
        incoming_rev = int(data.get("rev") or 0)
        data["rev"] = max(file_rev, incoming_rev) + 1
        overlay_fx_pins(fid, data)  # fx_pin_fix_20261030: a stale dict can't drop a pin
        save_json(manifest_path(fid), data)
    if repaired:
        from engine import recompose_restored
        recompose_restored(fid, repaired)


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
    skip = {}
    raw_skip = data.get("skip") if isinstance(data.get("skip"), dict) else {}
    for key, ids in raw_skip.items():
        k = str(key or "").strip()
        if not k or not isinstance(ids, (list, tuple)):
            continue
        skip[k] = [str(x) for x in ids if str(x).strip()]
    scope = str(data.get("apply_scope") or "move").strip()
    if scope not in ("cel", "move", "character"):
        scope = "move"
    marks = {}
    raw_marks = data.get("height_marks") if isinstance(data.get("height_marks"), dict) else {}
    for fid, val in raw_marks.items():
        key = str(fid or "").strip()
        if not key:
            continue
        raw_list = val if isinstance(val, (list, tuple)) else [val]
        kept = []
        for item in raw_list:
            try:
                above = float(item)
            except (TypeError, ValueError):
                continue
            if above > 4:
                kept.append(round(above))
        if kept:
            marks[key] = kept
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
        "skip": skip,
        "apply_scope": scope,
        "ruler": bool(data.get("ruler", True)),
        "height_marks": marks,
    }


def load_session() -> dict:
    return normalize_session(load_json(SESSION_PATH, {}) or {})


def save_session(data) -> dict:
    sess = normalize_session({**load_session(), **(data or {})})
    save_json(SESSION_PATH, sess)
    return sess


def load_push_exclude() -> list[str]:
    """PUSH-EXCLUDE: ids skipped by Push all. Defaults until the file is first saved."""
    raw = load_json(PUSH_EXCLUDE_PATH, None)
    if not isinstance(raw, dict):
        return list(PUSH_EXCLUDE_DEFAULT)
    out = []
    for x in raw.get("excluded") or []:
        s = str(x or "").strip()
        if s and s not in out:
            out.append(s)
    return out


def set_push_exclude(fid: str | None = None, on: bool | None = None, ids=None) -> list[str]:
    """PUSH-EXCLUDE: set one fighter (fid/on) or replace the whole list (ids)."""
    if ids is not None:
        cur = []
        for x in ids:
            s = str(x or "").strip()
            if s and s not in cur:
                cur.append(s)
    else:
        fid = str(fid or "").strip()
        if not fid:
            raise ValueError("fighter is required")
        cur = load_push_exclude()
        want = (fid not in cur) if on is None else bool(on)
        if want and fid not in cur:
            cur.append(fid)
        if not want:
            cur = [x for x in cur if x != fid]
    cur = sorted(cur)
    save_json(PUSH_EXCLUDE_PATH, {
        "excluded": cur,
        "note": "Sprite Studio: fighters skipped by Push all. Push to game / Push clip still work.",
    })
    return cur


def session_canvas() -> int:
    return int(load_session().get("canvas") or 512)


def fighter_json_path(fid: str) -> Path:
    if not (FIGHTERS / f"{fid}.json").is_file() and is_forge(fid):
        got = forge_json(fid)
        if got is not None and got.is_file():
            return got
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
    for fid in forge_ids():
        if fid in seen:
            continue
        seen.add(fid)
        raw = load_json(forge_json(fid) or Path("."), {}) or {}
        rows.append({
            "id": fid,
            "name": raw.get("name", fid),
            "archetype": raw.get("archetype"),
            "stats": raw.get("stats", {}),
            "custom": True,
            "forge": True,
        })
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
        if p.stem.endswith(fid) or p.stem == fid or p.stem.endswith("_" + fid):
            hit = p
            if p.stem.endswith("_" + fid) or p.stem == fid:
                break
    if hit is None:
        return notes
    text = hit.read_text(encoding="utf-8", errors="ignore")
    for m in re.finditer(r"\|\s*`([a-z0-9_]+)`\s*\|[^|\n]*\|\s*([^|\n]+)", text):
        notes[m.group(1)] = m.group(2).strip()
    for m in re.finditer(r"\|\s*\*\*[^*]+\*\*\s*\|\s*`([a-z0-9_]+)`\s*\|[^|\n]+\|[^|\n]+\|[^|\n]*\|\s*([^|\n]+)", text):
        notes[m.group(1)] = m.group(2).strip()
    return notes


# Move roles (moves UI 2026-10-29): the same parry / buff / teleport / movement / form / cancel tags and
# one-line player descriptions the in-game move list shows. Source: game/data/move_notes.json
# (tools/build_move_notes.py), then the special's kind, then the shared system clip id.
MOVE_NOTES_PATH = GAME / "data" / "move_notes.json"
SYSTEM_ROLES = {
    "counter_parry": ("parry", "Parry: time it as a hit lands to stop it and punish."),
    "air_parry": ("parry", "Air parry: the same parry while airborne."),
    "teleport": ("teleport", "Blink: short teleport (back + M)."),
    "dash": ("movement", "Dash forward."),
    "backdash": ("movement", "Backdash."),
    "run": ("movement", "Run."),
    "chase": ("movement", "Chase: dash after a launched opponent."),
    "surge": ("buff", "Surge: combo breaker, shoves them off and buffs you 8 s."),
    "ripple": ("cancel", "Ripple (LB+RB): on-demand cancel mid-combo, in the air or after a teleport. 1 bar. Blockable and parriable."),
}
KIND_ROLE = {"parry": "parry", "buff": "buff", "teleport": "teleport", "movement": "movement",
             "transform": "form", "copy": "form", "cashout": "form"}


def _attach_move_roles(fid: str, groups: list) -> None:
    try:
        book = (load_json(MOVE_NOTES_PATH, {}) or {}).get("fighters", {}).get(fid) or {}
    except Exception:
        book = {}
    by_clip = {str(v.get("clip") or ""): v for v in book.values() if isinstance(v, dict)}
    for g in groups:
        for s in g.get("slots") or []:
            if s.get("kind", "clip") != "clip":
                continue
            note = by_clip.get(s["id"]) or book.get(str(s.get("command") or "")) or {}
            roles = list(note.get("tags") or [])
            desc = str(note.get("desc") or "")
            mk = str(s.get("move_kind") or "")
            if not roles:
                r = KIND_ROLE.get(mk, "")
                if not r and mk == "dash" and str(s.get("tier") or "regular") == "regular":
                    r = "movement"
                if not r and "self buff" in str(s.get("label") or "").lower():
                    r = "buff"
                if not r:
                    sid = s["id"]
                    if "ripple" in sid or "ripple" in str(s.get("label") or "").lower():
                        sid = "ripple"
                    r, sdesc = SYSTEM_ROLES.get(sid, ("", ""))
                    desc = desc or sdesc
                if r:
                    roles = [r]
            s["roles"] = roles
            s["role_desc"] = desc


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
        "reverse": bool(slot.get("reverse", False)),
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
        "sound_only": bool(slot.get("sound_only", False)),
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

    if draft is not None and "frames" in draft and (
        (draft.get("frames") or [])
        or not raw_clip
        or not (raw_clip.get("frames") or [])
    ):
        frames = draft.get("frames") or []
        slot["cels"] = len(frames)
        slot["filled"] = slot["cels"] > 0
        slot["draft"] = True
        slot["dirty"] = bool(draft.get("dirty", True))
        slot["loop"] = bool(draft.get("loop", slot["loop"]))
        slot["reverse"] = bool(draft.get("reverse", slot.get("reverse", False)))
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
        slot["reverse"] = bool(raw_clip.get("reverse", slot.get("reverse", False)))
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


def invalidate_unique_clip_owners() -> None:
    global _UNIQUE_OWNERS, _UNIQUE_STAMP
    _UNIQUE_OWNERS = None
    _UNIQUE_STAMP = 0.0


def unique_clip_owners() -> dict[str, str]:
    """Named special / super / FX clip ids -> fighter that owns them."""
    global _UNIQUE_OWNERS, _UNIQUE_STAMP
    stamp = 0.0
    if FIGHTERS.is_dir():
        stamp = max((p.stat().st_mtime for p in FIGHTERS.glob("*.json")), default=0.0)
    if _UNIQUE_OWNERS is not None and stamp == _UNIQUE_STAMP:
        return _UNIQUE_OWNERS
    owners: dict[str, str] = {}
    if FIGHTERS.is_dir():
        for path in FIGHTERS.glob("*.json"):
            raw = load_json(path, {}) or {}
            owner = str(raw.get("id") or path.stem)
            for row in raw.get("specials") or []:
                if not isinstance(row, dict):
                    continue
                clip = str(row.get("clip") or "").strip()
                if clip and clip not in owners:
                    owners[clip] = owner
            for name in raw.get("fx") or {}:
                key = str(name or "").strip()
                if key and key not in owners:
                    owners[key] = owner
    _UNIQUE_OWNERS = owners
    _UNIQUE_STAMP = stamp
    return owners


def _own_specials(raw: dict) -> dict[str, dict]:
    out = {}
    for row in raw.get("specials") or []:
        if not isinstance(row, dict):
            continue
        clip = str(row.get("clip") or "").strip()
        if clip:
            out[clip] = row
    return out


def leftover_placement(fid: str, clip: str, kind: str, raw: dict, draft: dict | None = None) -> tuple[str | None, str]:
    """Where a leftover clip belongs in Studio. None hides another fighter's unique move."""
    clip = str(clip or "").strip()
    if not clip:
        return None, ""
    draft = draft or {}
    own = _own_specials(raw)
    own_fx = {str(k) for k in (raw.get("fx") or {})}
    pretty = str(draft.get("label") or clip.replace("_", " ").title())

    if kind == "fx":
        if clip in own:
            return None, ""
        owner = unique_clip_owners().get(clip)
        if owner and owner != fid and clip not in own_fx:
            return None, ""
        label = pretty
        for base, row in own.items():
            name = str(row.get("name") or base.replace("_", " ").title())
            if clip == f"{base}_fx" or clip.startswith(f"{base}_") or clip.endswith(f"_{base}"):
                label = f"{name} FX"
                break
        return "fx", label

    if fid == "ill_mask" and clip in ILL_MASK_SKELETON_ALIASES:
        return None, ""
    if fid == "memo_the_stick" and clip in MEMO_SKELETON_ALIASES:
        return None, ""

    if clip in own:
        row = own[clip]
        return _special_group(str(row.get("tier") or "regular")), str(row.get("name") or pretty)

    for base, row in own.items():
        if clip.startswith(base + "_"):
            suffix = clip[len(base) + 1 :].replace("_", " ").title()
            name = str(row.get("name") or base.replace("_", " ").title())
            return _special_group(str(row.get("tier") or "regular")), f"{name} ({suffix})"

    if clip in THROW_VARIANTS:
        return "system", THROW_VARIANTS[clip]

    if clip in ("revert_to_base",) or clip.endswith("_reversion"):
        return "specials", pretty

    owners = unique_clip_owners()
    owner = owners.get(clip)
    if owner and owner != fid:
        return None, ""
    for other_clip, other_fid in owners.items():
        if other_fid != fid and other_clip and clip.startswith(other_clip + "_"):
            return None, ""

    dest = str(draft.get("group") or "extra")
    if dest not in ("specials", "supers", "fx", "extra", "system"):
        dest = "extra"
    if clip in GENERIC_EXTRA:
        who = str(raw.get("name") or fid).strip()
        pretty = f"{who} Aerial" if clip == "aerial_attack" else f"{who} {pretty}"
    return dest, pretty


def _clip_has_art(fid: str, clip: str, kind: str, raw: dict, draft: dict | None) -> bool:
    if draft and (draft.get("frames") or []):
        return True
    bag = raw.get("fx" if kind == "fx" else "clips") or {}
    row = bag.get(clip) or {}
    if row.get("frames"):
        return True
    return _count_pngs(game_clip_dir(fid, clip, kind)) > 0


def prune_foreign_studio_slots(fid: str | None = None) -> list[dict]:
    """Drop empty Extra/FX keys that belong to a different fighter's unique kit."""
    targets = [fid] if fid else sorted(p.stem for p in FIGHTERS.glob("*.json"))
    report: list[dict] = []
    for who in targets:
        raw = load_fighter_raw(who)
        if not raw:
            continue
        manifest = load_manifest(who)
        dropped: list[str] = []
        dirty_json = False
        for kind, bkey in (("clip", "clips"), ("fx", "fx")):
            bag = raw.get(bkey)
            if not isinstance(bag, dict):
                continue
            for clip in list(bag.keys()):
                entry = bag.get(clip) if isinstance(bag.get(clip), dict) else {}
                draft = (manifest.get(bkey) or {}).get(clip)
                dest, _label = leftover_placement(who, clip, kind, raw, draft if isinstance(draft, dict) else entry)
                has = _clip_has_art(who, clip, kind, raw, draft if isinstance(draft, dict) else None)
                steal = dest is None
                empty_generic = clip in GENERIC_EXTRA and not has
                empty_throw = clip in THROW_VARIANTS and not has
                empty_orphan = dest == "specials" and clip not in _own_specials(raw) and not has
                if not ((steal and not has) or empty_generic or empty_throw or empty_orphan):
                    continue
                bag.pop(clip, None)
                dropped.append(clip)
                dirty_json = True
            raw[bkey] = bag
        if dirty_json:
            path = fighter_json_path(who)
            if path:
                save_json(path, raw)
        drop_set = set(dropped)
        for kind, bkey in (("clip", "clips"), ("fx", "fx")):
            man_bag = manifest.get(bkey)
            if not isinstance(man_bag, dict):
                continue
            for clip in list(man_bag.keys()):
                draft = man_bag.get(clip)
                dest, _label = leftover_placement(who, clip, kind, raw, draft if isinstance(draft, dict) else None)
                has = _clip_has_art(who, clip, kind, raw, draft if isinstance(draft, dict) else None)
                if dest is None and not has:
                    drop_set.add(clip)
                if clip in GENERIC_EXTRA and not has:
                    drop_set.add(clip)
                if clip in THROW_VARIANTS and not has:
                    drop_set.add(clip)
                if dest == "specials" and clip not in _own_specials(raw) and not has:
                    drop_set.add(clip)
        if drop_set:
            for bkey in ("clips", "fx"):
                bag = manifest.get(bkey)
                if isinstance(bag, dict):
                    for clip in list(drop_set):
                        bag.pop(clip, None)
            manifest["_drop_clips"] = list(drop_set)
            save_manifest(who, manifest)
            report.append({"fighter": who, "dropped": sorted(drop_set)})
        elif dirty_json:
            report.append({"fighter": who, "dropped": sorted(dropped)})
    if report:
        invalidate_unique_clip_owners()
        touch_live([row["fighter"] for row in report])
    return report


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
            if fid == "ill_mask":
                if slot["id"] == "uppercut":
                    slot["label"] = "Hot Mic Rise"
                elif slot["id"] == "air_h":
                    slot["label"] = "Air Heavy Mic Club"
                elif slot["id"] == "counter_parry":
                    slot["label"] = "Mic Parry"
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
        if fid == "ill_mask" and clip == "uppercut":
            slot["label"] = "Hot Mic Rise"
        tier = str(s.get("tier") or "regular")
        cls = "super" if tier in ("super", "finisher", "screen") else "long"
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
        dest, label = leftover_placement(fid, name, "fx", raw)
        if not dest or name in claimed:
            continue
        slot = _slot_base({
            "id": name,
            "kind": "fx",
            "label": label,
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
            if clip in claimed or not isinstance(draft, dict):
                continue
            dest, label = leftover_placement(fid, clip, kind, raw, draft)
            if not dest:
                continue
            has = _clip_has_art(fid, clip, kind, raw, draft)
            if clip in GENERIC_EXTRA and not has:
                continue
            if clip in THROW_VARIANTS and not has:
                continue
            if dest == "specials" and clip not in _own_specials(raw) and not has:
                continue
            slot = _slot_base({
                "id": clip,
                "kind": kind,
                "label": label,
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
            if dest not in gmap:
                dest = "extra"
            gmap[dest]["slots"].append(slot)
            claimed.add(clip)

    # leftover JSON clips (legacy aerial_attack, throw variants, unique extras)
    for clip, raw_clip in (raw.get("clips") or {}).items():
        if clip in claimed or not isinstance(raw_clip, dict):
            continue
        dest, label = leftover_placement(fid, clip, "clip", raw, raw_clip)
        if not dest:
            continue
        has = _clip_has_art(fid, clip, "clip", raw, None)
        if clip in GENERIC_EXTRA and not has:
            continue
        if clip in THROW_VARIANTS and not has:
            continue
        if dest == "specials" and clip not in _own_specials(raw) and not has:
            continue
        slot = _slot_base({
            "id": clip,
            "label": label,
            "class": "medium",
            "loop": bool(raw_clip.get("loop", False)),
            "desc": raw_clip.get("desc") or "Extra clip from the live fighter JSON.",
            "budget": max(8, len(raw_clip.get("frames") or [])),
        }, tmpl)
        _apply_live(slot, fid, raw, manifest, notes)
        if dest not in gmap:
            dest = "extra"
        gmap[dest]["slots"].append(slot)
        claimed.add(clip)

    _attach_move_roles(fid, groups)

    filled = 0
    total = 0
    dirty = 0
    for g in groups:
        for s in g["slots"]:
            if s.get("sound_only"):
                continue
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
        "palette_combos": list(manifest.get("palette_combos") or []),
        "style": {"name": style.get("name", ""), "steps": style.get("steps") or [], "cost": style.get("cost", 500)},
        "combos": combos,
        "portrait": _portrait_info(fid, raw, manifest),
        "groups": groups,
        "size_lock": {
            "on": bool((manifest.get("size_lock") or {}).get("on")),
            "h": int((manifest.get("size_lock") or {}).get("h") or 0),
            "w": int((manifest.get("size_lock") or {}).get("w") or 0),
        },
        "rev": int(manifest.get("rev") or 0),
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


def fighter_touched(fid: str) -> float:
    """Newest save time for this fighter. Studio manifest, then the game file."""
    stamps = []
    for path in (manifest_path(fid), fighter_json_path(fid)):
        try:
            if path.is_file():
                stamps.append(path.stat().st_mtime)
        except OSError:
            continue
    return max(stamps) if stamps else 0.0


# PERF (studio_perf_20261028): /api/catalog rebuilt EVERY fighter in full
# (34 x build_fighter, ~12k file stats) on each page refresh: 1-1.5 s before the
# studio could even start loading, and it blocked behind any fighter lock.
# Roster rows are now memoised per fighter on the files that feed them and the
# misses are built in parallel.
_ROSTER_MEMO: dict = {}
_ROSTER_TTL = 600.0


def _roster_sig(fid: str):
    out = []
    try:
        ar = assets_root(fid)
    except Exception:
        ar = None
    paths = [manifest_path(fid), fighter_json_path(fid), WORK / fid / "portrait.png", SCHEMA]
    if ar is not None:
        paths += [ar / "portrait.png", ar]
    for p in paths:
        try:
            st = p.stat()
            out.append((st.st_size, st.st_mtime_ns))
        except OSError:
            out.append(None)
    return tuple(out)


def _roster_row(fid: str) -> dict:
    sig = _roster_sig(fid)
    hit = _ROSTER_MEMO.get(fid)
    now = time.time()
    if hit and hit[0] == sig and now - hit[1] < _ROSTER_TTL:
        row = dict(hit[2])
    else:
        info = build_fighter(fid)
        row = {
            "id": info["id"],
            "name": info["name"],
            "archetype": info["archetype"] or info["identity"] or "Fighter",
            "stats": info["stats"],
            "custom": info["custom"],
            "progress": info["progress"],
            "portrait": (info.get("portrait") or {}).get("url") or "",
        }
        _ROSTER_MEMO[fid] = (sig, now, dict(row))
    row["touched"] = fighter_touched(fid)
    return row


def build_catalog() -> dict:
    from concurrent.futures import ThreadPoolExecutor
    tmpl = templates()
    fids = [str(row.get("id") or "") for row in load_roster()]
    fids = [f for f in fids if f]
    with ThreadPoolExecutor(max_workers=8) as pool:
        roster = list(pool.map(_roster_row, fids))
    return {
        "version": tmpl.get("version", 1),
        "canvas": tmpl.get("canvas") or [512, 512],
        "origin": tmpl.get("origin") or [256, 430],
        "locked_height": tmpl.get("locked_height", 320),
        "tick_rate": tmpl.get("tick_rate", 60),
        "fighters": roster,
        "session": load_session(),
        "push_excluded": load_push_exclude(),  # PUSH-EXCLUDE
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
    game = assets_root(fid) / "portrait.png"
    path = draft if draft.is_file() else (game if game.is_file() else None)
    return {
        "x": float(crop.get("x", 171)),
        "y": float(crop.get("y", 90)),
        "s": float(crop.get("s", 170)),
        "clip": crop.get("clip") or "idle",
        "cel": int(crop.get("cel", 0)),
        "has_shot": path is not None,
        "url": f"/portrait/{fid}?v={int(path.stat().st_mtime_ns)}" if path else "",
        "dirty": bool(crop.get("dirty")),
    }


def find_slot(fighter: dict, clip: str) -> dict | None:
    for g in fighter.get("groups") or []:
        for s in g["slots"]:
            if s["id"] == clip:
                return s
    return None
