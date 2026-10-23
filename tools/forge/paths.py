"""Repo paths for the forge worker."""
from __future__ import annotations

import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
FIGHTERS = ROOT / "game" / "data" / "fighters"
DATA = ROOT / "game" / "data"


def replace_file(src: Path, dest: Path, tries: int = 14) -> None:
    """Atomic replace that survives Windows sharing locks (WinError 5 / 32).

    Godot and the HUD keep opening job.json while the worker writes it. On Windows
    Path.replace then raises Access Denied and used to fail the whole fighter job.
    """
    delay = 0.05
    last: OSError | None = None
    for _ in range(tries):
        try:
            src.replace(dest)
            return
        except OSError as exc:
            win = getattr(exc, "winerror", None)
            if win not in (5, 32) and exc.errno not in (13, 16):
                raise
            last = exc
            time.sleep(delay)
            delay = min(0.55, delay * 1.55)
    try:
        dest.write_bytes(src.read_bytes())
        src.unlink(missing_ok=True)
    except OSError:
        if last is not None:
            raise last
        raise
