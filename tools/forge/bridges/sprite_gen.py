"""Call aldegad/sprite-gen without changing Syndicate's per-cel 512 packs.

sprite-gen atlases stay an intermediate. After extract/compose we unpack
frames, register them onto (256, 430), and write clip folders the game
already loads.
"""
from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
FORGE = HERE.parent
ROOT = FORGE.parents[1]
VENDOR = ROOT / "tools" / "vendor" / "sprite-gen"

# Import register without requiring the vendor package.
sys.path.insert(0, str(FORGE))
import register  # noqa: E402


def sprite_gen_cmd() -> list[str] | None:
    exe = shutil.which("sprite-gen")
    if exe:
        return [exe]
    venv_py = VENDOR / ".venv" / ("Scripts" if os.name == "nt" else "bin") / ("python.exe" if os.name == "nt" else "python")
    if venv_py.is_file():
        return [str(venv_py), "-m", "sprite_gen"]
    if (VENDOR / "pyproject.toml").is_file():
        return [sys.executable, "-m", "sprite_gen"]
    return None


def run_sprite_gen(args: list[str], cwd: Path | None = None) -> subprocess.CompletedProcess:
    cmd = sprite_gen_cmd()
    if cmd is None:
        raise FileNotFoundError(
            "sprite-gen is not installed. From tools/vendor/sprite-gen run:\n"
            "  python -m venv .venv && .venv\\Scripts\\pip install -e ."
        )
    return subprocess.run(cmd + args, cwd=str(cwd or VENDOR), check=True)


def cutout(src: Path, dest: Path) -> Path:
    """Chroma / white cutout. Prefers sprite-gen; falls back to forge register."""
    dest.parent.mkdir(parents=True, exist_ok=True)
    if sprite_gen_cmd() is not None:
        run_sprite_gen(["cutout", str(src), "--out", str(dest), "--white-check"])
        return dest
    im = Image.open(src)
    clean = register.place_clean(im.convert("RGBA"), 1.0, "ground")
    clean.save(dest)
    return dest


def unpack_atlas_to_cels(run_dir: Path, dest_root: Path, clip_map: dict[str, str] | None = None) -> dict[str, list[Path]]:
    """Read sprite-gen manifest.json and write registered 512 cels.

    clip_map remaps sprite-gen state names to Syndicate clip names
    (e.g. {"walk": "walk_forward", "attack": "heavy_normal"}).
    """
    from PIL import Image

    manifest_path = run_dir / "manifest.json"
    if not manifest_path.is_file():
        raise FileNotFoundError("no manifest.json in %s" % run_dir)
    man = json.loads(manifest_path.read_text(encoding="utf-8"))
    sheet_name = (man.get("game_input") or {}).get("atlas") or "sprite-sheet-alpha.png"
    sheet_path = run_dir / sheet_name
    if not sheet_path.is_file():
        sheet_path = run_dir / "sprite-sheet-alpha.png"
    sheet = Image.open(sheet_path).convert("RGBA")
    layout = man.get("frame_layout") or man.get("manifest", {}).get("frame_layout") or {}
    rows = layout.get("rows") or []
    written: dict[str, list[Path]] = {}
    for row in rows:
        state = str(row.get("state") or row.get("name") or "clip")
        clip = (clip_map or {}).get(state, state)
        rects = row.get("frames") or row.get("rects") or []
        folder = dest_root / clip
        folder.mkdir(parents=True, exist_ok=True)
        paths: list[Path] = []
        for i, rect in enumerate(rects):
            if isinstance(rect, dict):
                x, y = int(rect.get("x", 0)), int(rect.get("y", 0))
                w, h = int(rect.get("w", rect.get("width", 0))), int(rect.get("h", rect.get("height", 0)))
            else:
                x, y, w, h = [int(v) for v in rect[:4]]
            cell = sheet.crop((x, y, x + w, y + h))
            placed = register.place_clean(cell, 1.0, "ground")
            out = folder / ("%02d.png" % i)
            placed.save(out)
            paths.append(out)
        written[clip] = paths
    return written


def default_state_map() -> dict[str, str]:
    return {
        "idle": "idle",
        "walk": "walk_forward",
        "run": "dash",
        "jump": "jump",
        "attack": "heavy_normal",
        "crouch": "crouch",
        "block": "stand_block",
    }


# Pillow import after register so a missing vendor never hides register errors.
from PIL import Image  # noqa: E402
