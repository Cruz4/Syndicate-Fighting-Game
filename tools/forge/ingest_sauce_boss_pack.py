"""Replace Sauce Boss move art from Sauce_Boss_Full_56_Moves and push to the game."""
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
    / "SauceBoss_Chatgpt"
    / "Sauce_Boss_Full_56_Moves"
    / "Sauce_Boss"
    / "moves"
)
FID = "sauce_boss"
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
FX_CLIPS = set()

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


def load_meta(folder: Path) -> dict:
    for name in ("manifest.json", "clip.json"):
        p = folder / name
        if p.is_file():
            try:
                return json.loads(p.read_text(encoding="utf-8"))
            except json.JSONDecodeError:
                return {}
    return {}


def pngs_for(folder: Path, meta: dict) -> list[Path]:
    ordered: list[Path] = []
    for row in meta.get("frames") or []:
        rel = ""
        if isinstance(row, dict):
            rel = str(row.get("file") or "")
        elif isinstance(row, str):
            rel = row
        if not rel:
            continue
        p = folder / rel
        if p.is_file():
            ordered.append(p)
    if ordered:
        return ordered
    found = [p for p in folder.rglob("*.png") if p.is_file() and not p.name.startswith(".")]
    found = [p for p in found if "_n" not in p.stem.lower() and "atlas" not in p.name.lower() and not p.name.lower().startswith("source_")]
    return sorted(found, key=_natural)


def timing_for(raw: dict, clip: str, meta: dict) -> tuple[int | None, int | None, int | None]:
    ticks = meta.get("gameplay_ticks")
    if isinstance(ticks, list) and len(ticks) >= 3:
        try:
            return int(ticks[0]), int(ticks[1]), int(ticks[2])
        except (TypeError, ValueError):
            pass
    for bag in (raw.get("specials") or [], (raw.get("normals") or {}).values()):
        rows = bag if isinstance(bag, list) else [bag]
        for row in rows:
            if not isinstance(row, dict):
                continue
            if str(row.get("clip") or "") != clip:
                continue
            su = row.get("startup")
            ac = row.get("active")
            rc = row.get("recovery")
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
    folders = sorted([p for p in PACK.iterdir() if p.is_dir()], key=lambda p: p.name)
    if not folders:
        raise SystemExit("No action folders in %s" % PACK)
    raw = load_fighter_raw(FID) or {}
    done = 0
    missing = []
    for folder in folders:
        meta = load_meta(folder)
        clip = str(meta.get("clip") or "").strip()
        if not clip:
            clip = re.sub(r"^\d+_", "", folder.name)
        kind = "fx" if meta.get("fx") or clip in FX_CLIPS else "clip"
        pngs = pngs_for(folder, meta)
        if not pngs:
            missing.append(folder.name)
            print("skip (no pngs)", folder.name)
            continue
        loop = bool(meta.get("loop", clip in LOOPS))
        name = str(meta.get("name") or clip)
        if not ensure_slot(FID, clip, kind, loop, name):
            print("skip (other fighter's move)", folder.name, "->", clip)
            continue
        images = [(p.name, p.read_bytes()) for p in pngs]
        entry = add_frames(FID, clip, images, kind=kind, mode="replace", commit=False)
        n = int(entry.get("_added") or len(pngs))
        su, ac, rc = timing_for(raw, clip, meta)
        ticks = smart_ticks(n, startup=su, active=ac, recovery=rc, loop=loop, cls="loco_idle" if loop else "quick")
        set_ticks(FID, clip, ticks, kind=kind, commit=False)
        update_clip_meta(FID, clip, {"loop": loop, "desc": str(meta.get("action") or "")[:400]}, kind=kind, commit=False)
        pushed = push_clip(FID, clip, kind=kind, live=False)
        print("placed", folder.name, "->", kind, clip, pushed.get("frames"), "cels")
        done += 1
    touch_live([FID])
    print("installed", done, "actions; empty folders", missing)
    return 0 if done else 2


if __name__ == "__main__":
    raise SystemExit(main())
