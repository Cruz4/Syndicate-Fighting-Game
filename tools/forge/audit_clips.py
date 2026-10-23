"""Re-run pixel + combat QA on existing clip PNGs (forge jobs or roster fighters).

Usage:
  python audit_clips.py --forge JOB_ID
  python audit_clips.py --fighter byte_brawler
  python audit_clips.py --fighter byte_brawler --repair-list
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

import clip_qa
import combat_qa
import register
from paths import FIGHTERS, ROOT

GAME = ROOT / "game"
FORGE_STORAGE_NOTE = ROOT / "tools" / "sprite_studio" / "workspace" / "forge_storage.txt"


def _game_res_path(rel: str) -> Path | None:
    if not str(rel).startswith("res://"):
        return None
    return GAME / Path(str(rel)[6:])


def _forge_storage() -> Path:
    if FORGE_STORAGE_NOTE.is_file():
        return Path(FORGE_STORAGE_NOTE.read_text(encoding="utf-8").strip())
    return GAME


def _load_doc_fighter(fid: str) -> dict:
    return json.loads((FIGHTERS / f"{fid}.json").read_text(encoding="utf-8"))


def _idle_boxes(doc: dict) -> dict | None:
    clip = (doc.get("clips") or {}).get("idle") or {}
    frames = clip.get("frames") or []
    if not frames:
        return None
    path = _game_res_path(str(frames[0]))
    if not path or not path.is_file():
        return None
    return register.measure_boxes(Image.open(path).convert("RGBA"))


def _iter_clips(doc: dict) -> list[str]:
    keys = list((doc.get("clips") or {}).keys())
    for s in doc.get("specials") or []:
        c = s.get("clip")
        if c and c not in keys:
            keys.append(str(c))
    return keys


def _frames_for(doc: dict, key: str) -> list[Image.Image]:
    clip = (doc.get("clips") or {}).get(key) or {}
    out: list[Image.Image] = []
    for rel in clip.get("frames") or []:
        p = _game_res_path(str(rel))
        if p and p.is_file():
            out.append(Image.open(p).convert("RGBA"))
    return out


def _maybe_doctor(write: bool, dest: Path, key: str) -> None:
    if not write:
        return
    import doctor

    report = getattr(clip_qa.review_clip, "last_report", None)
    if report:
        doctor.merge_job(dest, key, report)


def audit_fighter(fid: str, repair_list: bool, write_doctor: bool = False) -> int:
    doc = _load_doc_fighter(fid)
    idle_boxes = _idle_boxes(doc)
    used: dict[str, str] = {}
    fails = 0
    idle_clip = (doc.get("clips") or {}).get("idle") or {}
    idle_frames = idle_clip.get("frames") or []
    ident = _game_res_path(str(idle_frames[0])) if idle_frames else Path()
    dest = ROOT / "tools" / "forge" / "audit" / fid
    for key in _iter_clips(doc):
        frames = _frames_for(doc, key)
        if not frames:
            continue
        sig = combat_qa.clip_sig(frames)
        pix, msg = clip_qa.review_clip(
            ident if ident.is_file() else frames[0],
            frames,
            key,
            doc=doc,
            idle_boxes=idle_boxes,
            used_sigs=used,
        )
        used[sig] = key
        _maybe_doctor(write_doctor, dest, key)
        if pix == "repair":
            fails += 1
            print("FAIL %s: %s" % (key, msg))
            if repair_list:
                print("  redraw: python tools/forge/redraw.py gen %s --only %s --redo" % (fid, key))
        else:
            print("ok   %s" % key)
    if write_doctor:
        print("doctor.json -> %s" % (dest / "doctor.json"))
    return fails


def audit_forge_job(job_id: str, storage: Path, repair_list: bool, write_doctor: bool = False) -> int:
    work = storage / "forge" / "jobs" / job_id / "fighter.json"
    if not work.is_file():
        print("no fighter.json for job", job_id, "under", storage)
        return 1
    doc = json.loads(work.read_text(encoding="utf-8"))
    fid = str(doc.get("id") or job_id)
    idle_boxes = None
    idle_dir = storage / "forge" / "fighters" / fid / "v1" / "idle"
    if idle_dir.is_dir():
        pngs = sorted(idle_dir.glob("*.png"))
        if pngs:
            idle_boxes = register.measure_boxes(Image.open(pngs[0]).convert("RGBA"))
    used = dict(doc.get("clip_sigs") or {})
    fails = 0
    ident = storage / "forge" / "jobs" / job_id / "identity.png"
    for key in _iter_clips(doc):
        vdir = storage / "forge" / "fighters" / fid / "v1" / key
        if not vdir.is_dir():
            continue
        frames = [Image.open(p).convert("RGBA") for p in sorted(vdir.glob("*.png"))]
        if not frames:
            continue
        pix, msg = clip_qa.review_clip(
            ident if ident.is_file() else frames[0],
            frames,
            key,
            doc=doc,
            idle_boxes=idle_boxes,
            used_sigs=used,
        )
        sig = combat_qa.clip_sig(frames)
        used[sig] = key
        dest = storage / "forge" / "jobs" / job_id
        _maybe_doctor(write_doctor, dest, key)
        if pix == "repair":
            fails += 1
            print("FAIL %s: %s" % (key, msg))
            if repair_list:
                print("  re-run forge clip or: redraw.py gen %s --only %s --redo" % (fid, key))
        else:
            print("ok   %s" % key)
    if write_doctor:
        print("doctor.json -> %s" % (storage / "forge" / "jobs" / job_id / "doctor.json"))
    return fails


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--fighter", help="Roster fighter id (game JSON)")
    ap.add_argument("--forge", help="Forge job id under tools/forge/jobs/")
    ap.add_argument("--repair-list", action="store_true", help="Print redraw commands for failures")
    ap.add_argument("--doctor", action="store_true", help="Write ssc-style doctor.json with defect numbers")
    ap.add_argument("--storage", help="Godot user data root (default: forge_storage.txt or game/)")
    args = ap.parse_args()
    storage = Path(args.storage) if args.storage else _forge_storage()
    if args.forge:
        fails = audit_forge_job(args.forge, storage, args.repair_list, args.doctor)
    elif args.fighter:
        fails = audit_fighter(args.fighter, args.repair_list, args.doctor)
    else:
        ap.error("pass --fighter or --forge")
        return
    print("done: %d clip(s) failed QA" % fails)
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()
