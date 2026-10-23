"""Headless Godot checks for a roster or single forge fighter (clips exist, sim connects).

  python run_playback_audit.py
  python run_playback_audit.py --fighter byte_brawler
  python run_playback_audit.py --forge JOB_ID
"""
from __future__ import annotations

import argparse
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
GAME = ROOT / "game"


def _godot() -> str:
    for hint in (
        ROOT / "tools" / "godot_path.txt",
        Path.home() / ".config" / "godot" / "path.txt",
    ):
        if hint.is_file():
            p = hint.read_text(encoding="utf-8").strip()
            if p and Path(p).is_file():
                return p
    return "godot"


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--fighter", help="Roster id for move_audit.gd")
    ap.add_argument("--forge", help="Forge job id (runs clip_audit subset via env)")
    args = ap.parse_args()
    godot = _godot()
    scripts = []
    if args.fighter:
        scripts.append(("move_audit", ["--", "--only=%s" % args.fighter]))
    elif args.forge:
        scripts.append(("forge_playback_audit", ["--", "--forge=%s" % args.forge]))
    else:
        scripts.append(("clip_audit", []))
        scripts.append(("move_audit", []))
    fails = 0
    for name, extra in scripts:
        script = GAME / "tests" / ("%s.gd" % name)
        if not script.is_file():
            print("skip missing", script)
            continue
        cmd = [godot, "--headless", "--path", str(GAME), "--script", "res://tests/%s.gd" % name] + extra
        print("run", " ".join(cmd))
        r = subprocess.run(cmd, cwd=str(GAME))
        if r.returncode != 0:
            fails += 1
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()
