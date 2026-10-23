"""One design-style draw through local http preset; writes tools/forge/_local_draw_test.png."""
from __future__ import annotations

import sys
from io import BytesIO
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import image_client
import local_probe
import policy
import register
from PIL import Image

OUT = HERE / "_local_draw_test.png"


def main() -> None:
    cfg = policy.load_config()
    preset = str(cfg.get("preset") or "")
    url = str((cfg.get("http") or {}).get("url") or "")
    print("preset:", preset, "url:", url, "director_offline:", cfg.get("director_offline"))
    probe = local_probe.probe(url, timeout=5.0)
    print("local_sd:", probe)
    if preset != "http":
        raise SystemExit("config.local.json missing or preset is not http")
    if not probe.get("ok"):
        raise SystemExit("Local SD not up: %s" % probe.get("error"))
    prompt = (
        "Original fighting-game character. Side view, facing right, full body. "
        "Cyberpunk hacker in yellow visor and blue windbreaker. Transparent background, cel shaded. "
        "Exactly one character, neutral guard stance."
    )
    print("drawing…")
    png = image_client.draw(cfg, prompt, [])
    im = Image.open(BytesIO(png)).convert("RGBA")
    try:
        im = register.knock_background(im)
    except ValueError as exc:
        print("knock_background:", exc)
    im.save(OUT, format="PNG")
    print("saved", OUT, "size", im.size, "bytes", OUT.stat().st_size)


if __name__ == "__main__":
    main()
