"""Overwrite Nocturne clips from Nocturne_Chatgpt wherever this pack has pictures."""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
STUDIO = ROOT / "tools" / "sprite_studio"
PACK = (
    ROOT
    / "Characters"
    / "ChatGPT w Bible for characters and moveset"
    / "Nocturne_Chatgpt"
)
FID = "nocturne"
LOOPS = {
    "idle",
    "select",
    "walk_forward",
    "walk_backward",
    "run",
    "crouch",
    "stand_block",
    "crouch_block",
    "charge",
}
FX_NAME = {
    "cathedralportal": "cathedral_portal",
    "crimsonstagewave": "crimson_stage_wave",
    "lowspikes": "low_spikes",
    "vinylstorm": "vinyl_storm",
}

sys.path.insert(0, str(HERE))
sys.path.insert(0, str(STUDIO))

from engine import (  # noqa: E402
    add_frames,
    ensure_named_clip,
    load_fighter_raw,
    push_clip,
    set_ticks,
    smart_ticks,
    update_clip_meta,
)
from catalog import touch_live  # noqa: E402


def _natural(p: Path) -> list:
    return [int(t) if t.isdigit() else t.lower() for t in re.split(r"(\d+)", p.name)]


def snake(name: str) -> str:
    s = re.sub(r"^\d+[-_]", "", str(name or "").strip())
    s = s.replace("-", "_")
    return re.sub(r"[^a-z0-9_]+", "_", s.lower()).strip("_")


def load_json(path: Path) -> dict:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return {}
    return data if isinstance(data, dict) else {}


def resolve_png(rel: str, folder: Path) -> Path | None:
    rel = str(rel or "").replace("\\", "/")
    for cand in (PACK / rel, folder / rel, folder / Path(rel).name, folder / "frames" / Path(rel).name):
        if cand.is_file():
            return cand
    return None


def pngs_from_meta(folder: Path, meta: dict) -> tuple[list[Path], list[int] | None]:
    ordered: list[Path] = []
    for row in meta.get("frames") or []:
        rel = row.get("file") if isinstance(row, dict) else row
        p = resolve_png(str(rel or ""), folder)
        if p is not None:
            ordered.append(p)
    ticks = meta.get("cel_duration_ticks")
    if not isinstance(ticks, list):
        ticks = None
    if ordered:
        return ordered, ticks
    found = [
        p
        for p in folder.rglob("*.png")
        if p.is_file()
        and "_n" not in p.stem.lower()
        and "atlas" not in p.name.lower()
        and not p.name.lower().startswith("source_")
    ]
    return sorted(found, key=_natural), ticks


def timing_for(raw: dict, clip: str, meta: dict) -> tuple[int | None, int | None, int | None]:
    gp = meta.get("gameplay_timing_proposal") or {}
    if isinstance(gp, dict) and (gp.get("startup") is not None):
        return (
            int(gp.get("startup") or 0),
            int(gp.get("active") or 0),
            int(gp.get("recovery") or 0),
        )
    for bag in (raw.get("specials") or [], (raw.get("normals") or {}).values()):
        rows = bag if isinstance(bag, list) else [bag]
        for row in rows:
            if not isinstance(row, dict) or str(row.get("clip") or "") != clip:
                continue
            su, ac, rc = row.get("startup"), row.get("active"), row.get("recovery")
            if su is not None or ac is not None or rc is not None:
                return (
                    int(su) if su is not None else None,
                    int(ac) if ac is not None else None,
                    int(rc) if rc is not None else None,
                )
    return None, None, None


def ensure_slot(fid: str, clip: str, kind: str, loop: bool, name: str) -> bool:
    return ensure_named_clip(fid, clip, kind, loop, name) is not None


def place(clip: str, kind: str, pngs: list[Path], meta: dict, raw: dict) -> int:
    if not pngs:
        return 0
    loop = bool(meta.get("loop", clip in LOOPS))
    name = str(meta.get("action") or meta.get("name") or clip)
    if not ensure_slot(FID, clip, kind, loop, name):
        print("skip (other fighter's move)", clip)
        return 0
    images = [(p.name, p.read_bytes()) for p in pngs]
    entry = add_frames(FID, clip, images, kind=kind, mode="replace", commit=False)
    n = int(entry.get("_added") or len(pngs))
    holds = meta.get("cel_duration_ticks")
    if isinstance(holds, list) and len(holds) >= n:
        ticks = [max(1, int(h)) for h in holds[:n]]
    else:
        su, ac, rc = timing_for(raw, clip, meta)
        ticks = smart_ticks(n, startup=su, active=ac, recovery=rc, loop=loop, cls="loco_idle" if loop else "quick")
    set_ticks(FID, clip, ticks, kind=kind, commit=False)
    update_clip_meta(
        FID,
        clip,
        {"loop": loop, "desc": str(meta.get("description") or meta.get("action") or "")[:400]},
        kind=kind,
        commit=False,
    )
    pushed = push_clip(FID, clip, kind=kind, live=False)
    print("placed", kind, clip, pushed.get("frames"), "cels")
    return 1


def action_jobs() -> list[tuple[str, str, Path, dict]]:
    jobs = []
    for folder in sorted(PACK.iterdir(), key=lambda p: p.name):
        if not folder.is_dir() or folder.name in ("effects", "previews"):
            continue
        if not re.match(r"^\d+", folder.name):
            continue
        if folder.name == "02-walk":
            for sub, clip in (("forward", "walk_forward"), ("backward", "walk_backward")):
                child = folder / sub
                if child.is_dir():
                    jobs.append((clip, "clip", child, load_json(child / "animation.json") or load_json(folder / "animation.json")))
            continue
        clip = snake(folder.name)
        jobs.append((clip, "clip", folder, load_json(folder / "animation.json")))
    return jobs


def fx_jobs() -> list[tuple[str, str, Path, dict]]:
    jobs = []
    fx_root = PACK / "effects"
    if not fx_root.is_dir():
        return jobs
    listed = load_json(fx_root / "effects.json")
    rows = listed if isinstance(listed, list) else []
    by_name = {str(r.get("name") or "").lower(): r for r in rows if isinstance(r, dict)}
    for folder in sorted(fx_root.iterdir(), key=lambda p: p.name):
        if not folder.is_dir():
            continue
        key = FX_NAME.get(folder.name.lower().replace("_", "").replace("-", ""), snake(folder.name))
        meta = load_json(folder / "animation.json")
        extra = by_name.get(folder.name.lower()) or {}
        if extra:
            meta = {**extra, **meta}
        jobs.append((key, "fx", folder, meta))
    return jobs


def main() -> int:
    if not PACK.is_dir():
        raise SystemExit("Pack not found: %s" % PACK)
    raw = load_fighter_raw(FID) or {}
    done = 0
    missing = []
    for clip, kind, folder, meta in action_jobs() + fx_jobs():
        pngs, holds = pngs_from_meta(folder, meta)
        if holds and "cel_duration_ticks" not in meta:
            meta["cel_duration_ticks"] = holds
        if not pngs:
            missing.append("%s/%s" % (kind, clip))
            print("skip (no pngs)", folder.name)
            continue
        done += place(clip, kind, pngs, meta, raw)
    touch_live([FID])
    print("installed", done, "actions; empty", missing)
    return 0 if done else 2


if __name__ == "__main__":
    raise SystemExit(main())
