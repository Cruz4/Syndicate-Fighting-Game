"""Apply the ChatGPT Commodious pack to commodious_spells (skip the old/ folder)."""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PACK = ROOT / "Characters" / "ChatGPT w Bible for characters and moveset" / "Commodious Spells_Chatgpt"
SKIP_DIRS = {"old"}
PREFERRED_DIRS = {"CommodiousSpells_New_8_Actions_100_Frames"}
FID = "commodious_spells"
LOOP = {"stand_block", "crouch_block", "idle", "select", "walk_forward", "walk_backward", "run", "charge", "air_tumble"}
# Brief timings for clips that already have live JSON (keep these, do not invent).
LIVE_PHASE = {
    "light_quick": (5, 4, 8),
    "light_b": (5, 4, 8),
    "light_c": (6, 4, 11),
    "elbow": (5, 4, 10),
    "heavy_b": (9, 4, 13),
    "heavy_normal": (13, 4, 13),
    "crouch_light": (5, 4, 8),
    "low_sweep": (9, 5, 13),
    "crouch_heavy": (13, 6, 13),
    "uppercut": (7, 4, 18),
    "air_l": (5, 9, 8),
    "air_m": (9, 9, 12),
    "air_h": (9, 9, 19),
    "air_k": (7, 9, 16),
}

sys.path.insert(0, str(ROOT / "tools" / "sprite_studio"))
from catalog import load_fighter_raw, load_manifest, save_json, save_manifest, FIGHTERS  # noqa: E402
from engine import add_frames, push_clip, set_ticks  # noqa: E402


def natural_key(p: Path):
    return [int(t) if t.isdigit() else t.lower() for t in re.split(r"(\d+)", p.name)]


def distribute(total: int, n: int) -> list[int]:
    if n <= 0:
        return []
    total = max(n, int(total))
    base, rem = divmod(total, n)
    out = [base] * n
    for i in range(rem):
        out[n - 1 - i] += 1
    return [max(1, t) for t in out]


def infer_clip(folder: Path, meta: dict) -> str:
    clip = str(meta.get("clip") or "").strip()
    if clip:
        return clip
    name = folder.name
    m = re.search(r"(?:^\d+_|(?:CommodiousSpells_\d+_))([a-z0-9_]+)$", name, re.I)
    if m:
        return m.group(1).lower()
    return name.lower()


def collect_jobs() -> list[dict]:
    jobs: dict[str, dict] = {}
    roots = [PACK]
    extra = PACK / "CommodiousSpells_New_8_Actions_100_Frames"
    if extra.is_dir():
        roots.append(extra)
    for root in roots:
        preferred = root.name in PREFERRED_DIRS
        for folder in sorted(root.iterdir(), key=lambda p: p.name.lower()):
            if not folder.is_dir() or folder.name in SKIP_DIRS or folder.name in PREFERRED_DIRS:
                continue
            anims = [p for p in folder.rglob("animation.json") if "\\old\\" not in str(p) and "/old/" not in str(p).replace("\\", "/")]
            if not anims:
                continue
            meta = json.loads(anims[0].read_text(encoding="utf-8"))
            clip = infer_clip(folder, meta)
            frames_dir = anims[0].parent / "frames"
            pngs = sorted(frames_dir.glob("*.png"), key=natural_key) if frames_dir.is_dir() else []
            if not pngs:
                pngs = sorted((p for p in folder.rglob("*.png") if "preview" not in {x.lower() for x in p.parts}), key=natural_key)
            if not pngs:
                print(f"  skip {folder.name}: no frames")
                continue
            cand = {"clip": clip, "folder": folder, "meta": meta, "pngs": pngs, "preferred": preferred}
            prev = jobs.get(clip)
            if prev is None or (preferred and not prev.get("preferred")) or (preferred == prev.get("preferred") and len(pngs) > len(prev["pngs"])):
                jobs[clip] = cand
    return [jobs[k] for k in sorted(jobs)]


def ticks_for(clip: str, n: int, meta: dict) -> tuple[list[int], list[str], tuple[int, int, int] | None]:
    raw_ticks = meta.get("cel_duration_ticks")
    if isinstance(raw_ticks, list) and len(raw_ticks) >= n:
        ticks = [max(1, int(t)) for t in raw_ticks[:n]]
    else:
        ticks = []
    counts = meta.get("phase_cel_counts")
    phase = meta.get("phase_ticks") or {}
    live = LIVE_PHASE.get(clip)
    if live:
        su, ac, rc = live
    elif phase:
        su = int(phase.get("startup") or 0)
        ac = int(phase.get("active") or 0)
        rc = int(phase.get("recovery") or 0)
        if su + ac + rc <= 0:
            live_tuple = None
            if not ticks:
                ticks = [3] * n
            return ticks, [""] * n, live_tuple
    else:
        if not ticks:
            ticks = [3] * n
        return ticks, [""] * n, None
    names = ["startup"] * n
    if isinstance(counts, list) and sum(int(x) for x in counts) == n:
        ticks = distribute(su, int(counts[0])) + distribute(ac, int(counts[1])) + distribute(rc, int(counts[2]))
        names = (["startup"] * int(counts[0]) + ["active"] * int(counts[1]) + ["recovery"] * int(counts[2]))
    elif not ticks:
        ticks = distribute(su + ac + rc, n)
        cut_a = max(1, round(n * su / max(1, su + ac + rc)))
        cut_b = max(cut_a + 1, cut_a + max(1, round(n * ac / max(1, su + ac + rc))))
        names = ["startup" if i < cut_a else ("active" if i < cut_b else "recovery") for i in range(n)]
    else:
        names = []
        acc = 0
        for t in ticks:
            acc += t
            if acc <= su:
                names.append("startup")
            elif acc <= su + ac:
                names.append("active")
            else:
                names.append("recovery")
        while len(names) < n:
            names.append("recovery")
    return ticks[:n], names[:n], (su, ac, rc)


def apply_job(job: dict) -> int:
    clip = job["clip"]
    pngs = job["pngs"]
    meta = job["meta"]
    n = len(pngs)
    ticks, phases, live = ticks_for(clip, n, meta)
    images = [(p.name, p.read_bytes()) for p in pngs]
    entry = add_frames(FID, clip, images, kind="clip", mode="replace", commit=False)
    added = int(entry.get("_added") or 0)
    frames = entry.get("frames") or []
    phase_map = []
    for i, fr in enumerate(frames):
        ph = phases[i] if i < len(phases) else ""
        if ph in ("startup", "active", "recovery"):
            phase_map.append({"id": fr.get("id"), "phase": ph})
    set_ticks(FID, clip, ticks, kind="clip", commit=False, phases=phase_map or None)
    manifest = load_manifest(FID)
    row = (manifest.get("clips") or {}).get(clip) or {}
    row["loop"] = bool(meta.get("loop")) or clip in LOOP
    row["dirty"] = True
    if live:
        row["startup"], row["active"], row["recovery"] = live
    manifest.setdefault("clips", {})[clip] = row
    save_manifest(FID, manifest)
    push_clip(FID, clip, kind="clip", live=False)
    return added


def apply_named(clip: str, pngs: list[Path], ticks: list[int] | None = None, loop: bool = False, desc: str = "") -> int:
    images = [(p.name, p.read_bytes()) for p in pngs]
    n = len(images)
    entry = add_frames(FID, clip, images, kind="clip", mode="replace", commit=False)
    added = int(entry.get("_added") or 0)
    hold = ticks[:n] if ticks and len(ticks) >= n else [2] * n
    set_ticks(FID, clip, hold, kind="clip", commit=False)
    manifest = load_manifest(FID)
    row = (manifest.get("clips") or {}).get(clip) or {}
    row["loop"] = loop
    row["dirty"] = True
    if desc:
        row["desc"] = desc
    manifest.setdefault("clips", {})[clip] = row
    save_manifest(FID, manifest)
    push_clip(FID, clip, kind="clip", live=False)
    return added


def fill_surge() -> int:
    """Pack has no surge folder (22 reflect → 35 uppercut). Build 16 cels from his charge."""
    root = ROOT / "game" / "assets" / "fighters" / FID
    idle = root / "idle" / "00.png"
    charge = [root / "charge" / f"{i:02d}.png" for i in range(5)]
    missing = [p for p in [idle, *charge] if not p.is_file()]
    if missing:
        raise SystemExit("surge source missing: " + ", ".join(str(p) for p in missing))
    order = ["idle", 0, 0, 1, 1, 2, 2, 3, 4, 4, 3, 2, 1, 0, 0, 0]
    pngs = [idle if i == "idle" else charge[i] for i in order]
    return apply_named(
        "surge",
        pngs,
        ticks=[2] * 16,
        loop=False,
        desc="Comeback flash, glow, power-up pose",
    )


def patch_5m() -> None:
    raw = load_fighter_raw(FID)
    n = raw.setdefault("normals", {}).setdefault("5M", {})
    n["clip"] = "elbow"
    n["startup"] = 5
    n["active"] = 4
    n["recovery"] = 10
    n["level"] = "mid"
    n["air"] = False
    n["tier"] = "M"
    n.setdefault("cels", [4, 6])
    save_json(FIGHTERS / f"{FID}.json", raw)


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", default="", help="comma clip ids, e.g. surge,knockout")
    args = ap.parse_args()
    only = {x.strip() for x in args.only.split(",") if x.strip()}
    if not PACK.is_dir():
        raise SystemExit(f"missing pack: {PACK}")
    jobs = collect_jobs()
    if only:
        jobs = [j for j in jobs if j["clip"] in only]
    print(f"applying {len(jobs)} clips from {PACK.name}")
    seen = {j["clip"] for j in jobs}
    for job in jobs:
        n = apply_job(job)
        print(f"  {job['clip']:22} {n:3} cels  from {job['folder'].relative_to(PACK)}")
    if (not only or "surge" in only) and "surge" not in seen:
        try:
            n = fill_surge()
            print(f"  {'surge':22} {n:3} cels  from charge + idle (no pack folder)")
        except SystemExit as err:
            print(f"  surge skipped: {err}")
    if not only:
        patch_5m()
    raw = load_fighter_raw(FID)
    clips = raw.get("clips") or {}
    filled = [k for k, v in clips.items() if v.get("frames")]
    empty = [k for k, v in clips.items() if not v.get("frames")]
    print(f"done  commodious_spells clips with art: {len(filled)}")
    if empty:
        print("still empty (not in this pack): " + ", ".join(empty))


if __name__ == "__main__":
    main()
