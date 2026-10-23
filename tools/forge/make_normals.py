"""Bake Sprite Fusion-style _n.png maps next to fighter cels.

    python tools/forge/make_normals.py --fighter byte_brawler --clips idle
    python tools/forge/make_normals.py --fighter byte_brawler
    python tools/forge/make_normals.py --all
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE / "bridges"))

from bridges.sprite_normals import sibling_normal_path, write_normal  # noqa: E402
from paths import FIGHTERS, ROOT  # noqa: E402

ASSETS = ROOT / "game" / "assets" / "fighters"


def _cel_paths(fighter: dict) -> list[Path]:
    out: list[Path] = []
    seen: set[str] = set()
    for clip in (fighter.get("clips") or {}).values():
        if not isinstance(clip, dict):
            continue
        for raw in clip.get("frames") or []:
            p = str(raw).replace("res://", "")
            if p.endswith("_n.png") or "/_n" in p:
                continue
            full = ROOT / "game" / p
            key = str(full.resolve()) if full.exists() else str(full)
            if key in seen:
                continue
            seen.add(key)
            if full.is_file():
                out.append(full)
    return out


def bake(fid: str, clips: list[str] | None = None, force: bool = False) -> int:
    js = FIGHTERS / ("%s.json" % fid)
    if not js.is_file():
        print("missing", js)
        return 0
    data = json.loads(js.read_text(encoding="utf-8"))
    if clips:
        keep = set(clips)
        clipped = {"clips": {k: v for k, v in (data.get("clips") or {}).items() if k in keep}}
        paths = _cel_paths(clipped)
    else:
        paths = _cel_paths(data)
    n = 0
    for src in paths:
        dest = sibling_normal_path(src)
        if dest.is_file() and not force:
            continue
        write_normal(src, dest)
        n += 1
        print("  ", dest.relative_to(ROOT))
    return n


def main() -> int:
    p = argparse.ArgumentParser()
    p.add_argument("--fighter")
    p.add_argument("--clips", help="comma clip names")
    p.add_argument("--all", action="store_true")
    p.add_argument("--force", action="store_true")
    args = p.parse_args()
    clips = [c.strip() for c in args.clips.split(",")] if args.clips else None
    ids = [args.fighter] if args.fighter else []
    if args.all:
        ids = [p.stem for p in FIGHTERS.glob("*.json")]
    if not ids:
        print("pass --fighter NAME or --all")
        return 2
    total = 0
    for fid in ids:
        print("--", fid)
        total += bake(fid, clips, args.force)
    print("wrote", total, "normal maps")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
