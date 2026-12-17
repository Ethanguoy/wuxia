#!/usr/bin/env python3
"""画新地图用的瓦片与道具 (纯像素, 不依赖外部素材)。

输出:
  assets/art/tiles/zone_tileset.png   8x6 格, 每格 32px (图例见 TILES)
  assets/art/props/<name>.png         新道具贴图
  scenes/props/<name>.tscn            新道具场景 (StaticBody2D + Sprite + Collision)
用法: python3 tools/gen_zone_art.py
"""
import os
import random

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
T = 32
OUTLINE = (38, 30, 28, 255)


# =====================================================================
#  瓦片
# =====================================================================
def shade(c, k):
    return tuple(max(0, min(255, int(v * k))) for v in c[:3]) + (255,)


def base_tile(color, seed, jitter=0.05, block=2):
    """带轻微颗粒的纯色底"""
    rnd = random.Random(seed)
    im = Image.new("RGBA", (T, T), color + (255,))
    px = im.load()
    for by in range(0, T, block):
        for bx in range(0, T, block):
            k = 1.0 + rnd.uniform(-jitter, jitter)
            c = shade(color, k)
            for y in range(by, min(T, by + block)):
                for x in range(bx, min(T, bx + block)):
                    px[x, y] = c
    return im


def specks(im, color, n, seed, size=1):
    rnd = random.Random(seed)
    d = ImageDraw.Draw(im)
    for _ in range(n):
        x, y = rnd.randrange(T), rnd.randrange(T)
        d.rectangle([x, y, x + size - 1, y + size - 1], fill=color)


def tile_paver(v):
    base = (168, 162, 150)
    im = base_tile(base, 100 + v, 0.03)
    d = ImageDraw.Draw(im)
    mortar = (128, 122, 112)
    off = (v * 8) % 16
    for row in range(4):
        y = row * 8
        d.line([(0, y), (T - 1, y)], fill=mortar)
        for x in range(-16 + off, T, 16):
            d.line([(x, y), (x, y + 7)], fill=mortar)
    specks(im, (150, 144, 134), 5, 200 + v)
    if v == 3:
        d.line([(6, 20), (10, 24), (9, 29)], fill=(110, 104, 96))
    return im


def tile_lawn(v):
    im = base_tile((98, 142, 74), 300 + v, 0.06)
    specks(im, (82, 124, 62), 10, 310 + v)
    specks(im, (120, 164, 90), 6, 320 + v)
    if v == 1:
        specks(im, (236, 214, 110), 3, 330)
        specks(im, (230, 230, 230), 2, 331)
    return im


def tile_plank(v):
    im = base_tile((150, 108, 66), 400 + v, 0.04)
    d = ImageDraw.Draw(im)
    for y in range(0, T, 8):
        d.line([(0, y), (T - 1, y)], fill=(104, 72, 42))
        x = (v * 11 + y * 3) % T
        d.line([(x, y), (x, y + 7)], fill=(116, 82, 48))
    return im


def tile_earth(v):
    im = base_tile((176, 148, 104), 500 + v, 0.05)
    specks(im, (150, 124, 86), 9, 510 + v)
    specks(im, (196, 170, 126), 5, 520 + v, 2)
    if v == 2:
        d = ImageDraw.Draw(im)
        d.line([(4, 6), (12, 10), (20, 9)], fill=(148, 122, 84))
    if v == 3:
        specks(im, (120, 110, 100), 3, 530, 2)
    return im


def tile_palisade_top():
    im = Image.new("RGBA", (T, T), (60, 40, 26, 255))
    d = ImageDraw.Draw(im)
    for i in range(4):
        x = i * 8
        d.ellipse([x + 1, 2, x + 7, 8], fill=(150, 110, 66), outline=(84, 56, 34))
        d.ellipse([x + 1, 12, x + 7, 18], fill=(138, 100, 60), outline=(84, 56, 34))
        d.ellipse([x + 1, 22, x + 7, 28], fill=(150, 110, 66), outline=(84, 56, 34))
    return im


def tile_palisade_front():
    im = Image.new("RGBA", (T, T), (70, 46, 28, 255))
    d = ImageDraw.Draw(im)
    for i in range(4):
        x = i * 8
        d.rectangle([x + 1, 6, x + 6, T - 1], fill=(136, 96, 58))
        d.polygon([(x + 1, 6), (x + 3, 1), (x + 6, 6)], fill=(150, 108, 66))
        d.line([(x + 1, 6), (x + 1, T - 1)], fill=(92, 62, 38))
        d.line([(x + 6, 6), (x + 6, T - 1)], fill=(104, 72, 44))
    d.rectangle([0, 16, T - 1, 18], fill=(70, 50, 36))
    return im


def tile_swamp_grass(v):
    im = base_tile((80, 106, 62), 600 + v, 0.06)
    specks(im, (62, 86, 50), 10, 610 + v)
    specks(im, (100, 122, 70), 5, 620 + v)
    if v == 1:
        specks(im, (150, 120, 160), 3, 630)
    if v == 2:
        specks(im, (60, 80, 70), 4, 640, 2)
    return im


def tile_swamp_water(v):
    im = base_tile((54, 94, 90), 700 + v, 0.03)
    d = ImageDraw.Draw(im)
    for i in range(4):
        x = (i * 9 + v * 6) % T
        y = (i * 7 + 3) % T
        d.line([(x, y), (min(T - 1, x + 4), y)], fill=(92, 136, 128))
    specks(im, (40, 74, 72), 6, 710 + v)
    return im


def tile_mud(v):
    im = base_tile((90, 72, 54), 800 + v, 0.05)
    specks(im, (70, 56, 42), 10, 810 + v, 2)
    specks(im, (112, 96, 76), 4, 820 + v)
    return im


def tile_snow(v):
    im = base_tile((226, 234, 240), 900 + v, 0.02)
    specks(im, (200, 214, 228), 8, 910 + v, 2)
    specks(im, (246, 250, 252), 6, 920 + v)
    if v == 3:
        specks(im, (170, 200, 226), 2, 930)
    return im


def tile_ice(v):
    im = base_tile((170, 210, 228), 1000 + v, 0.02)
    d = ImageDraw.Draw(im)
    for i in range(3):
        x = (i * 13 + v * 7) % T
        y = (i * 9 + 2) % T
        d.line([(x, y), (min(T - 1, x + 6), max(0, y - 5))], fill=(226, 244, 250))
    return im


def tile_stone(v):
    im = base_tile((130, 130, 134), 1100 + v, 0.03)
    d = ImageDraw.Draw(im)
    line = (100, 100, 106)
    d.rectangle([0, 0, T - 1, T - 1], outline=line)
    d.line([(0, 16), (T - 1, 16)], fill=line)
    d.line([(16 if v == 0 else 8, 0), (16 if v == 0 else 8, 15)], fill=line)
    d.line([(24 if v == 0 else 20, 16), (24 if v == 0 else 20, T - 1)], fill=line)
    return im


def tile_bronze(v):
    im = base_tile((150, 118, 70), 1200 + v, 0.03)
    d = ImageDraw.Draw(im)
    seam = (110, 84, 48)
    d.rectangle([0, 0, T - 1, T - 1], outline=seam)
    if v == 1:
        d.line([(0, 16), (T - 1, 16)], fill=seam)
    for (x, y) in [(3, 3), (27, 3), (3, 27), (27, 27)]:
        d.point((x, y), fill=(196, 164, 104))
    return im


def tile_mech(v):
    im = base_tile((118, 96, 66), 1300 + v, 0.03)
    d = ImageDraw.Draw(im)
    c = (86, 68, 46)
    d.ellipse([6, 6, 25, 25], outline=c)
    d.ellipse([12, 12, 19, 19], outline=c)
    for i in range(8):
        import math
        a = i * math.pi / 4 + v * 0.4
        d.line([(16 + 9 * math.cos(a), 16 + 9 * math.sin(a)), (16 + 12 * math.cos(a), 16 + 12 * math.sin(a))], fill=c)
    return im


def tile_pool(v):
    im = base_tile((30, 44, 52), 1400 + v, 0.03)
    d = ImageDraw.Draw(im)
    glow = (70, 190, 200) if v == 0 else (110, 220, 226)
    d.ellipse([5, 5, 26, 26], fill=(40, 96, 110), outline=glow)
    d.ellipse([11, 11, 20, 20], fill=glow)
    return im


def tile_bronze_wall_top():
    im = base_tile((92, 74, 50), 1500, 0.03)
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, T - 1, T - 1], outline=(64, 50, 34))
    d.rectangle([4, 4, T - 5, T - 5], outline=(116, 94, 64))
    return im


def tile_bronze_wall_front():
    im = base_tile((128, 100, 62), 1510, 0.03)
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, T - 1, 5], fill=(92, 74, 50))
    d.rectangle([0, T - 5, T - 1, T - 1], fill=(84, 64, 42))
    d.line([(15, 6), (15, T - 6)], fill=(96, 74, 46))
    for (x, y) in [(4, 10), (27, 10), (4, 24), (27, 24)]:
        d.point((x, y), fill=(190, 156, 96))
    return im


def tile_city_wall_top():
    im = base_tile((136, 134, 132), 1600, 0.03)
    d = ImageDraw.Draw(im)
    d.rectangle([0, 0, T - 1, T - 1], outline=(100, 98, 98))
    d.line([(0, 16), (T - 1, 16)], fill=(108, 106, 106))
    d.line([(16, 0), (16, 15)], fill=(108, 106, 106))
    return im


def tile_city_wall_front():
    im = base_tile((150, 146, 140), 1610, 0.03)
    d = ImageDraw.Draw(im)
    for row in range(4):
        y = row * 8
        d.line([(0, y), (T - 1, y)], fill=(112, 108, 104))
        for x in range(-8 + (row % 2) * 8, T, 16):
            d.line([(x, y), (x, y + 7)], fill=(112, 108, 104))
    d.rectangle([0, 0, T - 1, 3], fill=(104, 100, 98))
    d.rectangle([0, T - 4, T - 1, T - 1], fill=(96, 92, 90))
    return im


def tile_snow_pine(v):
    rnd = random.Random(1700 + v)
    im = Image.new("RGBA", (T, T), (34, 66, 54, 255))
    d = ImageDraw.Draw(im)
    for _ in range(9):
        x, y, r = rnd.randrange(-2, T), rnd.randrange(-2, T), rnd.randrange(5, 9)
        d.ellipse([x, y, x + r, y + r], fill=(44, 84, 66))
    for _ in range(7):
        x, y, r = rnd.randrange(0, T - 4), rnd.randrange(0, T - 4), rnd.randrange(3, 6)
        d.ellipse([x, y, x + r, y + r - 1], fill=(232, 240, 246))
    return im


# 图集坐标 -> 画法
TILES = {
    (0, 0): lambda: tile_paver(0), (1, 0): lambda: tile_paver(1), (2, 0): lambda: tile_paver(2), (3, 0): lambda: tile_paver(3),
    (4, 0): lambda: tile_lawn(0), (5, 0): lambda: tile_lawn(1),
    (6, 0): lambda: tile_plank(0), (7, 0): lambda: tile_plank(1),
    (0, 1): lambda: tile_earth(0), (1, 1): lambda: tile_earth(1), (2, 1): lambda: tile_earth(2), (3, 1): lambda: tile_earth(3),
    (4, 1): tile_palisade_top, (5, 1): tile_palisade_front,
    (6, 1): lambda: base_tile((72, 66, 62), 1800, 0.05), (7, 1): lambda: base_tile((66, 60, 58), 1801, 0.05),
    (0, 2): lambda: tile_swamp_grass(0), (1, 2): lambda: tile_swamp_grass(1), (2, 2): lambda: tile_swamp_grass(2), (3, 2): lambda: tile_swamp_grass(3),
    (4, 2): lambda: tile_swamp_water(0), (5, 2): lambda: tile_swamp_water(1),
    (6, 2): lambda: tile_mud(0), (7, 2): lambda: tile_mud(1),
    (0, 3): lambda: tile_snow(0), (1, 3): lambda: tile_snow(1), (2, 3): lambda: tile_snow(2), (3, 3): lambda: tile_snow(3),
    (4, 3): lambda: tile_ice(0), (5, 3): lambda: tile_ice(1),
    (6, 3): lambda: tile_stone(0), (7, 3): lambda: tile_stone(1),
    (0, 4): lambda: tile_bronze(0), (1, 4): lambda: tile_bronze(1),
    (2, 4): lambda: tile_mech(0), (3, 4): lambda: tile_mech(1),
    (4, 4): lambda: tile_pool(0), (5, 4): lambda: tile_pool(1),
    (6, 4): tile_bronze_wall_top, (7, 4): tile_bronze_wall_front,
    (0, 5): tile_city_wall_top, (1, 5): tile_city_wall_front,
    (2, 5): lambda: tile_snow_pine(0), (3, 5): lambda: tile_snow_pine(1),
}


def build_atlas():
    atlas = Image.new("RGBA", (8 * T, 6 * T), (0, 0, 0, 0))
    for (x, y), fn in TILES.items():
        atlas.paste(fn(), (x * T, y * T))
    out = os.path.join(ROOT, "assets", "art", "tiles", "zone_tileset.png")
    atlas.save(out)
    return out


# =====================================================================
#  道具
# =====================================================================
class Canvas:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.im)

    def rect(self, x0, y0, x1, y1, fill, outline=None):
        self.d.rectangle([x0, y0, x1, y1], fill=fill, outline=outline)

    def poly(self, pts, fill, outline=None):
        self.d.polygon(pts, fill=fill, outline=outline)

    def ell(self, x0, y0, x1, y1, fill, outline=None):
        self.d.ellipse([x0, y0, x1, y1], fill=fill, outline=outline)

    def line(self, pts, fill, width=1):
        self.d.line(pts, fill=fill, width=width)

    def finish(self, name, collide=True):
        """加一圈深色描边后保存, 并生成道具场景"""
        im = self.im
        px = im.load()
        solid = [[px[x, y][3] > 0 for x in range(self.w)] for y in range(self.h)]
        for y in range(self.h):
            for x in range(self.w):
                if solid[y][x]:
                    continue
                near = False
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ny = x + dx, y + dy
                    if 0 <= nx < self.w and 0 <= ny < self.h and solid[ny][nx]:
                        near = True
                        break
                if near:
                    px[x, y] = OUTLINE
        path = os.path.join(ROOT, "assets", "art", "props", name + ".png")
        im.save(path)
        if collide:
            cw = max(8, int(self.w * 0.8 / 2) * 2)
            scene = f'''[gd_scene load_steps=3 format=3]

[ext_resource type="Texture2D" path="res://assets/art/props/{name}.png" id="1_tex"]

[sub_resource type="RectangleShape2D" id="RectangleShape2D_1"]
size = Vector2({cw}, 14)

[node name="{name}" type="StaticBody2D"]
collision_layer = 1
collision_mask = 0

[node name="Sprite" type="Sprite2D" parent="."]
texture = ExtResource("1_tex")
offset = Vector2(0, {-self.h // 2})

[node name="Collision" type="CollisionShape2D" parent="."]
position = Vector2(0, -7)
shape = SubResource("RectangleShape2D_1")
'''
            with open(os.path.join(ROOT, "scenes", "props", name + ".tscn"), "w", encoding="utf-8") as f:
                f.write(scene)
        return path


def house(name, w, h, roof, wall=(232, 226, 210), pillar=(150, 44, 38), sign=None, lantern=False):
    c = Canvas(w, h)
    ry = int(h * 0.42)            # 屋檐下沿
    # 屋顶
    c.poly([(w * 0.25, 6), (w * 0.75, 6), (w - 10, ry - 14), (w - 2, ry - 8), (w - 4, ry), (4, ry), (2, ry - 8), (10, ry - 14)], roof)
    dark = shade(roof, 0.72)
    light = shade(roof, 1.18)
    for y in range(12, ry, 7):
        # 瓦垄线只画在屋顶范围内 (越靠上越窄)
        t = min(1.0, max(0.0, (y - 6) / max(1, (ry - 14 - 6))))
        x0 = int(w * 0.25 + (10 - w * 0.25) * t) + 2
        c.line([(x0, y), (w - 1 - x0, y)], dark)
    c.rect(int(w * 0.25) - 2, 4, int(w * 0.75) + 2, 8, dark)
    c.line([(w * 0.25, 9), (w * 0.75, 9)], light)
    # 墙与柱
    c.rect(16, ry, w - 17, h - 7, wall)
    c.rect(w - 30, ry + 1, w - 17, h - 8, shade(wall, 0.9))
    for x in (16, w // 3, w * 2 // 3, w - 23):
        c.rect(x, ry, x + 6, h - 7, pillar)
    # 门
    cx = w // 2
    c.rect(cx - 13, h - 46, cx + 13, h - 7, (92, 58, 36))
    c.rect(cx - 1, h - 46, cx, h - 7, (60, 38, 24))
    c.rect(cx - 16, h - 50, cx + 16, h - 46, pillar)
    # 窗
    for x in (int(w * 0.2) + 6, int(w * 0.8) - 22):
        c.rect(x, ry + 14, x + 16, ry + 30, (196, 170, 110), outline=(92, 58, 36))
        c.line([(x + 8, ry + 14), (x + 8, ry + 30)], (92, 58, 36))
        c.line([(x, ry + 22), (x + 16, ry + 22)], (92, 58, 36))
    # 招牌 / 灯笼
    if sign:
        c.rect(cx - 20, ry + 4, cx + 20, ry + 16, sign, outline=(70, 44, 28))
        c.line([(cx - 12, ry + 10), (cx + 12, ry + 10)], (240, 226, 190))
    if lantern:
        for x in (cx - 34, cx + 30):
            c.line([(x + 2, ry), (x + 2, ry + 8)], (60, 44, 30))
            c.ell(x - 2, ry + 8, x + 6, ry + 20, (214, 60, 44))
            c.rect(x + 1, ry + 20, x + 3, ry + 24, (230, 190, 90))
    # 台阶
    c.rect(10, h - 7, w - 11, h - 2, (124, 120, 114))
    return c.finish(name)


def pagoda(name="pagoda", w=96, h=168):
    c = Canvas(w, h)
    tiers = 3
    y = 8
    for i in range(tiers):
        tw = w - 8 - i * 14
        th = 34
        x0 = (w - tw) // 2
        c.poly([(x0 - 6, y + 14), (x0 + 6, y + 2), (x0 + tw - 6, y + 2), (x0 + tw + 6, y + 14), (x0 + tw + 2, y + 18), (x0 - 2, y + 18)], (74, 92, 110))
        c.rect(x0 + 4, y + 18, x0 + tw - 5, y + th, (226, 218, 200))
        c.rect(x0 + 4, y + 18, x0 + 8, y + th, (150, 44, 38))
        c.rect(x0 + tw - 9, y + 18, x0 + tw - 5, y + th, (150, 44, 38))
        c.rect(w // 2 - 6, y + 24, w // 2 + 6, y + th, (92, 58, 36))
        y += th
    c.poly([(w // 2 - 8, y), (w // 2, y - 14), (w // 2 + 8, y)], (74, 92, 110))
    c.line([(w // 2, y - 14), (w // 2, y - 22)], (214, 170, 80), 2)
    c.rect(8, h - 8, w - 9, h - 2, (124, 120, 114))
    return c.finish(name)


def arena(name="arena", w=176, h=104):
    c = Canvas(w, h)
    c.rect(8, 44, w - 9, h - 8, (150, 146, 140))
    c.rect(8, 44, w - 9, 52, (176, 172, 164))
    for x in range(20, w - 12, 22):
        c.line([(x, 53), (x, h - 9)], (126, 122, 118))
    c.rect(4, h - 10, w - 5, h - 3, (112, 108, 104))
    for x in (10, w - 18):
        c.rect(x, 10, x + 8, 44, (150, 44, 38))
        c.rect(x - 2, 6, x + 10, 10, (214, 170, 80))
    c.line([(18, 14), (w - 19, 14)], (150, 44, 38), 3)
    c.ell(w // 2 - 14, 22, w // 2 + 14, 50, (176, 52, 40))
    c.ell(w // 2 - 9, 27, w // 2 + 9, 45, (232, 214, 170))
    return c.finish(name)


def stall(name="stall", w=72, h=56):
    c = Canvas(w, h)
    for x in (6, w - 9):
        c.rect(x, 18, x + 3, h - 3, (110, 78, 48))
    c.poly([(2, 20), (8, 6), (w - 9, 6), (w - 3, 20)], (196, 70, 52))
    for i in range(4, w - 8, 10):
        c.rect(i, 7, i + 4, 19, (236, 226, 200))
    c.rect(4, 34, w - 5, h - 3, (150, 108, 66))
    c.rect(4, 34, w - 5, 38, (176, 132, 84))
    for i, col in enumerate([(214, 160, 60), (120, 170, 80), (200, 80, 70)]):
        c.ell(10 + i * 18, 26, 22 + i * 18, 36, col)
    return c.finish(name)


def stone_lantern(name="stone_lantern", w=20, h=44):
    c = Canvas(w, h)
    c.rect(6, 24, 13, h - 3, (140, 138, 134))
    c.rect(3, h - 6, 16, h - 2, (112, 110, 108))
    c.rect(4, 10, 15, 24, (156, 154, 150))
    c.rect(7, 13, 12, 21, (250, 206, 110))
    c.poly([(1, 10), (10, 2), (18, 10)], (112, 110, 108))
    return c.finish(name)


def city_gate(name="city_gate", w=120, h=96):
    c = Canvas(w, h)
    c.rect(0, 30, w - 1, h - 2, (146, 142, 136))
    for row in range(30, h - 2, 8):
        c.line([(0, row), (w - 1, row)], (112, 108, 104))
    c.poly([(4, 30), (14, 12), (w - 15, 12), (w - 5, 30)], (74, 92, 110))
    c.rect(10, 6, w - 11, 12, (60, 76, 94))
    # 门洞
    c.rect(34, 44, w - 35, h - 2, (40, 34, 34))
    c.poly([(34, 44), (w // 2, 32), (w - 35, 44)], (40, 34, 34))
    c.rect(26, 30, 34, h - 2, (150, 44, 38))
    c.rect(w - 35, 30, w - 27, h - 2, (150, 44, 38))
    c.rect(w // 2 - 14, 16, w // 2 + 14, 26, (70, 44, 28), outline=(214, 170, 80))
    return c.finish(name)


def tent(name, w, h, mark=(150, 44, 38)):
    c = Canvas(w, h)
    c.poly([(4, h - 4), (w // 2, 10), (w - 5, h - 4)], (150, 122, 84))
    c.poly([(w // 2, 10), (w - 5, h - 4), (w // 2 + 8, h - 4)], (124, 98, 66))
    c.poly([(w // 2 - 12, h - 4), (w // 2, 26), (w // 2 + 12, h - 4)], (52, 40, 34))
    c.line([(w // 2, 10), (w // 2, 2)], (90, 64, 40), 2)
    c.poly([(w // 2, 2), (w // 2 + 12, 5), (w // 2, 9)], mark)
    for x in range(12, w - 10, 14):
        c.line([(x, h - 5), (x + 6, h - 9)], (104, 82, 56))
    return c.finish(name)


def watchtower(name="watchtower", w=56, h=104):
    c = Canvas(w, h)
    for x in (10, w - 14):
        c.rect(x, 34, x + 4, h - 3, (112, 80, 50))
    c.line([(12, 60), (w - 13, 92)], (96, 68, 42), 2)
    c.line([(w - 13, 60), (12, 92)], (96, 68, 42), 2)
    c.rect(4, 22, w - 5, 36, (140, 102, 62))
    for x in range(6, w - 6, 8):
        c.rect(x, 16, x + 5, 22, (124, 90, 56))
    c.poly([(2, 16), (w // 2, 2), (w - 3, 16)], (96, 68, 44))
    return c.finish(name)


def fort_gate(name="fort_gate", w=112, h=96):
    c = Canvas(w, h)
    for x in range(0, w, 8):
        c.rect(x, 14, x + 6, h - 2, (126, 90, 54))
        c.poly([(x, 14), (x + 3, 6), (x + 6, 14)], (140, 102, 62))
    c.rect(0, 14, 15, h - 2, (108, 76, 46))
    c.rect(w - 16, 14, w - 1, h - 2, (108, 76, 46))
    c.rect(34, 36, w - 35, h - 2, (48, 36, 30))
    c.rect(30, 30, w - 31, 36, (96, 68, 42))
    c.ell(w // 2 - 7, 6, w // 2 + 7, 22, (226, 220, 204))
    c.ell(w // 2 - 3, 11, w // 2 - 1, 14, (40, 34, 34))
    c.ell(w // 2 + 1, 11, w // 2 + 3, 14, (40, 34, 34))
    return c.finish(name)


def dead_tree(name="dead_tree", w=64, h=92):
    c = Canvas(w, h)
    c.poly([(26, h - 3), (29, 40), (24, 22), (30, 20), (33, 34), (38, 14), (42, 16), (38, 40), (40, h - 3)], (84, 70, 60))
    c.line([(29, 40), (12, 24), (8, 12)], (84, 70, 60), 3)
    c.line([(38, 34), (52, 22), (58, 8)], (84, 70, 60), 3)
    c.line([(12, 24), (20, 14)], (84, 70, 60), 2)
    c.line([(52, 22), (46, 10)], (84, 70, 60), 2)
    c.ell(20, h - 8, 46, h - 2, (70, 60, 52))
    return c.finish(name)


def bones(name="bones", w=40, h=24):
    c = Canvas(w, h)
    c.line([(6, 18), (30, 8)], (226, 220, 204), 3)
    c.ell(28, 3, 38, 13, (232, 226, 210))
    c.ell(31, 7, 33, 9, (40, 34, 34))
    c.ell(35, 7, 37, 9, (40, 34, 34))
    c.line([(10, 6), (22, 20)], (214, 208, 192), 2)
    return c.finish(name)


def pine_snow(name="pine_snow", w=64, h=100):
    c = Canvas(w, h)
    c.rect(28, h - 20, 35, h - 3, (92, 64, 42))
    for i, (y0, half) in enumerate([(60, 28), (38, 22), (16, 15)]):
        c.poly([(w // 2 - half, y0 + 26), (w // 2, y0), (w // 2 + half, y0 + 26)], (40, 84, 66))
        c.poly([(w // 2 - half + 4, y0 + 12), (w // 2, y0), (w // 2 + half - 4, y0 + 12), (w // 2 + half - 10, y0 + 14), (w // 2, y0 + 6), (w // 2 - half + 10, y0 + 14)], (236, 244, 250))
    c.ell(18, h - 8, 46, h - 2, (214, 226, 236))
    return c.finish(name)


def ice_crystal(name="ice_crystal", w=36, h=52):
    c = Canvas(w, h)
    c.poly([(10, h - 3), (14, 18), (18, h - 3)], (150, 200, 230))
    c.poly([(16, h - 3), (18, 4), (24, h - 3)], (196, 232, 246))
    c.poly([(22, h - 3), (27, 24), (30, h - 3)], (150, 200, 230))
    c.line([(18, 8), (18, h - 8)], (240, 250, 255))
    return c.finish(name)


def bronze_pillar(name="bronze_pillar", w=28, h=92):
    c = Canvas(w, h)
    c.rect(4, 12, w - 5, h - 3, (150, 118, 70))
    c.rect(w - 10, 12, w - 5, h - 3, (116, 90, 52))
    for y in (22, 44, 66):
        c.rect(2, y, w - 3, y + 4, (110, 84, 48))
    c.rect(1, 6, w - 2, 12, (176, 142, 86))
    c.rect(1, h - 8, w - 2, h - 2, (110, 84, 48))
    c.ell(w // 2 - 4, 30, w // 2 + 4, 38, (90, 200, 206))
    return c.finish(name)


def gear_pile(name="gear_pile", w=52, h=40):
    import math
    c = Canvas(w, h)
    for (cx, cy, r, col) in [(18, 24, 14, (150, 118, 70)), (36, 26, 11, (126, 98, 58)), (28, 14, 9, (176, 142, 86))]:
        for i in range(8):
            a = i * math.pi / 4
            c.rect(int(cx + (r + 1) * math.cos(a)) - 2, int(cy + (r + 1) * math.sin(a)) - 2,
                   int(cx + (r + 1) * math.cos(a)) + 2, int(cy + (r + 1) * math.sin(a)) + 2, col)
        c.ell(cx - r, cy - r, cx + r, cy + r, col)
        c.ell(cx - r + 5, cy - r + 5, cx + r - 5, cy + r - 5, (70, 56, 44))
    return c.finish(name)


def brazier(name="brazier", w=28, h=52):
    c = Canvas(w, h)
    c.rect(8, 30, 19, h - 3, (110, 84, 48))
    c.rect(4, h - 7, 23, h - 2, (90, 68, 40))
    c.poly([(2, 20), (w - 3, 20), (w - 7, 32), (6, 32)], (150, 118, 70))
    c.poly([(6, 20), (10, 8), (14, 16), (18, 4), (22, 20)], (240, 150, 50))
    c.poly([(10, 20), (14, 12), (18, 20)], (250, 220, 110))
    return c.finish(name)


def statue(name="statue", w=56, h=92):
    c = Canvas(w, h)
    c.rect(8, h - 16, w - 9, h - 2, (110, 84, 48))
    c.rect(12, h - 22, w - 13, h - 16, (150, 118, 70))
    c.poly([(18, h - 22), (22, 30), (34, 30), (38, h - 22)], (126, 104, 76))
    c.ell(22, 14, 34, 30, (140, 118, 86))
    c.rect(16, 34, 21, 58, (126, 104, 76))
    c.rect(35, 34, 40, 58, (126, 104, 76))
    c.rect(10, 26, 46, 31, (176, 142, 86))
    c.ell(w // 2 - 3, 40, w // 2 + 3, 46, (90, 200, 206))
    return c.finish(name)


def main():
    print("tiles ->", build_atlas())
    house("house_town_a", 176, 150, (74, 92, 110), sign=(150, 44, 38))
    house("house_town_b", 160, 142, (60, 104, 96), sign=(60, 80, 120))
    house("house_town_c", 152, 138, (110, 84, 70), lantern=True)
    pagoda()
    arena()
    stall()
    stone_lantern()
    city_gate()
    tent("tent_a", 96, 76)
    tent("tent_b", 80, 68, mark=(60, 70, 90))
    watchtower()
    fort_gate()
    dead_tree()
    bones()
    pine_snow()
    ice_crystal()
    bronze_pillar()
    gear_pile()
    brazier()
    statue()
    print("props: 18 张贴图 + 场景")


if __name__ == "__main__":
    main()
