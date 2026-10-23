"""Overwrite Razor Veil clips from RazorVeil_All_57_Actions and push to the game."""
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
    / "Razor Veil_Chatgpt"
    / "RazorVeil_All_57_Actions"
    / "animations"
)
FID = "razor_veil"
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
    "air_tumble",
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


def load_pack_manifest() -> dict:
    p = PACK.parent / "manifest.json"
    try:
        data = json.loads(p.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return {}
    return data if isinstance(data, dict) else {}


def pngs_for(folder: Path) -> list[Path]:
    frames = folder / "frames"
    hunt = frames if frames.is_dir() else folder
    found = [
        p
        for p in hunt.glob("*.png")
        if p.is_file()
        and not p.stem.lower().endswith("_n")
        and "atlas" not in p.name.lower()
        and not p.name.lower().startswith("source_")
    ]
    return sorted(found, key=_natural)


def timing_for(raw: dict, clip: str) -> tuple[int | None, int | None, int | None]:
    bags: list = []
    specials = raw.get("specials")
    if isinstance(specials, list):
        bags.append(specials)
    elif isinstance(specials, dict):
        bags.append(specials.values())
    normals = raw.get("normals")
    if isinstance(normals, dict):
        bags.append(normals.values())
    for key, row in raw.items():
        if isinstance(row, dict) and row.get("clip"):
            bags.append([row])
    for rows in bags:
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


def main() -> int:
    if not PACK.is_dir():
        raise SystemExit("Pack not found: %s" % PACK)
    listed = {str(row.get("action") or ""): row for row in (load_pack_manifest().get("actions") or []) if isinstance(row, dict)}
    folders = sorted([p for p in PACK.iterdir() if p.is_dir()], key=lambda p: p.name)
    raw = load_fighter_raw(FID) or {}
    done = 0
    missing = []
    for folder in folders:
        clip = folder.name.strip()
        meta = listed.get(clip) or {}
        pngs = pngs_for(folder)
        if not pngs:
            missing.append(folder.name)
            print("skip (no pngs)", folder.name)
            continue
        loop = clip in LOOPS or bool(meta.get("loop"))
        name = str(meta.get("name") or clip)
        if not ensure_slot(FID, clip, "clip", loop, name):
            print("skip (other fighter's move)", folder.name, "->", clip)
            continue
        images = [(p.name, p.read_bytes()) for p in pngs]
        entry = add_frames(FID, clip, images, kind="clip", mode="replace", commit=False)
        n = int(entry.get("_added") or len(pngs))
        su, ac, rc = timing_for(raw, clip)
        ticks = smart_ticks(n, startup=su, active=ac, recovery=rc, loop=loop, cls="loco_idle" if loop else "quick")
        set_ticks(FID, clip, ticks, kind="clip", commit=False)
        update_clip_meta(
            FID,
            clip,
            {"loop": loop, "desc": str(meta.get("name") or clip)[:400]},
            kind="clip",
            commit=False,
        )
        pushed = push_clip(FID, clip, kind="clip", live=False)
        print("placed", clip, pushed.get("frames"), "cels")
        done += 1
        raw = load_fighter_raw(FID) or raw
    touch_live([FID])
    print("installed", done, "actions; empty", missing)
    return 0 if done else 2


if __name__ == "__main__":
    raise SystemExit(main())
