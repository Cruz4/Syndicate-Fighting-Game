"""One-shot: put the approved Doo identity on Versus and throw out Turbo stick-figures."""
from __future__ import annotations

import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import pack  # noqa: E402

STORAGE = Path.home() / "AppData" / "Roaming" / "Godot" / "app_userdata" / "Syndicate Fighting Game"
FID = "doo_622ab9"


def main() -> None:
    ident = STORAGE / "forge" / "jobs" / FID / "identity.png"
    if not ident.is_file():
        raise SystemExit("missing identity.png")
    paths = [
        STORAGE / "forge" / "fighters" / FID / "fighter.json",
        STORAGE / "forge" / "fighters" / FID / "v1" / "fighter.json",
        STORAGE / "forge" / "jobs" / FID / "fighter.json",
    ]
    for path in paths:
        if not path.is_file():
            continue
        doc = json.loads(path.read_text(encoding="utf-8"))
        pack.reset_to_identity(STORAGE, FID, ident, doc)
        path.write_text(json.dumps(doc), encoding="utf-8")
        print("reset", path)

    public = STORAGE / "forge" / "fighters" / FID / "fighter.json"
    scale = 1.0
    if public.is_file():
        try:
            scale = float((json.loads(public.read_text(encoding="utf-8")) or {}).get("scale") or 1.0)
        except (json.JSONDecodeError, OSError, TypeError, ValueError):
            scale = 1.0
    job_path = STORAGE / "forge" / "jobs" / FID / "job.json"
    job = json.loads(job_path.read_text(encoding="utf-8"))
    job.update(
        {
            "accepted": [],
            "qa_failed": [],
            "cursor": 0,
            "running": False,
            "state": "generating_clips",
            "hold_until": 0,
            "complete": False,
            "playable": True,
            "clip_sigs": {},
            "speed_queue": False,
            "preset": "horde",
            "image_model": "",
            "scale": scale,
            "message": "Redrawing every move on free AI Horde FLUX. Versus shows the approved design until a move passes.",
        }
    )
    job_path.write_text(json.dumps(job), encoding="utf-8")
    print("job reset scale", scale)
    idle = STORAGE / "forge" / "fighters" / FID / "v1" / "idle"
    print("idle frames", sorted(p.name for p in idle.glob("*.png")))
    leftover = 0
    root = STORAGE / "forge" / "fighters" / FID / "v1"
    for child in root.iterdir():
        if child.is_dir() and child.name != "idle":
            leftover += len(list(child.glob("*.png")))
    print("other v1 pngs left", leftover)


if __name__ == "__main__":
    main()
