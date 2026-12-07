#!/usr/bin/env python3
"""Offline preview of the iso apartment (matches client grid + furni_catalog)."""
from __future__ import annotations

import json
import math
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "client" / "assets"
DATA = ROOT / "client" / "data"
OUT = Path("/opt/cursor/artifacts/studio-world-iso-preview.png")

TILE_W, TILE_H = 64, 32
GRID_W, GRID_H = 8, 6
PLAYER_GRID = (4, 3)


def grid_to_screen(gx: int, gy: int) -> tuple[float, float]:
    return ((gx - gy) * TILE_W * 0.5, (gx + gy) * TILE_H * 0.5)


def feet(gx: int, gy: int) -> tuple[float, float]:
    x, y = grid_to_screen(gx, gy)
    return x, y + TILE_H * 0.5


def build_depth_map(cols: int, rows: int) -> dict[tuple[int, int], int]:
    layers = 20 * 21
    base: dict[tuple[int, int], int] = {}
    idx = 1
    for i_row in range(1, rows + 1):
        i_col = 0
        for temp_row in range(i_row, 0, -1):
            i_col += 1
            base[(i_col - 1, temp_row - 1)] = idx * layers
            idx += 1
    for i_col in range(2, cols + 1):
        i_row = rows + 1
        for temp_col in range(i_col, cols + 1):
            i_row -= 1
            base[(temp_col - 1, i_row - 1)] = idx * layers
            idx += 1
    return base


def suffix_for_grid(gx: int, gy: int) -> str:
    if gx + gy >= 8:
        return "SE"
    if gx >= gy:
        return "SW"
    return "NW"


def load_png(path: Path) -> Image.Image | None:
    if path.is_file():
        return Image.open(path).convert("RGBA")
    return None


def paste_sprite(
    canvas: Image.Image,
    tex: Image.Image,
    gx: int,
    gy: int,
    sort_key: float,
    layers: list,
    scale: float = 1.0,
    feet_frac: float = 0.88,
) -> None:
    w, h = tex.size
    nw, nh = int(w * scale), int(h * scale)
    if scale != 1.0:
        tex = tex.resize((nw, nh), Image.Resampling.NEAREST)
    fx, fy = feet(gx, gy)
    px, py = int(fx - nw // 2), int(fy - nh * feet_frac)
    layers.append((sort_key, tex, px, py))


def main() -> None:
    depth = build_depth_map(GRID_W, GRID_H)
    catalog = json.loads((DATA / "furni_catalog.json").read_text())
    items = catalog["items"]
    placements = catalog["starter_placements"]

    margin = 120
    corners = [grid_to_screen(x, y) for x in range(GRID_W) for y in range(GRID_H)]
    min_x = min(c[0] for c in corners) - 80
    max_x = max(c[0] for c in corners) + 80
    min_y = min(c[1] for c in corners) - 160
    max_y = max(c[1] for c in corners) + 80
    cw, ch = int(max_x - min_x + margin * 2), int(max_y - min_y + margin * 2)
    ox, oy = -min_x + margin, -min_y + margin

    bg = Image.new("RGBA", (cw, ch), (18, 16, 24, 255))
    draw = ImageDraw.Draw(bg)

    floor_tex = load_png(ASSETS / "furni_iso" / "floorFull_SW.png")
    wall_tex = load_png(ASSETS / "furni_iso" / "wallHalf_SW.png")
    if floor_tex is None:
        floor_tex = load_png(ASSETS / "sbs_curated" / "floor_marble.png")

    layers: list[tuple[float, Image.Image, int, int]] = []

    def floor_origin(top_x: float, top_y: float, tex: Image.Image) -> tuple[int, int]:
        tw, th = tex.size
        return int(top_x - tw // 2), int(top_y - th * 0.72)

    def wall_origin(top_x: float, top_y: float, tex: Image.Image) -> tuple[int, int]:
        tw, th = tex.size
        return int(top_x - tw // 2), int(top_y - th * 0.92)

    door_g = (GRID_W - 1, GRID_H // 2)
    door_tex = load_png(ASSETS / "furni_iso" / "doorwayOpen_SW.png")

    for x in range(GRID_W):
        for y in range(GRID_H):
            cx, cy = grid_to_screen(x, y)
            if floor_tex:
                fx, fy = floor_origin(cx + ox, cy + oy, floor_tex)
                bg.alpha_composite(floor_tex, (fx, fy))
            else:
                px, py = int(cx + ox), int(cy + oy)
                pts = [
                    (px, py - TILE_H // 2),
                    (px + TILE_W // 2, py),
                    (px, py + TILE_H // 2),
                    (px - TILE_W // 2, py),
                ]
                draw.polygon(pts, fill=(32, 30, 42))

    if wall_tex:
        for x in range(GRID_W):
            for y in range(GRID_H):
                if x != 0 and y != 0:
                    continue
                if (x, y) == door_g:
                    continue
                cx, cy = grid_to_screen(x, y)
                wx, wy = wall_origin(cx + ox, cy + oy, wall_tex)
                bg.alpha_composite(wall_tex, (wx, wy))

    sorted_placements = sorted(
        placements,
        key=lambda p: depth.get((int(p["x"]), int(p["y"])), 0),
    )
    for p in sorted_placements:
        fid = p["id"]
        gx, gy = int(p["x"]), int(p["y"])
        item = items[fid]
        base = item.get("iso_base", "")
        suf = suffix_for_grid(gx, gy)
        tex = load_png(ASSETS / "furni_iso" / f"{base}_{suf}.png")
        if tex is None:
            continue
        sk = depth.get((gx, gy), gy * 100) + 1
        paste_sprite(bg, tex, gx, gy, sk, layers)

    host = load_png(ASSETS / "characters" / "host_male_a.png")
    if host:
        sk = depth.get(PLAYER_GRID, 0) + 7
        paste_sprite(bg, host, PLAYER_GRID[0], PLAYER_GRID[1], sk, layers, scale=1.65, feet_frac=0.55)

    layers.sort(key=lambda t: t[0])
    for _, tex, px, py in layers:
        bg.alpha_composite(tex, (int(px + ox), int(py + oy)))

    if door_tex:
        cx, cy = grid_to_screen(*door_g)
        tw, th = door_tex.size
        bg.alpha_composite(door_tex, (int(cx + ox - tw // 2), int(cy + oy - th * 0.88)))
    else:
        dx, dy = grid_to_screen(*door_g)
        draw.ellipse(
            (dx + ox - 8, dy + oy - 16, dx + ox + 8, dy + oy),
            fill=(51, 230, 89, 255),
        )

    draw.rectangle((0, 0, cw - 1, 36), fill=(0, 0, 0, 160))
    draw.text((12, 10), "Studio World — iso preview (8×6, Coke depth + Kenney furni)", fill=(240, 238, 255))

    OUT.parent.mkdir(parents=True, exist_ok=True)
    bg.convert("RGB").save(OUT, quality=92)
    print(OUT)


if __name__ == "__main__":
    main()
