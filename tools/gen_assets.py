#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""《初入江湖》像素美术资源生成器（纯代码绘制，可重复运行）。
用法: python3 tools/gen_assets.py
输出: assets/art/tiles/*.png, assets/art/props/*.png, assets/art/fx/*.png, assets/art/ui/misc/*.png (角色表改由 import_assets.py 生成)
"""
import math
import os
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART = os.path.join(ROOT, "assets", "art")
FONT_BRUSH = os.path.join(ROOT, "assets", "fonts", "MaShanZheng-Regular.ttf")
T = 32
OUTLINE = (38, 30, 28, 255)


def hexc(h, a=255):
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


def mul(c, f):
    return (int(max(0, min(255, c[0] * f))), int(max(0, min(255, c[1] * f))),
            int(max(0, min(255, c[2] * f))), c[3])


def mix(c1, c2, t):
    return tuple(int(c1[i] + (c2[i] - c1[i]) * t) for i in range(4))


def tile_noise(w, h, cell, seed):
    """可无缝平铺的平滑噪声, 取值 0..1"""
    rng = np.random.default_rng(seed)
    gw, gh = max(1, w // cell), max(1, h // cell)
    g = rng.random((gh, gw))
    ys = np.arange(h) * gh / h
    xs = np.arange(w) * gw / w
    y0 = np.floor(ys).astype(int)
    x0 = np.floor(xs).astype(int)
    fy = ys - y0
    fx = xs - x0
    fy = fy * fy * (3 - 2 * fy)
    fx = fx * fx * (3 - 2 * fx)
    y1 = (y0 + 1) % gh
    x1 = (x0 + 1) % gw
    top = g[y0][:, x0] * (1 - fx) + g[y0][:, x1] * fx
    bot = g[y1][:, x0] * (1 - fx) + g[y1][:, x1] * fx
    return top * (1 - fy[:, None]) + bot * fy[:, None]


def palette_fill(w, h, pal, cell, seed, jitter=0.10):
    n = tile_noise(w, h, cell, seed)
    rng = np.random.default_rng(seed + 999)
    n = n + (rng.random((h, w)) - 0.5) * jitter
    idx = np.clip((n * len(pal)).astype(int), 0, len(pal) - 1)
    arr = np.zeros((h, w, 4), dtype=np.uint8)
    for i, c in enumerate(pal):
        arr[idx == i] = c
    return arr


def add_outline(im, c=OUTLINE):
    a = np.array(im)
    alpha = a[..., 3] > 0
    d = np.zeros_like(alpha)
    d[1:, :] |= alpha[:-1, :]
    d[:-1, :] |= alpha[1:, :]
    d[:, 1:] |= alpha[:, :-1]
    d[:, :-1] |= alpha[:, 1:]
    edge = d & ~alpha
    a[edge] = c
    return Image.fromarray(a, "RGBA")


def under_shadow(im, cx, cy, rx, ry, a=70):
    sh = Image.new("RGBA", im.size, (0, 0, 0, 0))
    ImageDraw.Draw(sh).ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=(20, 30, 20, a))
    return Image.alpha_composite(sh, im)


class Px:
    def __init__(self, w, h, bg=(0, 0, 0, 0)):
        self.w, self.h = w, h
        self.im = Image.new("RGBA", (w, h), bg)
        self.d = ImageDraw.Draw(self.im)

    def rect(self, x0, y0, x1, y1, c):
        self.d.rectangle([x0, y0, x1, y1], fill=c)

    def ell(self, cx, cy, rx, ry, c):
        self.d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=c)

    def poly(self, pts, c):
        self.d.polygon(pts, fill=c)

    def line(self, pts, c=None, w=1, fill=None):
        self.d.line(pts, fill=c if c is not None else fill, width=w)

    def px(self, x, y, c):
        x, y = int(x), int(y)
        if 0 <= x < self.w and 0 <= y < self.h:
            self.im.putpixel((x, y), c)

    def hline(self, x0, x1, y, c):
        self.d.line([(x0, y), (x1, y)], fill=c)

    def vline(self, x, y0, y1, c):
        self.d.line([(x, y0), (x, y1)], fill=c)

    def wrap_ell(self, cx, cy, rx, ry, c):
        for dx in (-self.w, 0, self.w):
            for dy in (-self.h, 0, self.h):
                self.ell(cx + dx, cy + dy, rx, ry, c)

    def alpha(self, x, y):
        if 0 <= x < self.w and 0 <= y < self.h:
            return self.im.getpixel((int(x), int(y)))[3] > 0
        return False

    def outline(self, c=OUTLINE):
        self.im = add_outline(self.im, c)
        self.d = ImageDraw.Draw(self.im)
        return self

    def shadow(self, cx, cy, rx, ry, a=70):
        self.im = under_shadow(self.im, cx, cy, rx, ry, a)
        self.d = ImageDraw.Draw(self.im)
        return self

    def save(self, rel):
        p = os.path.join(ART, rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        self.im.save(p)
        return self.im


def brush_font(size):
    return ImageFont.truetype(FONT_BRUSH, size)


# =====================================================================
#  瓦片图集 (8x8 格, 每格 32px)
# =====================================================================
GRASS = [hexc("#4f8540"), hexc("#5a9147"), hexc("#669c4e"), hexc("#74a957")]
DIRT = [hexc("#b08d62"), hexc("#bd9a6d"), hexc("#c9a678"), hexc("#d3b283")]
WATER = [hexc("#3a7a97"), hexc("#4388a5"), hexc("#4f97b2"), hexc("#5aa5bd")]
# 荒野"苍狼岭"用的四种地面 (瓦片图集第 7 行)
WILD_GRASS = [hexc("#3b6933"), hexc("#457539"), hexc("#50823f"), hexc("#5c8e46")]
ROCK = [hexc("#6e695f"), hexc("#7a756a"), hexc("#878174"), hexc("#938d7e")]
PINE = [hexc("#1f4429"), hexc("#254d2e"), hexc("#2b5733"), hexc("#1a3b24")]
MUD = [hexc("#57573d"), hexc("#626247"), hexc("#6e6e52"), hexc("#79795b")]


def grass_tile(seed, kind=0):
    arr = palette_fill(T, T, GRASS, 8, seed)
    im = Image.fromarray(arr, "RGBA")
    c = Px(T, T)
    c.im = im
    c.d = ImageDraw.Draw(im)
    rng = random.Random(seed)
    for _ in range(5):
        x, y = rng.randrange(2, T - 4), rng.randrange(3, T - 2)
        for p in ((x, y), (x + 1, y - 1), (x + 2, y)):
            c.px(p[0], p[1], hexc("#8cc266"))
    for _ in range(6):
        x, y = rng.randrange(1, T - 2), rng.randrange(2, T - 1)
        c.px(x, y, hexc("#41783a"))
        c.px(x, y - 1, hexc("#41783a"))
    if kind == 3:  # 小花
        cols = [hexc("#f4f1e4"), hexc("#f3d35c"), hexc("#f09aa8")]
        for _ in range(5):
            x, y = rng.randrange(3, T - 3), rng.randrange(3, T - 3)
            col = rng.choice(cols)
            for dx, dy in ((0, -1), (-1, 0), (1, 0), (0, 1)):
                c.px(x + dx, y + dy, col)
            c.px(x, y, hexc("#e9a23b"))
    if kind == 2:  # 较深色草丛
        for _ in range(4):
            x, y = rng.randrange(3, T - 5), rng.randrange(4, T - 3)
            for i in range(3):
                c.px(x + i, y - (i % 2), hexc("#3f7638"))
                c.px(x + i, y - 1 - (i % 2), hexc("#4b8a40"))
    return c.im


def rounded_mask(n, e, s, w, r=10):
    m = Image.new("L", (T, T), 0)
    corners = (bool(n and w), bool(n and e), bool(s and e), bool(s and w))
    ImageDraw.Draw(m).rounded_rectangle([0, 0, T - 1, T - 1], radius=r, fill=255, corners=corners)
    return m


def apply_mask_edges(base, bits, c_edge1, c_edge2, r=10):
    n, e, s, w = bits
    m = rounded_mask(n, e, s, w, r)
    a = np.array(base)
    mi = np.array(m)
    m1 = np.array(m.filter(ImageFilter.MinFilter(3)))
    m2 = np.array(m.filter(ImageFilter.MinFilter(5)))
    out = np.zeros((T, T, 4), np.uint8)
    out[mi > 0] = a[mi > 0]
    out[(mi > 0) & (m1 == 0)] = c_edge1
    out[(m1 > 0) & (m2 == 0)] = c_edge2
    return Image.fromarray(out, "RGBA")


def dirt_tile(bits, seed):
    base = palette_fill(T, T, DIRT, 8, 100 + seed, jitter=0.14)
    im = Image.fromarray(base, "RGBA")
    d = ImageDraw.Draw(im)
    rng = random.Random(seed)
    for _ in range(4):
        x, y = rng.randrange(3, T - 4), rng.randrange(3, T - 3)
        d.line([(x, y), (x + 1, y)], fill=hexc("#e2c79b"))
        d.point((x, y + 1), fill=hexc("#96754f"))
    for _ in range(3):
        x, y = rng.randrange(3, T - 3), rng.randrange(3, T - 3)
        d.point((x, y), fill=hexc("#96754f"))
    return apply_mask_edges(im, bits, hexc("#8c6c47"), hexc("#a5845a"), 10)


def water_tile(bits, frame, seed):
    base = palette_fill(T, T, WATER, 8, 300 + seed, jitter=0.06)
    im = Image.fromarray(base, "RGBA")
    d = ImageDraw.Draw(im)
    rng = random.Random(seed * 7 + 3)
    for _ in range(7):
        x, y = rng.randrange(0, T), rng.randrange(3, T - 2)
        L = rng.choice([3, 4, 5, 6])
        xx = x + frame * 4
        for dx in (0, -T, T):
            d.line([(xx + dx, y), (xx + dx + L, y)], fill=hexc("#9fd0de"))
    out = apply_mask_edges(im, bits, hexc("#2a5a73"), hexc("#86c0cf"), 12)
    a = np.array(out)
    m = rounded_mask(*bits, 12)
    m3 = np.array(m.filter(ImageFilter.MinFilter(7)))
    a[(m3 > 0) & (a[..., 3] > 0)] = mix(WATER[1], hexc("#86c0cf"), 0.35)
    return Image.fromarray(a, "RGBA")


def stone_tile(variant):
    c = Px(T, T, hexc("#7c7c76"))
    rng = random.Random(variant + 11)
    cols = [hexc("#a8a8a0"), hexc("#b3b3ab"), hexc("#9f9e96")]
    slabs = [(0, 0, 15, 15), (16, 0, 31, 15), (-8, 16, 7, 31), (8, 16, 23, 31), (24, 16, 39, 31)]
    for (x0, y0, x1, y1) in slabs:
        col = rng.choice(cols)
        for dx in (-32, 0, 32):
            if x1 + dx < 0 or x0 + dx > 31:
                continue
            c.rect(x0 + dx + 1, y0 + 1, x1 + dx - 1, y1 - 1, col)
            c.hline(x0 + dx + 1, x1 + dx - 1, y0 + 1, mul(col, 1.08))
            c.hline(x0 + dx + 1, x1 + dx - 1, y1 - 1, mul(col, 0.9))
    for _ in range(8):
        x, y = rng.randrange(1, T - 1), rng.randrange(1, T - 1)
        if c.im.getpixel((x, y)) != hexc("#7c7c76"):
            c.px(x, y, hexc("#8f8f88"))
    return c.im


def soil_tile():
    c = Px(T, T, hexc("#7b5a3d"))
    rng = random.Random(5)
    for y in range(0, T, 8):
        c.rect(0, y, T - 1, y + 1, hexc("#63462d"))
        c.rect(0, y + 2, T - 1, y + 3, hexc("#8d6b4a"))
    for _ in range(18):
        c.px(rng.randrange(T), rng.randrange(T), hexc("#6a4c31"))
    return c.im


def crop_tile():
    c = Px(T, T)
    c.im = soil_tile()
    c.d = ImageDraw.Draw(c.im)
    for (x, y) in [(4, 6), (12, 5), (20, 6), (28, 5), (8, 14), (16, 14), (24, 13),
                   (4, 22), (12, 22), (20, 22), (28, 21)]:
        c.px(x, y, hexc("#3f7a3a"))
        for dx, dy, col in ((-1, -1, "#7fbf58"), (1, -1, "#6aa84a"), (-2, -2, "#7fbf58"), (2, -2, "#5d9943")):
            c.px(x + dx, y + dy, hexc(col))
    return c.im


def bridge_tile(kind):
    c = Px(T, T)
    rng = random.Random(2)
    woods = [hexc("#a8743c"), hexc("#b98449"), hexc("#9c6933"), hexc("#b17d42")]
    for i in range(4):
        x0 = i * 8
        col = woods[i % 4]
        c.rect(x0, 0, x0 + 7, T - 1, col)
        c.vline(x0 + 7, 0, T - 1, hexc("#5f3d1e"))
        c.vline(x0, 0, T - 1, mul(col, 1.1))
        for _ in range(2):
            xa = x0 + rng.randrange(2, 6)
            c.vline(xa, rng.randrange(0, 14), rng.randrange(18, 31), mul(col, 0.86))
        c.px(x0 + 3, 10, hexc("#5b3a1e"))
        c.px(x0 + 3, 21, hexc("#5b3a1e"))
    if kind == "top":
        c.rect(0, 0, T - 1, 1, hexc("#4f3118"))
        c.rect(0, 2, T - 1, 5, hexc("#8a5a2b"))
        c.hline(0, T - 1, 2, hexc("#a8743c"))
        c.hline(0, T - 1, 6, hexc("#4f3118"))
        c.rect(0, 0, 3, 8, hexc("#7a4e26"))
        c.rect(0, 0, 1, 8, hexc("#96663a"))
    if kind == "bottom":
        im = c.im.transpose(Image.FLIP_TOP_BOTTOM)
        c.im = im
        c.d = ImageDraw.Draw(im)
    return c.im


def forest_tile(seed):
    c = Px(T, T, hexc("#2a5533"))
    rng = random.Random(seed * 13 + 1)
    pal = [hexc("#2f6038"), hexc("#356b3c"), hexc("#2a5533")]
    for _ in range(8):
        cx, cy = rng.randrange(0, T), rng.randrange(0, T)
        r = rng.randrange(6, 10)
        c.wrap_ell(cx, cy, r, r, rng.choice(pal))
    for _ in range(8):
        cx, cy = rng.randrange(0, T), rng.randrange(0, T)
        r = rng.randrange(3, 6)
        c.wrap_ell(cx - 2, cy - 2, r, r, hexc("#44824a"))
    for _ in range(14):
        x, y = rng.randrange(0, T), rng.randrange(0, T)
        c.px(x, y, hexc("#1f4429"))
    return c.im


def build_atlas():
    # 图集 16 列 x 7 行; 水面两帧横向相邻, 便于设为 2 帧动画
    atlas = Image.new("RGBA", (T * 16, T * 7), (0, 0, 0, 0))

    def put(col, row, im):
        atlas.paste(im, (col * T, row * T))

    put(0, 0, grass_tile(1, 0))
    put(1, 0, grass_tile(2, 1))
    put(2, 0, grass_tile(3, 2))
    put(3, 0, grass_tile(4, 3))
    put(4, 0, stone_tile(0))
    put(5, 0, stone_tile(1))
    put(6, 0, soil_tile())
    put(7, 0, crop_tile())
    for mask in range(16):
        bits = (mask & 1, (mask >> 1) & 1, (mask >> 2) & 1, (mask >> 3) & 1)
        put(mask % 8, 1 + mask // 8, dirt_tile(bits, mask))
        # 水面: 每个变体的两帧横向相邻 (偶数列第 1 帧, 奇数列第 2 帧), 供引擎设为动画
        put((mask % 8) * 2, 3 + mask // 8, water_tile(bits, 0, mask))
        put((mask % 8) * 2 + 1, 3 + mask // 8, water_tile(bits, 1, mask))
    put(0, 5, bridge_tile("top"))
    put(1, 5, bridge_tile("mid"))
    put(2, 5, bridge_tile("bottom"))
    for i in range(5):
        put(3 + i, 5, forest_tile(i + 1))
    paint_wild_row(atlas)
    c = Px(1, 1)
    c.im = atlas
    c.save("tiles/village_tileset.png")
    return atlas


# =====================================================================
#  荒野"苍狼岭"的地面 (图集第 7 行: 0-3 荒草 4-5 碎石 6 针叶林 7 湿泥)
# =====================================================================
def wild_grass_tile(seed, kind=0):
    arr = palette_fill(T, T, WILD_GRASS, 8, seed)
    im = Image.fromarray(arr, "RGBA")
    c = Px(T, T)
    c.im = im
    c.d = ImageDraw.Draw(im)
    rng = random.Random(seed)
    for _ in range(5):      # 枯黄的草尖
        x, y = rng.randrange(2, T - 4), rng.randrange(3, T - 2)
        for p in ((x, y), (x + 1, y - 1), (x + 2, y)):
            c.px(p[0], p[1], hexc("#9aa85a"))
    for _ in range(7):
        x, y = rng.randrange(1, T - 2), rng.randrange(2, T - 1)
        c.px(x, y, hexc("#2f5629"))
        c.px(x, y - 1, hexc("#2f5629"))
    if kind == 2:           # 深色草丛
        for _ in range(4):
            x, y = rng.randrange(3, T - 5), rng.randrange(4, T - 3)
            for i in range(3):
                c.px(x + i, y - (i % 2), hexc("#2f5a2b"))
                c.px(x + i, y - 1 - (i % 2), hexc("#3a6a32"))
    if kind == 3:           # 野花
        cols = [hexc("#f4f1e4"), hexc("#f3d35c"), hexc("#c9a0dc")]
        for _ in range(4):
            x, y = rng.randrange(3, T - 3), rng.randrange(3, T - 3)
            col = rng.choice(cols)
            for dx, dy in ((0, -1), (-1, 0), (1, 0), (0, 1)):
                c.px(x + dx, y + dy, col)
            c.px(x, y, hexc("#d9912f"))
    return c.im


def rocky_tile(seed):
    arr = palette_fill(T, T, ROCK, 8, seed, jitter=0.16)
    im = Image.fromarray(arr, "RGBA")
    c = Px(T, T)
    c.im = im
    c.d = ImageDraw.Draw(im)
    rng = random.Random(seed)
    for _ in range(7):      # 小石子
        x, y = rng.randrange(2, T - 5), rng.randrange(2, T - 5)
        w, h = rng.randrange(2, 5), rng.randrange(2, 4)
        col = rng.choice([hexc("#a39d8e"), hexc("#8f897b"), hexc("#5f5a51")])
        c.rect(x, y, x + w - 1, y + h - 1, col)
        c.hline(x, x + w - 1, y, mul(col, 1.12))
    return c.im


def pine_tile(seed):
    arr = palette_fill(T, T, PINE, 8, seed)
    im = Image.fromarray(arr, "RGBA")
    c = Px(T, T)
    c.im = im
    c.d = ImageDraw.Draw(im)
    rng = random.Random(seed)
    for _ in range(6):
        cx, cy = rng.randrange(0, T), rng.randrange(0, T)
        r = rng.randrange(5, 9)
        c.wrap_ell(cx, cy, r, r, rng.choice([hexc("#254d2e"), hexc("#2b5733")]))
    for _ in range(5):
        cx, cy = rng.randrange(0, T), rng.randrange(0, T)
        r = rng.randrange(2, 5)
        c.wrap_ell(cx - 1, cy - 1, r, r, hexc("#35663a"))
    for _ in range(12):
        x, y = rng.randrange(0, T), rng.randrange(0, T)
        c.px(x, y, hexc("#16331f"))
    return c.im


def marsh_tile(seed):
    arr = palette_fill(T, T, MUD, 8, seed, jitter=0.12)
    im = Image.fromarray(arr, "RGBA")
    c = Px(T, T)
    c.im = im
    c.d = ImageDraw.Draw(im)
    rng = random.Random(seed)
    for _ in range(3):      # 小水洼
        x, y = rng.randrange(4, T - 8), rng.randrange(4, T - 6)
        w, h = rng.randrange(3, 7), rng.randrange(2, 4)
        c.rect(x, y, x + w - 1, y + h - 1, hexc("#3f6f78"))
        c.hline(x, x + w - 1, y, hexc("#5a8f96"))
    for _ in range(5):      # 草茎
        x, y = rng.randrange(2, T - 2), rng.randrange(3, T - 2)
        c.px(x, y, hexc("#4b6a35"))
        c.px(x, y - 1, hexc("#58793d"))
    return c.im


def paint_wild_row(atlas):
    """把荒野地面画进图集第 7 行 (行号 6)。atlas 必须已经是 16x7 格。"""
    for k in range(4):
        atlas.paste(wild_grass_tile(11 + k, k), (k * T, 6 * T))
    atlas.paste(rocky_tile(21), (4 * T, 6 * T))
    atlas.paste(rocky_tile(22), (5 * T, 6 * T))
    atlas.paste(pine_tile(31), (6 * T, 6 * T))
    atlas.paste(marsh_tile(41), (7 * T, 6 * T))
    return atlas


# =====================================================================
#  场景物件
# =====================================================================
WOOD_D = hexc("#5b3a1e")
WOOD = hexc("#8a5a2b")
WOOD_L = hexc("#a8743c")
LEAF_D = hexc("#1d3a24")


def tree_round(seed=1):
    rng = random.Random(seed)
    c = Px(64, 80)
    c.rect(28, 50, 35, 77, hexc("#6b4526"))
    c.rect(33, 50, 35, 77, hexc("#533419"))
    c.rect(26, 74, 37, 77, hexc("#6b4526"))
    c.rect(34, 74, 37, 77, hexc("#533419"))
    c.px(30, 60, hexc("#80583a"))
    c.px(30, 66, hexc("#80583a"))
    blobs = [(32, 30, 20, 18), (18, 40, 14, 12), (46, 40, 14, 12), (24, 21, 13, 11), (40, 21, 13, 11)]
    for (cx, cy, rx, ry) in blobs:
        c.ell(cx, cy, rx, ry, hexc("#3a7a3a"))
    for (cx, cy, rx, ry) in blobs:
        c.ell(cx + 3, cy + 4, max(2, rx - 5), max(2, ry - 5), hexc("#2b6031"))
    for (cx, cy, rx, ry) in blobs:
        c.ell(cx - 3, cy - 4, max(2, rx - 7), max(2, ry - 7), hexc("#55984a"))
    for _ in range(46):
        x, y = rng.randrange(4, 60), rng.randrange(4, 54)
        if c.alpha(x, y):
            c.px(x, y, hexc("#6bab56") if rng.random() < 0.5 else hexc("#24552c"))
    c.outline(LEAF_D)
    c.shadow(32, 77, 19, 4)
    return c.save("props/tree_round.png")


def tree_pine():
    c = Px(64, 96)
    c.rect(29, 60, 34, 93, hexc("#5d3d24"))
    c.rect(32, 60, 34, 93, hexc("#472c19"))
    tiers = [(32, 6, 26), (32, 20, 34), (32, 36, 44), (32, 52, 58)]
    for (cx, ty, by) in tiers:
        half = int((by - ty) * 0.8)
        c.poly([(cx, ty), (cx - half, by), (cx + half, by)], hexc("#2d6149"))
        c.poly([(cx, ty), (cx - half, by), (cx - 3, by)], hexc("#3d7c5b"))
        c.poly([(cx + 3, ty + 4), (cx + half, by), (cx + 3, by)], hexc("#204937"))
        for i in range(-half + 3, half - 2, 6):
            c.poly([(cx + i, by), (cx + i + 3, by + 3), (cx + i + 5, by)], hexc("#2d6149"))
    c.outline(hexc("#16301f"))
    c.shadow(32, 93, 17, 4)
    return c.save("props/tree_pine.png")


def bamboo(seed=1):
    rng = random.Random(seed)
    c = Px(48, 88)
    stalks = [(6, 22, 85), (15, 10, 85), (25, 26, 85), (34, 6, 85), (41, 32, 85)]
    for (x, top, bot) in stalks:
        col = rng.choice([hexc("#7fae4a"), hexc("#86b850"), hexc("#74a344")])
        c.rect(x, top, x + 2, bot, col)
        c.vline(x, top, bot, mul(col, 1.15))
        c.vline(x + 2, top, bot, mul(col, 0.72))
        for y in range(top + 7, bot, 11):
            c.hline(x - 1, x + 3, y, hexc("#4c7733"))
        for _ in range(7):
            y = rng.randrange(top, top + 34)
            dx = rng.choice([-1, 1]) * rng.randrange(4, 9)
            c.line([(x + 1, y), (x + 1 + dx, y + abs(dx) // 2 + 2)],
                   fill=rng.choice([hexc("#6aa043"), hexc("#93c45c"), hexc("#578c3a")]))
    c.outline(hexc("#243a1b"))
    c.shadow(24, 86, 20, 3, 55)
    return c.save("props/bamboo.png")


def bush(seed=1):
    rng = random.Random(seed)
    c = Px(40, 28)
    for (cx, cy, r) in [(13, 15, 10), (27, 14, 11), (20, 10, 10)]:
        c.ell(cx, cy, r, r - 2, hexc("#3f7f3c"))
    for (cx, cy, r) in [(13, 15, 10), (27, 14, 11), (20, 10, 10)]:
        c.ell(cx + 2, cy + 3, r - 4, r - 5, hexc("#2d6233"))
        c.ell(cx - 2, cy - 3, r - 5, r - 6, hexc("#55984a"))
    for _ in range(10):
        x, y = rng.randrange(3, 37), rng.randrange(3, 24)
        if c.alpha(x, y):
            c.px(x, y, hexc("#c94f4f") if rng.random() < 0.3 else hexc("#6bab56"))
    c.outline(LEAF_D)
    c.shadow(20, 25, 17, 3, 60)
    return c.save("props/bush.png")


def rock(big=False):
    if big:
        c = Px(52, 36)
        c.poly([(4, 33), (8, 16), (20, 5), (36, 8), (48, 20), (48, 33)], hexc("#8a8f93"))
        c.poly([(8, 16), (20, 5), (30, 10), (22, 22), (12, 28)], hexc("#a7acaf"))
        c.poly([(36, 8), (48, 20), (48, 33), (34, 33), (30, 18)], hexc("#6f7478"))
        c.line([(20, 5), (24, 14), (22, 22)], hexc("#6f7478"))
        c.line([(12, 28), (22, 22), (30, 26)], hexc("#7c8185"))
        c.outline(hexc("#33373b"))
        c.shadow(26, 33, 23, 3, 60)
        return c.save("props/rock_big.png")
    c = Px(28, 20)
    c.poly([(3, 17), (6, 8), (14, 3), (23, 8), (25, 17)], hexc("#8a8f93"))
    c.poly([(6, 8), (14, 3), (17, 9), (10, 14)], hexc("#a7acaf"))
    c.poly([(17, 9), (23, 8), (25, 17), (17, 17)], hexc("#6f7478"))
    c.outline(hexc("#33373b"))
    c.shadow(14, 17, 12, 2, 55)
    return c.save("props/rock.png")


def flowers(name, cols, seed):
    rng = random.Random(seed)
    c = Px(32, 24)
    for _ in range(9):
        x, y = rng.randrange(3, 29), rng.randrange(6, 21)
        c.px(x, y, hexc("#3f7a3a"))
        c.px(x, y - 1, hexc("#4b8a40"))
        col = rng.choice(cols)
        c.px(x, y - 2, col)
        c.px(x - 1, y - 2, col)
        c.px(x + 1, y - 2, col)
        c.px(x, y - 3, mul(col, 1.0))
        c.px(x, y - 2, hexc("#e9a23b") if rng.random() < 0.5 else col)
    return c.save("props/%s.png" % name)


def fence_h():
    c = Px(32, 28)
    for y in (11, 18):
        c.rect(0, y, 31, y + 2, WOOD)
        c.hline(0, 31, y, WOOD_L)
        c.hline(0, 31, y + 2, WOOD_D)
    for x in (1, 27):
        c.rect(x, 6, x + 3, 26, hexc("#7a4e26"))
        c.vline(x, 6, 26, WOOD_L)
        c.vline(x + 3, 6, 26, WOOD_D)
        c.hline(x, x + 3, 6, WOOD_L)
    c.outline(hexc("#2e1d10"))
    return c.save("props/fence_h.png")


def fence_v():
    c = Px(16, 32)
    for x in (5, 9):
        c.rect(x, 0, x + 1, 31, WOOD)
        c.vline(x, 0, 31, WOOD_L)
        c.vline(x + 1, 0, 31, WOOD_D)
    for y in (2, 24):
        c.rect(4, y, 11, y + 4, hexc("#7a4e26"))
        c.hline(4, 11, y, WOOD_L)
        c.vline(11, y, y + 4, WOOD_D)
    c.outline(hexc("#2e1d10"))
    return c.save("props/fence_v.png")


def well():
    c = Px(56, 64)
    # 石井台
    c.ell(28, 52, 22, 9, hexc("#7d8286"))
    c.rect(6, 42, 49, 52, hexc("#8f9498"))
    c.ell(28, 42, 22, 9, hexc("#a7acaf"))
    c.ell(28, 42, 16, 6, hexc("#2c4a5c"))
    c.ell(26, 41, 10, 3, hexc("#3f6f86"))
    for x in range(8, 48, 8):
        c.vline(x, 46, 54, hexc("#6f7478"))
    c.hline(6, 49, 49, hexc("#6f7478"))
    # 木架
    for x in (9, 44):
        c.rect(x, 14, x + 3, 44, WOOD)
        c.vline(x, 14, 44, WOOD_L)
        c.vline(x + 3, 14, 44, WOOD_D)
    c.rect(9, 24, 47, 26, WOOD_D)
    c.vline(28, 26, 33, hexc("#3a2a1c"))
    c.rect(24, 33, 32, 39, WOOD)
    c.hline(24, 32, 33, WOOD_L)
    # 小屋顶
    c.poly([(28, 2), (2, 16), (53, 16)], hexc("#4a5567"))
    c.poly([(28, 2), (2, 16), (20, 16)], hexc("#5c6a80"))
    c.poly([(28, 2), (36, 16), (53, 16)], hexc("#3b4555"))
    for y in (8, 12):
        c.hline(int(28 - (y - 2) * 1.8), int(28 + (y - 2) * 1.8), y, hexc("#3b4555"))
    c.rect(2, 16, 53, 17, hexc("#2f3744"))
    c.outline(hexc("#23262b"))
    c.shadow(28, 60, 26, 4, 70)
    return c.save("props/well.png")


def gate_pillar():
    c = Px(24, 92)
    c.rect(6, 12, 17, 89, hexc("#8f3b30"))
    c.rect(14, 12, 17, 89, hexc("#6f2c24"))
    c.vline(6, 12, 89, hexc("#b0524a"))
    c.rect(3, 80, 20, 89, hexc("#9a9da0"))
    c.rect(16, 80, 20, 89, hexc("#7b7e82"))
    c.hline(3, 20, 80, hexc("#b9bcbf"))
    c.rect(3, 84, 20, 84, hexc("#6c6f73"))
    c.rect(4, 6, 19, 13, hexc("#5b3a1e"))
    c.rect(4, 6, 19, 7, hexc("#8a5a2b"))
    c.outline(hexc("#241816"))
    c.shadow(12, 90, 13, 3, 70)
    return c.save("props/gate_pillar.png")


def gate_beam():
    w, h = 176, 60
    c = Px(w, h)
    cx = w // 2
    c.rect(10, 34, w - 11, 46, hexc("#6f2c24"))
    c.rect(10, 34, w - 11, 36, hexc("#a8493c"))
    c.rect(10, 44, w - 11, 46, hexc("#4d1e18"))
    for x in range(14, w - 12, 12):
        c.vline(x, 37, 43, hexc("#4d1e18"))
    # 匾额
    c.rect(cx - 30, 22, cx + 30, 48, hexc("#3a2a1c"))
    c.rect(cx - 28, 24, cx + 28, 46, hexc("#d9c48a"))
    c.rect(cx - 28, 24, cx + 28, 25, hexc("#b79f62"))
    f = brush_font(20)
    for i, ch in enumerate("青石村"):
        c.d.text((cx - 26 + i * 19, 23), ch, font=f, fill=(40, 30, 24, 255))
    # 屋顶
    c.poly([(cx - 62, 4), (cx - 84, 22), (cx + 84, 22), (cx + 62, 4)], hexc("#46526a"))
    c.poly([(cx - 62, 4), (cx - 84, 22), (cx - 30, 22)], hexc("#5a6882"))
    c.poly([(cx + 20, 4), (cx + 40, 22), (cx + 84, 22), (cx + 62, 4)], hexc("#374257"))
    for y in (9, 14, 19):
        half = 62 + (y - 4) * 22 // 18
        c.hline(cx - half, cx + half, y, hexc("#374257"))
    c.rect(cx - 86, 21, cx + 86, 23, hexc("#2a3342"))
    for s in (-1, 1):
        c.poly([(cx + s * 80, 22), (cx + s * 92, 13), (cx + s * 88, 23)], hexc("#2a3342"))
    c.rect(cx - 64, 1, cx + 64, 4, hexc("#2a3342"))
    c.hline(cx - 62, cx + 62, 1, hexc("#6b7a96"))
    c.outline(hexc("#1c1e26"))
    return c.save("props/gate_beam.png")


def notice_board():
    c = Px(44, 56)
    for x in (6, 34):
        c.rect(x, 12, x + 3, 53, WOOD)
        c.vline(x, 12, 53, WOOD_L)
    c.rect(3, 14, 40, 38, WOOD_D)
    c.rect(5, 16, 38, 36, hexc("#a8743c"))
    c.rect(8, 18, 21, 34, hexc("#efe6cf"))
    c.rect(23, 20, 35, 33, hexc("#e6dcc2"))
    for y in range(21, 33, 3):
        c.hline(10, 19, y, hexc("#6b5a48"))
    for y in range(23, 32, 3):
        c.hline(25, 33, y, hexc("#6b5a48"))
    c.px(14, 19, hexc("#c8372d"))
    c.px(29, 21, hexc("#c8372d"))
    c.poly([(22, 2), (0, 14), (43, 14)], hexc("#4a5567"))
    c.poly([(22, 2), (0, 14), (16, 14)], hexc("#5c6a80"))
    c.rect(0, 13, 43, 14, hexc("#2f3744"))
    c.outline(hexc("#231a14"))
    c.shadow(22, 53, 20, 3, 60)
    return c.save("props/notice_board.png")


def lantern_post():
    c = Px(20, 60)
    c.rect(8, 8, 10, 57, WOOD)
    c.vline(8, 8, 57, WOOD_L)
    c.vline(10, 8, 57, WOOD_D)
    c.rect(4, 55, 14, 57, hexc("#6f7478"))
    c.rect(8, 10, 17, 11, WOOD_D)
    c.vline(16, 11, 15, hexc("#3a2a1c"))
    c.rect(13, 16, 19, 24, hexc("#c8372d"))
    c.vline(13, 16, 24, hexc("#e0554a"))
    c.vline(19, 16, 24, hexc("#8f2a22"))
    c.hline(13, 19, 15, hexc("#e9b84a"))
    c.hline(13, 19, 25, hexc("#e9b84a"))
    c.px(16, 26, hexc("#e9b84a"))
    c.px(16, 27, hexc("#e9b84a"))
    c.outline(hexc("#231a14"))
    c.shadow(10, 57, 9, 2, 55)
    return c.save("props/lantern_post.png")


def dummy():
    c = Px(40, 62)
    c.rect(8, 54, 31, 59, hexc("#6b4526"))
    c.rect(8, 54, 31, 55, hexc("#8a5a2b"))
    c.rect(17, 10, 22, 55, hexc("#a8743c"))
    c.rect(20, 10, 22, 55, hexc("#7d5329"))
    c.ell(19, 8, 5, 5, hexc("#b98449"))
    c.ell(20, 9, 3, 3, hexc("#96632f"))
    # 手臂
    c.rect(4, 22, 17, 25, hexc("#a8743c"))
    c.rect(4, 22, 17, 22, hexc("#c08d50"))
    c.rect(22, 26, 35, 29, hexc("#a8743c"))
    c.rect(22, 26, 35, 26, hexc("#c08d50"))
    c.rect(22, 36, 31, 39, hexc("#96632f"))
    c.rect(22, 36, 31, 36, hexc("#b98449"))
    # 绳圈
    for y in (16, 31, 45):
        c.rect(17, y, 22, y + 1, hexc("#d9c48a"))
    c.outline(hexc("#2a1c10"))
    c.shadow(20, 59, 15, 3, 60)
    return c.save("props/dummy.png")


def weapon_rack():
    c = Px(56, 44)
    for x in (4, 49):
        c.rect(x, 10, x + 2, 41, WOOD)
        c.vline(x, 10, 41, WOOD_L)
    c.rect(2, 14, 53, 16, WOOD_D)
    c.rect(2, 30, 53, 32, WOOD_D)
    # 兵器
    for x, tip in ((10, "#d8dde2"), (18, "#d8dde2"), (26, "#c9a85c"), (34, "#d8dde2"), (42, "#c9a85c")):
        c.vline(x, 8, 40, hexc("#7a4e26"))
        c.vline(x + 1, 8, 40, hexc("#5b3a1e"))
        c.poly([(x, 0), (x - 1, 8), (x + 2, 8), (x + 1, 0)], hexc(tip))
        c.rect(x - 1, 8, x + 2, 9, hexc("#c8372d"))
    c.outline(hexc("#231a14"))
    c.shadow(28, 41, 26, 3, 55)
    return c.save("props/weapon_rack.png")


def forge():
    c = Px(60, 60)
    c.rect(4, 26, 55, 57, hexc("#8a8f93"))
    c.rect(40, 26, 55, 57, hexc("#6f7478"))
    for y in range(30, 57, 7):
        c.hline(4, 55, y, hexc("#6f7478"))
        for x in range(8 + (y % 2) * 6, 55, 14):
            c.vline(x, y - 6, y, hexc("#6f7478"))
    c.rect(12, 4, 47, 27, hexc("#7d8286"))
    c.rect(34, 4, 47, 27, hexc("#64696d"))
    c.rect(10, 2, 49, 5, hexc("#9a9da0"))
    # 炉口
    c.rect(15, 34, 38, 52, hexc("#2a2320"))
    c.rect(17, 38, 36, 52, hexc("#c9472b"))
    c.rect(20, 43, 33, 52, hexc("#f08a2e"))
    c.rect(23, 47, 30, 52, hexc("#ffd45e"))
    c.outline(hexc("#23262b"))
    return c.save("props/forge.png")


def anvil():
    c = Px(32, 24)
    c.rect(10, 14, 21, 21, hexc("#5d3d24"))
    c.rect(12, 12, 19, 14, hexc("#4a2f1a"))
    c.rect(4, 6, 26, 12, hexc("#5a6066"))
    c.rect(4, 6, 26, 7, hexc("#8d949b"))
    c.poly([(26, 6), (31, 8), (26, 11)], hexc("#5a6066"))
    c.outline(hexc("#1e2124"))
    c.shadow(16, 21, 13, 2, 55)
    return c.save("props/anvil.png")


def barrel():
    c = Px(22, 26)
    c.rect(3, 4, 18, 23, hexc("#8a5a2b"))
    c.rect(14, 4, 18, 23, hexc("#6e4522"))
    c.vline(7, 4, 23, hexc("#6e4522"))
    c.vline(11, 4, 23, hexc("#6e4522"))
    c.ell(10, 4, 8, 3, hexc("#a8743c"))
    c.ell(10, 4, 6, 2, hexc("#3a6f86"))
    for y in (8, 18):
        c.rect(2, y, 19, y + 1, hexc("#4a4f55"))
    c.outline(hexc("#231a14"))
    c.shadow(11, 24, 10, 2, 55)
    return c.save("props/barrel.png")


def crate():
    c = Px(24, 24)
    c.rect(2, 2, 21, 21, hexc("#a8743c"))
    c.rect(2, 2, 21, 3, hexc("#c08d50"))
    c.rect(2, 20, 21, 21, hexc("#7d5329"))
    c.rect(2, 2, 3, 21, hexc("#c08d50"))
    c.rect(20, 2, 21, 21, hexc("#7d5329"))
    c.line([(4, 4), (19, 19)], fill=hexc("#7d5329"))
    c.outline(hexc("#231a14"))
    c.shadow(12, 22, 11, 2, 55)
    return c.save("props/crate.png")


def haystack():
    c = Px(48, 40)
    c.poly([(4, 37), (10, 14), (24, 3), (38, 14), (43, 37)], hexc("#d2b25c"))
    c.poly([(24, 3), (38, 14), (43, 37), (30, 37)], hexc("#b3913f"))
    c.poly([(10, 14), (24, 3), (22, 20), (8, 30)], hexc("#e4c877"))
    rng = random.Random(3)
    for _ in range(34):
        x, y = rng.randrange(6, 42), rng.randrange(6, 36)
        if c.alpha(x, y):
            c.line([(x, y), (x + rng.choice([-1, 1]), y + 2)], fill=hexc("#a98a3a") if rng.random() < 0.6 else hexc("#efd88c"))
    c.outline(hexc("#3b2e14"))
    c.shadow(24, 37, 21, 3, 60)
    return c.save("props/haystack.png")


def banner(char="武"):
    c = Px(28, 84)
    c.rect(3, 6, 5, 81, WOOD)
    c.vline(3, 6, 81, WOOD_L)
    c.px(4, 4, hexc("#e9b84a"))
    c.poly([(6, 8), (26, 8), (26, 50), (16, 42), (6, 50)], hexc("#b5372d"))
    c.rect(6, 8, 7, 49, hexc("#d5554a"))
    c.rect(24, 8, 26, 49, hexc("#8f2a22"))
    f = brush_font(18)
    c.d.text((8, 13), char, font=f, fill=(240, 220, 160, 255))
    c.outline(hexc("#2a1412"))
    c.shadow(5, 81, 7, 2, 55)
    return c.save("props/banner.png")


def signpost():
    c = Px(32, 40)
    c.rect(14, 14, 16, 37, WOOD)
    c.vline(14, 14, 37, WOOD_L)
    c.poly([(3, 6), (24, 6), (30, 11), (24, 16), (3, 16)], hexc("#a8743c"))
    c.hline(4, 23, 6, hexc("#c08d50"))
    c.hline(5, 22, 9, hexc("#5b3a1e"))
    c.hline(5, 18, 12, hexc("#5b3a1e"))
    c.outline(hexc("#231a14"))
    c.shadow(15, 37, 8, 2, 50)
    return c.save("props/signpost.png")


def lotus():
    c = Px(24, 18)
    c.ell(9, 11, 8, 4, hexc("#3f8a52"))
    c.ell(9, 10, 6, 2, hexc("#58a867"))
    c.poly([(10, 8), (12, 2), (14, 8)], hexc("#f4b6c6"))
    c.poly([(8, 8), (12, 4), (16, 8)], hexc("#f7cdd8"))
    c.px(12, 8, hexc("#e9a23b"))
    c.ell(18, 13, 5, 3, hexc("#3f8a52"))
    c.ell(18, 12, 3, 1, hexc("#58a867"))
    return c.save("props/lotus.png")


def reeds():
    rng = random.Random(4)
    c = Px(24, 36)
    for x in (4, 8, 12, 16, 19):
        top = rng.randrange(2, 14)
        c.vline(x, top, 33, hexc("#6f9a48"))
        c.px(x, top - 1, hexc("#8fb85c"))
        if rng.random() < 0.6:
            c.rect(x - 1, top, x + 1, top + 5, hexc("#8a5a2b"))
    c.outline(hexc("#2c3d1c"))
    return c.save("props/reeds.png")


def draw_house(w, h, roof="blue", banner=None, sign=None, seed=1, thatch=False):
    rng = random.Random(seed)
    c = Px(w, h)
    cx = w // 2
    base = h - 1
    found_h = 8
    wall_top = int(h * 0.50)
    wall_bot = base - found_h
    wx0, wx1 = 14, w - 15
    wall = hexc("#e9dfc8")
    roof_cols = {
        "blue": (hexc("#4a5a72"), hexc("#5d6f8b"), hexc("#384559")),
        "red": (hexc("#8a4b3a"), hexc("#a5614c"), hexc("#6b382b")),
        "dark": (hexc("#4c4a52"), hexc("#64616b"), hexc("#38363d")),
    }.get(roof, (hexc("#4a5a72"), hexc("#5d6f8b"), hexc("#384559")))
    if thatch:
        roof_cols = (hexc("#c9a85c"), hexc("#dcc07a"), hexc("#a38543"))
    # 地基
    c.rect(wx0 - 2, wall_bot, wx1 + 2, base, hexc("#8d8f8c"))
    c.hline(wx0 - 2, wx1 + 2, wall_bot, hexc("#6a6c70"))
    for y in range(wall_bot + 4, base, 4):
        c.hline(wx0 - 2, wx1 + 2, y, hexc("#75777a"))
    for i, x in enumerate(range(wx0 + 6, wx1, 12)):
        for y in range(wall_bot + (i % 2) * 4, base, 8):
            c.vline(x, y, min(base, y + 3), hexc("#75777a"))
    # 墙
    c.rect(wx0, wall_top, wx1, wall_bot, wall)
    sh = (wx1 - wx0) // 6
    c.rect(wx1 - sh, wall_top, wx1, wall_bot, mul(wall, 0.93))
    for _ in range(10):
        x, y = rng.randrange(wx0 + 4, wx1 - 4), rng.randrange(wall_top + 8, wall_bot - 2)
        c.px(x, y, mul(wall, 0.9))
    third = (wx1 - wx0) // 3
    for x in (wx0, wx0 + third - 2, wx1 - third + 1, wx1 - 3):
        c.rect(x, wall_top, x + 3, wall_bot, WOOD_D)
        c.vline(x, wall_top, wall_bot, WOOD)
    c.rect(wx0, wall_top, wx1, wall_top + 4, WOOD_D)
    c.hline(wx0, wx1, wall_top, WOOD)
    # 门
    dw = 24
    dx0 = cx - dw // 2
    dx1 = dx0 + dw
    c.rect(dx0 - 3, wall_top + 8, dx1 + 3, wall_bot, WOOD_D)
    c.rect(dx0, wall_top + 12, dx1, wall_bot, hexc("#6a4428"))
    c.rect(dx0, wall_top + 12, dx1, wall_top + 13, hexc("#3f2716"))
    c.vline(cx, wall_top + 12, wall_bot, hexc("#3f2716"))
    for yy in range(wall_top + 18, wall_bot, 7):
        c.hline(dx0 + 2, cx - 2, yy, hexc("#5b3a1e"))
        c.hline(cx + 2, dx1 - 2, yy, hexc("#5b3a1e"))
    my = (wall_top + 12 + wall_bot) // 2 + 3
    c.rect(cx - 4, my, cx - 3, my + 1, hexc("#e9b84a"))
    c.rect(cx + 2, my, cx + 3, my + 1, hexc("#e9b84a"))
    c.rect(dx0 - 5, base - 4, dx1 + 5, base, hexc("#a9a9a3"))
    c.hline(dx0 - 5, dx1 + 5, base - 4, hexc("#c2c2bc"))
    # 窗
    wy = wall_top + 14
    for x0 in (wx0 + 12, wx1 - 32):
        if x0 + 20 > dx0 - 6 and x0 < dx1 + 6:
            continue
        c.rect(x0 - 2, wy - 2, x0 + 21, wy + 21, WOOD_D)
        c.rect(x0, wy, x0 + 19, wy + 19, hexc("#f1d48a"))
        c.rect(x0, wy + 15, x0 + 19, wy + 19, hexc("#e3bd6a"))
        for i in (6, 13):
            c.vline(x0 + i, wy, wy + 19, WOOD_D)
            c.hline(x0, x0 + 19, wy + i, WOOD_D)
    # 灯笼
    for lx in (dx0 - 11, dx1 + 6):
        c.vline(lx + 2, wall_top + 5, wall_top + 10, hexc("#3a2a1c"))
        c.rect(lx, wall_top + 11, lx + 4, wall_top + 17, hexc("#c8372d"))
        c.vline(lx, wall_top + 11, wall_top + 17, hexc("#e0554a"))
        c.hline(lx, lx + 4, wall_top + 10, hexc("#e9b84a"))
        c.hline(lx, lx + 4, wall_top + 18, hexc("#e9b84a"))
        c.px(lx + 2, wall_top + 19, hexc("#e9b84a"))
    # 屋顶
    ry0 = 8
    ry1 = wall_top + 6
    top_half = int((wx1 - wx0) * 0.30)
    bot_half = int((wx1 - wx0) * 0.5) + 14
    for y in range(ry0 + 9, ry1 + 1):
        t = (y - (ry0 + 9)) / max(1, (ry1 - (ry0 + 9)))
        half = int(top_half + (bot_half - top_half) * t)
        if thatch:
            col = roof_cols[0] if (y % 5) else roof_cols[2]
            c.hline(cx - half, cx + half, y, col)
        else:
            row = (y - ry0) % 6
            col = roof_cols[2] if row == 0 else (roof_cols[1] if row == 1 else roof_cols[0])
            c.hline(cx - half, cx + half, y, col)
            if row not in (0,):
                off = 0 if ((y - ry0) // 6) % 2 == 0 else 3
                for x in range(cx - half + off, cx + half, 6):
                    c.px(x, y, roof_cols[2])
    c.rect(cx - bot_half, ry1 - 1, cx + bot_half, ry1 + 2, roof_cols[2])
    c.hline(cx - bot_half + 1, cx + bot_half - 1, ry1 + 2, mul(roof_cols[0], 0.8))
    for s in (-1, 1):
        ex = cx + s * bot_half
        c.poly([(ex - s * 12, ry1 + 1), (ex + s * 7, ry1 - 7), (ex + s * 3, ry1 + 2)], roof_cols[2])
        c.line([(ex - s * 10, ry1), (ex + s * 5, ry1 - 5)], roof_cols[1])
    # 正脊
    c.rect(cx - top_half - 3, ry0, cx + top_half + 3, ry0 + 9, roof_cols[2])
    c.hline(cx - top_half - 2, cx + top_half + 2, ry0 + 1, roof_cols[1])
    for s in (-1, 1):
        ex = cx + s * (top_half + 3)
        c.rect(ex - 2, ry0 - 4, ex + 2, ry0 + 8, roof_cols[2])
        c.px(ex + s, ry0 - 5, roof_cols[1])
        c.px(ex - s, ry0 - 5, roof_cols[1])
    if thatch:
        for _ in range(60):
            x, y = rng.randrange(cx - bot_half, cx + bot_half), rng.randrange(ry0 + 12, ry1)
            if c.alpha(x, y):
                c.line([(x, y), (x + rng.choice([-1, 0, 1]), y + 3)], fill=rng.choice([roof_cols[1], roof_cols[2]]))
    # 幌子
    if banner:
        bx = dx1 + 14
        if bx + 16 > wx1 - 4:
            bx = dx0 - 30
        c.rect(bx, wall_top + 7, bx + 15, wall_top + 37, hexc("#b5372d"))
        c.rect(bx, wall_top + 7, bx + 1, wall_top + 37, hexc("#d5554a"))
        c.hline(bx, bx + 15, wall_top + 7, WOOD_D)
        c.poly([(bx, wall_top + 37), (bx + 7, wall_top + 41), (bx + 15, wall_top + 37)], hexc("#b5372d"))
        f = brush_font(13)
        c.d.text((bx + 1, wall_top + 13), banner, font=f, fill=(245, 226, 170, 255))
    if sign:
        f = brush_font(15)
        sw = 20
        c.rect(cx - sw // 2, wall_top - 2, cx + sw // 2, wall_top + 11, hexc("#3a2a1c"))
        c.rect(cx - sw // 2 + 2, wall_top, cx + sw // 2 - 2, wall_top + 9, hexc("#d9c48a"))
        c.d.text((cx - 7, wall_top - 4), sign, font=f, fill=(40, 30, 24, 255))
    c.outline(hexc("#211a18"))
    return c


def houses():
    draw_house(176, 150, roof="blue", sign=None, seed=3).save("props/house_elder.png")
    draw_house(160, 142, roof="dark", banner="铁", seed=5).save("props/house_smith.png")
    draw_house(144, 128, thatch=True, seed=7).save("props/house_thatch.png")
    draw_house(152, 138, roof="red", banner="药", seed=9).save("props/house_herb.png")


# =====================================================================
#  角色 (4 方向 x 4 帧, 每帧 32x48)
# =====================================================================
EYE = (42, 31, 28, 255)


def char_frame(d, f, st):
    """d: 0 下 1 上 2 左 3 右; f: 0..3"""
    if d == 3:
        im = char_frame(2, f, st)
        return im.transpose(Image.FLIP_LEFT_RIGHT)
    robe = st["robe"]
    robe_d = mul(robe, 0.78)
    trim = st.get("trim", hexc("#f3efe4"))
    skin = st["skin"]
    hair = st["hair"]
    belt = st["belt"]
    boots = hexc("#2e2622")
    small = st.get("small", False)
    bob = 1 if f in (1, 3) else 0
    stride = 0 if f in (0, 2) else (1 if f == 1 else -1)
    c = Px(32, 48)
    ty = 21 + bob + (3 if small else 0)          # 肩线
    torso_h = 10 if not small else 7
    skirt_bot = 40 + bob - (2 if small else 0)
    if d in (0, 1):
        # 腿
        ll = 44 - (1 if stride == 1 else 0)
        rl = 44 - (1 if stride == -1 else 0)
        c.rect(11, skirt_bot, 14, ll, boots)
        c.rect(17, skirt_bot, 20, rl, boots)
        # 裙摆
        c.rect(10, ty + torso_h - 1, 21, skirt_bot, robe)
        c.rect(10, skirt_bot - 1, 21, skirt_bot, robe_d)
        if stride == 1:
            c.rect(10, skirt_bot - 2, 14, skirt_bot, robe_d)
        elif stride == -1:
            c.rect(17, skirt_bot - 2, 21, skirt_bot, robe_d)
        # 躯干
        c.rect(11, ty, 20, ty + torso_h, robe)
        c.rect(10, ty, 21, ty + 1, robe)
        c.rect(18, ty + 2, 20, ty + torso_h, robe_d)
        # 腰带
        c.rect(10, ty + torso_h - 3, 21, ty + torso_h - 2, belt)
        if d == 0:
            c.line([(14, ty), (16, ty + 3), (18, ty)], trim)
            c.vline(16, ty + 2, ty + torso_h - 4, trim)
        # 手臂
        la = ty + (1 if stride == 1 else 0)
        ra = ty + (1 if stride == -1 else 0)
        sleeve = skin if st.get("bare_arms") else robe
        c.rect(8, la, 10, la + 9, sleeve)
        c.rect(21, ra, 23, ra + 9, sleeve)
        if not st.get("bare_arms"):
            c.vline(8, la, la + 9, robe_d)
            c.vline(23, ra, ra + 9, robe_d)
        c.rect(8, la + 10, 10, la + 11, skin)
        c.rect(21, ra + 10, 23, ra + 11, skin)
        # 头
        hy = 12 + bob
        c.rect(15, hy + 7, 16, ty - 1, mul(skin, 0.9))
        c.ell(16, hy, 7, 7, hair if d == 1 or st.get("bald") else hair)
        if d == 0:
            c.ell(16, hy + 2, 6, 5, skin)
            c.rect(10, hy - 2, 22, hy - 1, hair)
            c.px(10, hy, hair)
            c.px(22, hy, hair)
            c.px(10, hy + 1, hair)
            c.px(22, hy + 1, hair)
            if st.get("bald"):
                c.rect(10, hy - 1, 22, hy - 1, skin)
            c.rect(13, hy + 3, 13, hy + 4, EYE)
            c.rect(19, hy + 3, 19, hy + 4, EYE)
            if st.get("beard"):
                bc = st["beard"]
                c.rect(13, hy + 6, 19, hy + 7, bc)
                c.rect(14, hy + 8, 18, hy + 10, bc)
                c.rect(15, hy + 11, 17, hy + 12, bc)
                c.hline(12, 14, hy + 1, bc)
                c.hline(18, 20, hy + 1, bc)
        else:
            c.ell(16, hy, 7, 7, hair if not st.get("bald") else skin)
            if st.get("bald"):
                c.rect(10, hy + 3, 22, hy + 4, skin)
                c.rect(10, hy - 3, 22, hy - 3, mul(skin, 1.06))
        if st.get("headband"):
            hb = st["headband"]
            if d == 0:
                c.rect(10, hy - 1, 22, hy, hb)
            else:
                c.rect(9, hy, 23, hy + 1, hb)
                c.line([(20, hy + 1), (23, hy + 4)], hb)
        # 发髻
        if not st.get("bald"):
            if st.get("two_buns"):
                c.rect(10, hy - 8, 12, hy - 6, hair)
                c.rect(19, hy - 8, 21, hy - 6, hair)
            else:
                c.rect(14, hy - 10, 17, hy - 7, hair)
                if st.get("ribbon"):
                    c.rect(14, hy - 7, 17, hy - 7, st["ribbon"])
                    if d == 1:
                        c.line([(16, hy - 6), (17, hy - 2)], st["ribbon"])
        # 背后的剑
        if st.get("sword") and d == 1:
            c.line([(11, ty + 1), (22, ty + 15)], hexc("#4a4f58"), 2)
            c.line([(10, ty), (12, ty + 2)], hexc("#c9a85c"), 2)
        if st.get("cane") and d == 0:
            c.rect(25, ty + 4, 25, 45, hexc("#6b4526"))
            c.rect(24, ty + 3, 26, ty + 3, hexc("#8a5a2b"))
    else:
        # 侧面 (朝左)
        front = stride
        # 腿
        if stride == 0:
            c.rect(13, skirt_bot, 17, 44, boots)
        elif stride == 1:
            c.rect(10, skirt_bot, 13, 44, boots)
            c.rect(17, skirt_bot, 20, 43, boots)
        else:
            c.rect(10, skirt_bot, 13, 43, boots)
            c.rect(17, skirt_bot, 20, 44, boots)
        # 裙摆与躯干
        c.rect(11, ty + torso_h - 1, 20, skirt_bot, robe)
        c.rect(18, ty + torso_h - 1, 20, skirt_bot, robe_d)
        c.rect(11, skirt_bot - 1, 20, skirt_bot, robe_d)
        c.rect(12, ty, 19, ty + torso_h, robe)
        c.rect(12, ty, 19, ty + 1, robe)
        c.rect(18, ty + 2, 19, ty + torso_h, robe_d)
        c.rect(11, ty + torso_h - 3, 20, ty + torso_h - 2, belt)
        c.vline(12, ty, ty + 2, trim)
        # 手臂
        ax = 15 - front
        sleeve = skin if st.get("bare_arms") else robe
        c.rect(ax - 1, ty + 1, ax + 2, ty + 9, sleeve)
        if not st.get("bare_arms"):
            c.vline(ax + 2, ty + 1, ty + 9, robe_d)
        c.rect(ax - 1, ty + 10, ax + 2, ty + 11, skin)
        if st.get("sword"):
            c.line([(14, ty + torso_h - 3), (25, ty + torso_h - 6)], hexc("#4a4f58"), 2)
            c.px(13, ty + torso_h - 3, hexc("#c9a85c"))
        # 头
        hy = 12 + bob
        c.rect(15, hy + 7, 16, ty - 1, mul(skin, 0.9))
        c.ell(16, hy, 7, 7, hair if not st.get("bald") else skin)
        c.ell(13, hy + 2, 5, 5, skin)
        c.rect(13, hy - 3, 23, hy - 1, hair if not st.get("bald") else skin)
        c.rect(17, hy - 1, 23, hy + 4, hair if not st.get("bald") else skin)
        if st.get("bald"):
            c.rect(13, hy - 2, 22, hy - 2, mul(skin, 1.06))
        c.rect(11, hy + 3, 11, hy + 4, EYE)
        if st.get("beard"):
            bc = st["beard"]
            c.rect(8, hy + 5, 12, hy + 7, bc)
            c.rect(8, hy + 8, 10, hy + 11, bc)
            c.hline(10, 12, hy + 1, bc)
        if st.get("headband"):
            hb = st["headband"]
            c.rect(9, hy - 1, 23, hy, hb)
            c.line([(22, hy), (25, hy + 3)], hb)
        if not st.get("bald"):
            if st.get("two_buns"):
                c.rect(17, hy - 9, 20, hy - 6, hair)
            else:
                c.rect(17, hy - 10, 20, hy - 7, hair)
                if st.get("ribbon"):
                    c.rect(17, hy - 7, 20, hy - 7, st["ribbon"])
                    c.line([(20, hy - 6), (22, hy - 2)], st["ribbon"])
        if st.get("cane"):
            c.rect(8, ty + 4, 8, 45, hexc("#6b4526"))
            c.px(8, ty + 3, hexc("#8a5a2b"))
    c.outline(OUTLINE)
    return c.im


def char_sheet(name, st):
    sheet = Image.new("RGBA", (32 * 4, 48 * 4), (0, 0, 0, 0))
    for d in range(4):
        for f in range(4):
            sheet.paste(char_frame(d, f, st), (f * 32, d * 48))
    p = os.path.join(ART, "chars", name + ".png")
    os.makedirs(os.path.dirname(p), exist_ok=True)
    sheet.save(p)
    return sheet


def characters():
    # 角色表已改由 tools/import_assets.py 从素材库立绘生成 (assets/art/characters/),
    # 下面的程序生成版只保留作备用, 不再输出。
    print("角色表改由 import_assets.py 生成, 跳过 characters()")
    return
    char_sheet("player", dict(robe=hexc("#e6ecf1"), trim=hexc("#3f6ea5"), belt=hexc("#2f5f9a"),
                              skin=hexc("#f3cfa6"), hair=hexc("#1f1a1a"), ribbon=hexc("#c8372d"),
                              sword=True))
    char_sheet("elder", dict(robe=hexc("#8a7a66"), trim=hexc("#d9d2c0"), belt=hexc("#5d3a1e"),
                             skin=hexc("#ecc9a2"), hair=hexc("#e9e6df"), beard=hexc("#f2f0ea"),
                             cane=True))
    char_sheet("smith", dict(robe=hexc("#5a4034"), trim=hexc("#3a3230"), belt=hexc("#2a2320"),
                             skin=hexc("#d9a878"), hair=hexc("#2a2020"), bald=True,
                             headband=hexc("#c8372d"), bare_arms=True))
    char_sheet("trainer", dict(robe=hexc("#3d5f8f"), trim=hexc("#e8e2d0"), belt=hexc("#1c1c1c"),
                               skin=hexc("#eec39a"), hair=hexc("#1f1a1a"), headband=hexc("#e8e2d0"),
                               sword=True))
    char_sheet("child", dict(robe=hexc("#c0442f"), trim=hexc("#f0d28a"), belt=hexc("#f0d28a"),
                             skin=hexc("#f6d3ae"), hair=hexc("#2a2020"), small=True, two_buns=True))
    # 可招募的队友
    char_sheet("yan", dict(robe=hexc("#4f8a6b"), trim=hexc("#e8e2d0"), belt=hexc("#2a2320"),
                           skin=hexc("#f0c8a0"), hair=hexc("#1f1a1a"), ribbon=hexc("#e8c14a"),
                           sword=True))
    char_sheet("shen", dict(robe=hexc("#b9a3d6"), trim=hexc("#f3efe4"), belt=hexc("#6a4a9a"),
                            skin=hexc("#f6d3ae"), hair=hexc("#2a2020"), two_buns=True))
    char_sheet("bandit", dict(robe=hexc("#4b3a36"), trim=hexc("#8c2f26"), belt=hexc("#191919"),
                              skin=hexc("#d6a273"), hair=hexc("#1f1a1a"), headband=hexc("#8c2f26"),
                              sword=True))


# =====================================================================
#  特效与界面
# =====================================================================
def fx():
    # 剑光
    im = Image.new("RGBA", (48, 48), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.arc([4, 4, 43, 43], start=200, end=340, fill=(255, 255, 255, 255), width=5)
    d.arc([7, 7, 40, 40], start=215, end=325, fill=(255, 255, 255, 140), width=3)
    im = im.filter(ImageFilter.GaussianBlur(0.4))
    im.save(os.path.join(ART, "fx", "slash.png"))
    # 点击标记
    im = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.ellipse([2, 4, 29, 27], outline=(255, 244, 200, 255), width=2)
    d.ellipse([10, 11, 21, 20], fill=(255, 244, 200, 200))
    im.save(os.path.join(ART, "fx", "click_marker.png"))
    # 花瓣
    for i, col in enumerate([(246, 190, 204, 255), (252, 222, 228, 255), (240, 160, 180, 255)]):
        im = Image.new("RGBA", (8, 8), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        d.ellipse([1, 2, 6, 5], fill=col)
        d.ellipse([3, 1, 5, 3], fill=col)
        d.point((5, 4), fill=(255, 240, 244, 255))
        im.save(os.path.join(ART, "fx", "petal_%d.png" % i))
    # 光晕
    n = 128
    yy, xx = np.mgrid[0:n, 0:n]
    r = np.sqrt((xx - n / 2 + 0.5) ** 2 + (yy - n / 2 + 0.5) ** 2) / (n / 2)
    a = np.clip(1 - r, 0, 1) ** 2
    arr = np.zeros((n, n, 4), np.uint8)
    arr[..., 0] = 255
    arr[..., 1] = 214
    arr[..., 2] = 140
    arr[..., 3] = (a * 200).astype(np.uint8)
    Image.fromarray(arr, "RGBA").save(os.path.join(ART, "fx", "glow.png"))
    # 雾气
    w, h = 256, 96
    base = tile_noise(w, h, 32, 77)
    yy, xx = np.mgrid[0:h, 0:w]
    env = np.clip(1 - np.abs(yy - h / 2) / (h / 2), 0, 1) ** 1.5
    ex = np.clip(1 - np.abs(xx - w / 2) / (w / 2), 0, 1) ** 0.6
    a = np.clip((base - 0.35) * 2.2, 0, 1) * env * ex
    arr = np.zeros((h, w, 4), np.uint8)
    arr[..., :3] = 255
    arr[..., 3] = (a * 200).astype(np.uint8)
    Image.fromarray(arr, "RGBA").save(os.path.join(ART, "fx", "mist.png"))
    # 脚下阴影
    im = Image.new("RGBA", (24, 10), (0, 0, 0, 0))
    ImageDraw.Draw(im).ellipse([1, 1, 22, 8], fill=(20, 28, 20, 90))
    im.save(os.path.join(ART, "fx", "shadow.png"))


def ui():
    # 铜钱
    c = Px(16, 16)
    c.ell(8, 8, 7, 7, hexc("#c9953a"))
    c.ell(8, 8, 6, 6, hexc("#e0b455"))
    c.rect(6, 6, 10, 10, hexc("#8a5a1e"))
    c.rect(7, 7, 9, 9, (0, 0, 0, 0))
    c.px(5, 4, hexc("#f6dc8c"))
    c.outline(hexc("#3b2a10"))
    c.save("ui/misc/coin.png")
    # 剑
    c = Px(20, 20)
    c.line([(4, 15), (15, 4)], hexc("#dfe5ea"), 2)
    c.line([(5, 16), (16, 5)], hexc("#9aa3ab"), 1)
    c.line([(3, 17), (6, 14)], hexc("#c9a85c"), 2)
    c.line([(2, 18), (4, 16)], hexc("#5b3a1e"), 2)
    c.outline(hexc("#1f2327"))
    c.save("ui/misc/sword.png")
    # 图标: 朱红印章
    n = 128
    im = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([8, 8, n - 9, n - 9], radius=18, fill=(176, 44, 36, 255))
    d.rounded_rectangle([16, 16, n - 17, n - 17], radius=12, outline=(246, 232, 208, 255), width=4)
    f = brush_font(84)
    d.text((n // 2, n // 2 - 4), "侠", font=f, fill=(250, 240, 220, 255), anchor="mm")
    im.save(os.path.join(ART, "ui", "misc", "icon.png"))
    # 暗角
    w, h = 640, 360
    yy, xx = np.mgrid[0:h, 0:w]
    nx = (xx - w / 2) / (w / 2)
    ny = (yy - h / 2) / (h / 2)
    r = np.sqrt(nx * nx * 0.85 + ny * ny * 1.0)
    a = np.clip((r - 0.55) / 0.75, 0, 1) ** 1.6
    arr = np.zeros((h, w, 4), np.uint8)
    arr[..., 3] = (a * 215).astype(np.uint8)
    Image.fromarray(arr, "RGBA").save(os.path.join(ART, "ui", "misc", "vignette.png"))


def main():
    build_atlas()
    tree_round(1)
    tree_pine()
    bamboo(1)
    bush(1)
    rock(False)
    rock(True)
    flowers("flowers_white", [hexc("#f4f1e4"), hexc("#fbf7ea")], 11)
    flowers("flowers_red", [hexc("#e0554a"), hexc("#f08a7a")], 12)
    flowers("flowers_yellow", [hexc("#f3d35c"), hexc("#f7e28a")], 13)
    fence_h()
    fence_v()
    well()
    gate_pillar()
    gate_beam()
    notice_board()
    lantern_post()
    dummy()
    weapon_rack()
    forge()
    anvil()
    barrel()
    crate()
    haystack()
    banner("武")
    signpost()
    lotus()
    reeds()
    houses()
    characters()
    fx()
    ui()
    print("art assets generated ->", ART)


if __name__ == "__main__":
    main()
