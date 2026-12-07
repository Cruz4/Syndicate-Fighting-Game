#!/usr/bin/env python3
"""Extract CC0 curated tiles from downloaded zips into client/assets/. Run after fetch-cc0-iso-packs.sh."""
from __future__ import annotations

import shutil
import zipfile
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
DL = ROOT / "client/assets/_downloads"
OUT_SBS = ROOT / "client/assets/sbs_curated"
OUT_DUN = ROOT / "client/assets/dungeon_curated"
OUT_CHAR = ROOT / "client/assets/characters/dungeon_male"


def magenta_key(im: Image.Image) -> Image.Image:
    im = im.convert("RGBA")
    px = im.load()
    w, h = im.size
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if r > 240 and g < 20 and b > 240:
                px[x, y] = (r, g, b, 0)
    return im


def crop_tile(sheet: Image.Image, tw: int, th: int, col: int, row: int = 0) -> Image.Image:
    x, y = col * tw, row * th
    return sheet.crop((x, y, x + tw, y + th))


def main() -> None:
    for d in (OUT_SBS, OUT_DUN, OUT_CHAR):
        d.mkdir(parents=True, exist_ok=True)

    soup = DL / "sbs_stone_soup.zip"
    if soup.is_file():
        with zipfile.ZipFile(soup) as z:
            floors = {
                "floor_marble.png": "Tile-Sets/Floors/ISS_Floor_Marble-64x32.png",
                "floor_wood.png": "Tile-Sets/Floors/ISS_Floor_Rect_Gray-64x32.png",
                "floor_carpet.png": "Tile-Sets/Floors/ISS_Floor_Mosaic-64x32.png",
            }
            for out_name, inner in floors.items():
                if inner not in z.namelist():
                    continue
                sheet = Image.open(z.open(inner))
                tile = crop_tile(sheet, 64, 32, 0)
                tile = magenta_key(tile)
                tile.save(OUT_SBS / out_name)

            wall_path = "Tile-Sets/Walls/Block/ISS_Block_Brick_Brown-64x64.png"
            if wall_path in z.namelist():
                sheet = Image.open(z.open(wall_path))
                wall = crop_tile(sheet, 64, 64, 0, 0)
                wall = magenta_key(wall)
                wall.save(OUT_SBS / "wall_brick.png")

    town = DL / "sbs_town.zip"
    if town.is_file():
        with zipfile.ZipFile(town) as z:
            for i, inner in enumerate(
                [
                    "Building Tiles/Isometric Buildings 1 - 64x96.png",
                    "Building Tiles/Isometric Buildings 2 - 64x96.png",
                ]
            ):
                if inner not in z.namelist():
                    continue
                sheet = Image.open(z.open(inner))
                # Pick a few storefront slices (64x96 grid)
                for j, (col, row) in enumerate([(2, 1), (5, 2), (8, 3), (12, 4)]):
                    spr = sheet.crop((col * 64, row * 96, (col + 1) * 64, (row + 1) * 96))
                    spr = magenta_key(spr)
                    spr.save(OUT_SBS / f"building_{i}_{j}.png")

    dungeon = DL / "kenney_dungeon_pack.zip"
    if dungeon.is_file():
        with zipfile.ZipFile(dungeon) as z:
            props = [
                ("chair_S.png", "Angle/chair_S.png"),
                ("table_round_S.png", "Angle/tableRoundChairs_S.png"),
                ("bookshelf_S.png", "Angle/bookshelf_S.png"),
                ("bed_S.png", "Angle/bedDouble_S.png"),
                ("barrel_S.png", "Angle/barrel_S.png"),
            ]
            for out_name, inner in props:
                if inner not in z.namelist():
                    continue
                im = Image.open(z.open(inner))
                im.save(OUT_DUN / out_name)

            for frame in z.namelist():
                if not frame.startswith("Characters/Male/Male_0_"):
                    continue
                if not frame.endswith(".png"):
                    continue
                name = Path(frame).name
                if "Idle" in name or name.startswith("Male_0_Run"):
                    z.extract(frame, OUT_CHAR / "_tmp")
                    src = OUT_CHAR / "_tmp" / frame
                    shutil.move(src, OUT_CHAR / name)
            shutil.rmtree(OUT_CHAR / "_tmp", ignore_errors=True)

    print("Curated assets written to sbs_curated/, dungeon_curated/, characters/dungeon_male/")


if __name__ == "__main__":
    main()
