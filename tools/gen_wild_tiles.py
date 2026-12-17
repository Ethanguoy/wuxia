#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""只重画瓦片图集里的荒野地面 (第 7 行), 不动其它美术资源。
改了 tools/gen_assets.py 里荒野地面的画法后, 用它更新 assets/art/tiles/village_tileset.png:
    python3 tools/gen_wild_tiles.py
之后要让 Godot 重新导入贴图 (godot --headless --import), 再跑 tools/build_world.gd。
"""
import os
import sys

from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_assets as ga  # noqa: E402


def main():
    p = os.path.join(ga.ART, "tiles", "village_tileset.png")
    atlas = Image.open(p).convert("RGBA")
    if atlas.size != (ga.T * 16, ga.T * 7):
        grown = Image.new("RGBA", (ga.T * 16, ga.T * 7), (0, 0, 0, 0))
        grown.paste(atlas, (0, 0))
        atlas = grown
    ga.paint_wild_row(atlas)
    atlas.save(p)
    print("wild tiles painted ->", p, atlas.size)


if __name__ == "__main__":
    main()
