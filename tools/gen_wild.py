#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""《初入江湖》荒野地图"苍狼岭"生成器。
- 定义 56x40 的野外地图, 输出 data/wild_map.txt (供瓦片构建与寻路使用)
- 定义野兽据点, 输出 data/wild_spawns.txt (scripts/wild.gd 读取)
- 输出 scenes/wild.tscn (物件、营地、传送口、猎户、玩家、HUD)

地图字符:
  G 荒草地   d 山路   w 溪水/水塘(不可走)   P 针叶林(不可走)   r 碎石地   m 湿泥地
  T/M/B 木桥上/中/下   o 草地上的障碍物   R 碎石地上的障碍物   D 山路上的障碍物
用法: python3 tools/gen_wild.py      (之后用 Godot 跑 tools/build_world.gd 生成瓦片地图)
"""
import math
import os
import random
import sys
import tempfile
from collections import deque

from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_world as gw  # noqa: E402  (复用物件表与格子换算)

ROOT = gw.ROOT
W, H = 56, 40
T = gw.T
PROPS = gw.PROPS
cell_bottom = gw.cell_bottom

SOLID = set("wFoDSRP")

# 野兽据点: 种类, 等级, 格x, 格y
SPAWNS = [
    # 南边草甸: 山狼
    ("wolf", 2, 9, 31), ("wolf", 2, 16, 33), ("wolf", 2, 22, 29),
    ("wolf", 2, 36, 31), ("wolf", 2, 44, 34), ("wolf", 2, 50, 29),
    # 西侧密林: 野猪
    ("boar", 3, 7, 17), ("boar", 3, 13, 14), ("boar", 3, 17, 19), ("boar", 3, 10, 18), ("boar", 3, 20, 15),
    # 东侧溪谷: 毒蛇
    ("snake", 4, 43, 17), ("snake", 4, 46, 19), ("snake", 4, 50, 17), ("snake", 4, 37, 18), ("snake", 4, 46, 13),
    # 西北: 山贼营地
    ("bandit", 5, 9, 7), ("bandit", 5, 13, 8), ("bandit", 5, 7, 9),
    # 北面: 黑熊
    ("bear", 6, 33, 6),
    # 东北: 白虎
    ("tiger", 7, 48, 6),
]

# 木桥所在的列 (主路两格宽, 两条小路一格宽)
BRIDGE_COLS = [27, 28, 12, 42]


def stream_row(x):
    """溪流中线所在的行 (三格宽)"""
    return 23 + int(round(1.2 * math.sin(x / 5.0)))


def make_map():
    g = [['G'] * W for _ in range(H)]

    def rect(x0, y0, x1, y1, ch):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                if 0 <= x < W and 0 <= y < H:
                    g[y][x] = ch

    def blob(cx, cy, rx, ry, ch):
        for y in range(cy - ry, cy + ry + 1):
            for x in range(cx - rx, cx + rx + 1):
                if 0 <= x < W and 0 <= y < H and ((x - cx) / (rx + 0.5)) ** 2 + ((y - cy) / (ry + 0.5)) ** 2 <= 1.0:
                    g[y][x] = ch

    # 边界针叶林
    for y in range(H):
        for x in range(W):
            if x < 2 or x >= W - 2 or y < 2 or y >= H - 2:
                g[y][x] = 'P'
    # 北部山脊: 碎石地
    rect(2, 2, W - 3, 10, 'r')
    # 东西向的溪流, 把南边草甸和北边的林子隔开
    for x in range(2, W - 2):
        cy = stream_row(x)
        for dy in (-1, 0, 1):
            g[cy + dy][x] = 'w'
    # 密林里的树丛 (不可走)
    for (x0, y0, x1, y1) in [(4, 13, 6, 15), (14, 16, 16, 18), (4, 19, 6, 20), (18, 12, 20, 13),
                             (9, 11, 10, 12), (22, 17, 23, 19), (15, 20, 16, 20), (3, 16, 3, 17)]:
        rect(x0, y0, x1, y1, 'P')
    # 东侧溪谷: 湿泥地与水塘
    rect(35, 12, 53, 21, 'm')
    blob(39, 15, 2, 1, 'w')
    blob(49, 14, 2, 1, 'w')
    blob(38, 20, 1, 1, 'w')
    blob(51, 19, 1, 1, 'w')
    # 山路: 主路 (营地 -> 山脊), 山脊横路, 密林与溪谷各一条南北小路
    rect(27, 11, 28, 30, 'd')
    rect(10, 11, 46, 11, 'd')
    rect(12, 12, 12, 22, 'd')
    rect(42, 12, 42, 22, 'd')
    # 南口营地与西北的山贼营地
    blob(28, 33, 3, 2, 'd')
    blob(10, 7, 4, 2, 'd')
    # 木桥
    for bx in BRIDGE_COLS:
        cy = stream_row(bx)
        g[cy - 1][bx] = 'T'
        g[cy][bx] = 'M'
        g[cy + 1][bx] = 'B'
    # 据点周围 3x3 保证可走 (野兽要在这里游荡)
    for (_kind, _lv, cx, cy) in SPAWNS:
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                x, y = cx + dx, cy + dy
                if 2 <= x < W - 2 and 2 <= y < H - 2 and g[y][x] in ('w', 'P'):
                    g[y][x] = 'r' if y <= 10 else ('m' if 35 <= x <= 53 and 12 <= y <= 21 else 'G')
    return g


def build_world():
    g = make_map()
    rng = random.Random(20261116)
    items = []      # (类型, x, y, 额外属性)
    glows = []      # (x, y, 缩放, 颜色)

    def add(kind, x, y, **kw):
        items.append((kind, x, y, kw))

    def at(kind, cx, cy, dx=0, dy=0, **kw):
        x, y = cell_bottom(cx, cy)
        add(kind, x + dx, y + dy, **kw)

    # 这些格子附近不放带碰撞的东西
    reserved = set()
    for (_kind, _lv, cx, cy) in SPAWNS:
        for dy in range(-2, 3):
            for dx in range(-2, 3):
                reserved.add((cx + dx, cy + dy))
    for cx in range(24, 33):
        for cy in range(30, 37):
            reserved.add((cx, cy))

    # ---------------- 营地 ----------------
    at("crate", 31, 31)
    at("barrel", 32, 32)
    at("signpost", 26, 35)
    for (cx, cy) in [(24, 30), (32, 30)]:
        at("lantern_post", cx, cy)
        x, y = cell_bottom(cx, cy)
        glows.append((x + 6, y - 32, 0.9, (1.0, 0.72, 0.42, 0.55)))
    # ---------------- 山贼营地 ----------------
    at("banner", 6, 5)
    at("banner", 14, 5)
    at("weapon_rack", 10, 4)
    at("crate", 8, 5)
    at("crate", 12, 5)
    at("barrel", 13, 6)
    at("haystack", 5, 8)

    # ---------------- 边界: 压住针叶林瓦片的硬边 ----------------
    def border_tree(cx, cy):
        ch = g[cy][cx]
        if ch == 'G':
            at(rng.choice(["tree_pine", "tree_pine", "tree_round"]), cx, cy, dx=rng.randint(-8, 8), dy=rng.randint(-2, 2))
        elif ch == 'r':
            at("rock_big", cx, cy, dx=rng.randint(-6, 6), dy=rng.randint(-2, 2))

    for cx in range(2, W - 2):
        if rng.random() < 0.8:
            border_tree(cx, 2)
        if not 24 <= cx <= 32 and rng.random() < 0.8:
            border_tree(cx, H - 3)
    for cy in range(3, H - 3):
        if rng.random() < 0.8:
            border_tree(2, cy)
        if rng.random() < 0.8:
            border_tree(W - 3, cy)

    # ---------------- 各区域随机点缀 ----------------
    for y in range(3, H - 3):
        for x in range(3, W - 3):
            if (x, y) in reserved:
                continue
            ch = g[y][x]
            r = rng.random()
            if ch == 'G' and 12 <= y <= 21 and x <= 24:          # 密林
                if r < 0.30:
                    at(rng.choice(["tree_pine", "tree_pine", "tree_round"]), x, y, dx=rng.randint(-4, 4))
                elif r < 0.34:
                    at("bush", x, y, dy=4)
            elif ch == 'r':                                      # 山脊
                if r < 0.06:
                    at("rock_big", x, y, dx=rng.randint(-4, 4))
                elif r < 0.12:
                    at("rock", x, y, dy=-2)
            elif ch == 'G' and y >= 25:                          # 草甸
                if r < 0.07:
                    at(rng.choice(["flowers_white", "flowers_yellow", "flowers_white"]), x, y, dy=6)
                elif r < 0.10:
                    at("bush", x, y, dy=4)
                elif r < 0.112:
                    at("rock", x, y, dy=-2)
                elif r < 0.124:
                    at("tree_round", x, y, dx=rng.randint(-4, 4))
            elif ch == 'm':                                      # 溪谷
                if r < 0.05:
                    at("bush", x, y, dy=4)

    # ---------------- 水塘边的芦苇 ----------------
    for y in range(12, 22):
        for x in range(35, 54):
            if g[y][x] != 'w':
                continue
            if any(g[y + dy][x + dx] == 'm' for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))) and rng.random() < 0.5:
                px, py = cell_bottom(x, y)
                add("reeds", px, py - 6)

    # ---------------- 写入导航障碍 ----------------
    warnings = []
    for (kind, x, y, kw) in items:
        if kind not in PROPS or PROPS[kind][2] is None or not PROPS[kind][3]:
            continue
        x0, y0, x1, y1 = PROPS[kind][2]
        for cy in range(max(0, int((y + y0) // T)), min(H, int((y + y1 - 1) // T) + 1)):
            for cx in range(max(0, int((x + x0) // T)), min(W, int((x + x1 - 1) // T) + 1)):
                ix = min(x + x1, (cx + 1) * T) - max(x + x0, cx * T)
                iy = min(y + y1, (cy + 1) * T) - max(y + y0, cy * T)
                if ix <= 0 or iy <= 0:
                    continue
                if ix * iy >= 0.12 * T * T:
                    ch = g[cy][cx]
                    if ch == 'G':
                        g[cy][cx] = 'o'
                    elif ch == 'r':
                        g[cy][cx] = 'R'
                    elif ch == 'd':
                        g[cy][cx] = 'D'
                    elif ch in SOLID:
                        warnings.append("%s@(%d,%d) 压在了 '%s' 格上" % (kind, cx, cy, ch))
    return g, items, glows, warnings


def check_reachable(g):
    """从玩家出生点出发, 确认每个据点和关键地点都走得到"""
    start = (28, 35)
    seen = {start}
    q = deque([start])
    while q:
        x, y = q.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nx, ny = x + dx, y + dy
            if 0 <= nx < W and 0 <= ny < H and (nx, ny) not in seen and g[ny][nx] not in SOLID:
                seen.add((nx, ny))
                q.append((nx, ny))
    bad = []
    for (kind, _lv, cx, cy) in SPAWNS:
        if (cx, cy) not in seen:
            bad.append("%s@(%d,%d)" % (kind, cx, cy))
    for name, cell in [("篝火旁", (28, 32)), ("猎户旁", (26, 33)), ("传送口旁", (30, 35)), ("东口官道旁", (52, 11))]:
        if cell not in seen:
            bad.append("%s%s" % (name, cell))
    return bad, len(seen)


def write_map(g):
    p = os.path.join(ROOT, "data", "wild_map.txt")
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w", encoding="utf-8") as f:
        f.write("# 苍狼岭地图 %dx%d  G荒草 d山路 w水 P针叶林 r碎石 m湿泥 T/M/B木桥 o/R/D障碍\n" % (W, H))
        for row in g:
            f.write("".join(row) + "\n")


def write_spawns():
    p = os.path.join(ROOT, "data", "wild_spawns.txt")
    with open(p, "w", encoding="utf-8") as f:
        f.write("# 苍狼岭据点: 种类 等级 格x 格y   (种类: wolf/boar/snake/bandit/bear/tiger)\n")
        for (kind, lv, cx, cy) in SPAWNS:
            f.write("%s %d %d %d\n" % (kind, lv, cx, cy))


def write_scene(g, items, glows):
    ext = []
    nodes = []
    counter = {}

    def res(path):
        for (i, p) in ext:
            if p == path:
                return i
        i = "%d_r" % (len(ext) + 1)
        ext.append((i, path))
        return i

    def inst(name, parent, scene, x, y, props=None):
        nodes.append('[node name="%s" parent="%s" instance=ExtResource("%s")]' % (name, parent, res(scene)))
        nodes.append("position = Vector2(%d, %d)" % (round(x), round(y)))
        for k, v in (props or {}).items():
            if isinstance(v, list):
                nodes.append('%s = PackedStringArray(%s)' % (k, ", ".join('"%s"' % s for s in v)))
            elif isinstance(v, bool):
                nodes.append("%s = %s" % (k, "true" if v else "false"))
            elif isinstance(v, str) and not v.startswith(("Vector2(", "Rect2(", "Color(")):
                nodes.append('%s = "%s"' % (k, v.replace('"', '\\"')))
            else:
                nodes.append("%s = %s" % (k, v))

    nodes.append('[node name="Map" parent="." instance=ExtResource("%s")]' % res("res://scenes/wild_map.tscn"))
    nodes.append("")
    nodes.append('[node name="Effects" type="Node2D" parent="."]')
    nodes.append("")
    nodes.append('[node name="PathDots" type="Node2D" parent="Effects"]')
    nodes.append('script = ExtResource("%s")' % res("res://scripts/props/path_dots.gd"))
    nodes.append("")
    nodes.append('[node name="ClickMarker" type="Sprite2D" parent="Effects"]')
    nodes.append('texture = ExtResource("%s")' % res("res://assets/art/fx/click_marker.png"))
    nodes.append("visible = false")
    nodes.append('script = ExtResource("%s")' % res("res://scripts/props/click_marker.gd"))
    nodes.append("")
    nodes.append('[node name="World" type="Node2D" parent="."]')
    nodes.append("y_sort_enabled = true")
    nodes.append("")

    for (kind, x, y, kw) in items:
        counter[kind] = counter.get(kind, 0) + 1
        name = "".join(s.capitalize() for s in kind.split("_")) + str(counter[kind])
        if kind == "signpost":
            inst(name, "World", "res://scenes/props/talk_prop.tscn", x, y,
                 {"prompt": "查看", "texture_path": "res://assets/art/props/signpost.png",
                  "collision_size": "Vector2(6, 4)", "collision_offset": "Vector2(0, -2)",
                  "click_rect": "Rect2(-16, -40, 32, 42)",
                  "lines": ["木牌上刻着：北——山脊　西——密林　东——溪谷",
                            "背面还有一行小字：打不过就回营地烤火。"]})
        else:
            inst(name, "World", "res://scenes/props/%s.tscn" % kind, x, y)

    # 南口营地: 篝火 / 猎户 / 回村的传送口
    x, y = cell_bottom(28, 31)
    inst("Campfire", "World", "res://scenes/props/campfire.tscn", x, y)
    x, y = cell_bottom(26, 32)
    inst("Hunter", "World", "res://scenes/props/npc.tscn", x, y,
         {"npc_id": "hunter", "display_name": "猎户 · 老周", "face_dir": 3})
    x, y = cell_bottom(30, 35)
    inst("Portal", "World", "res://scenes/props/portal.tscn", x, y,
         {"target_scene": "res://scenes/village.tscn", "require_wild": False, "title": "山道口",
          "prompt_open": "回青石村", "prompt_locked": "查看",
          "locked_lines": ["山道口立着一块木牌：青石村。"]})
    # 东口官道: 通往邯郸城 (打倒白虎后开通)
    x, y = cell_bottom(53, 11)
    inst("TownPortal", "World", "res://scenes/props/portal.tscn", x, y,
         {"to_map": "town", "to_spawn": "from_wild", "title": "官道", "prompt_open": "前往邯郸城",
          "prompt_locked": "查看",
          "locked_lines": ["官道口立着木牌：东——邯郸城。", "路碑上刻着：岭中白虎未除，行人不得通行。"]})

    # 玩家
    x, y = cell_bottom(28, 35)
    inst("Player", "World", "res://scenes/player.tscn", x, y)

    nodes.append("")
    nodes.append('[node name="Overhead" type="Node2D" parent="."]')
    nodes.append("z_index = 20")
    nodes.append("")
    for i, (x, y, sc, col) in enumerate(glows):
        inst("Glow%d" % (i + 1), "Overhead", "res://scenes/props/glow.tscn", x, y,
             {"modulate": "Color(%s, %s, %s, %s)" % col, "scale": "Vector2(%s, %s)" % (sc, sc)})

    nodes.append("")
    nodes.append('[node name="HUD" parent="." instance=ExtResource("%s")]' % res("res://scenes/ui/hud.tscn"))

    out = ["[gd_scene load_steps=%d format=3]" % (len(ext) + 1), ""]
    for (i, p) in ext:
        kind = "Script" if p.endswith(".gd") else ("Texture2D" if p.endswith(".png") else "PackedScene")
        out.append('[ext_resource type="%s" path="%s" id="%s"]' % (kind, p, i))
    out.append('[ext_resource type="Script" path="res://scripts/wild.gd" id="script_main"]')
    out.append("")
    out.append('[node name="Wild" type="Node2D"]')
    out.append('script = ExtResource("script_main")')
    out.append("")
    open(os.path.join(ROOT, "scenes", "wild.tscn"), "w", encoding="utf-8").write("\n".join(out + nodes) + "\n")


def preview(g, items, spawns):
    scale = 16
    colors = {'G': (70, 110, 60), 'o': (70, 110, 60), 'd': (170, 140, 100), 'D': (170, 140, 100),
              'w': (70, 130, 160), 'r': (130, 125, 112), 'R': (130, 125, 112), 'm': (95, 100, 70),
              'T': (168, 116, 60), 'M': (168, 116, 60), 'B': (168, 116, 60), 'P': (30, 70, 45)}
    im = Image.new("RGB", (W * scale, H * scale), (70, 110, 60))
    d = ImageDraw.Draw(im)
    for y in range(H):
        for x in range(W):
            d.rectangle([x * scale, y * scale, x * scale + scale - 1, y * scale + scale - 1], fill=colors[g[y][x]])
    for (kind, x, y, kw) in items:
        if kind in PROPS and PROPS[kind][2]:
            x0, y0, x1, y1 = PROPS[kind][2]
            d.rectangle([(x + x0) / T * scale, (y + y0) / T * scale, (x + x1) / T * scale - 1, (y + y1) / T * scale - 1],
                        outline=(220, 60, 60))
        d.point((x / T * scale, y / T * scale), fill=(255, 255, 0))
    for (kind, lv, cx, cy) in spawns:
        px, py = cell_bottom(cx, cy)
        d.ellipse([px - 5, py - 9, px + 5, py + 1], fill=(255, 60, 60))
        d.text((px + 6, py - 12), "%s%d" % (kind[0].upper(), lv), fill=(255, 255, 255))
    p = os.path.join(tempfile.gettempdir(), "wild_preview.png")
    im.save(p)
    return p


def main():
    g, items, glows, warnings = build_world()
    bad, reach = check_reachable(g)
    write_map(g)
    write_spawns()
    write_scene(g, items, glows)
    p = preview(g, items, SPAWNS)
    print("wild map: %dx%d, props: %d, spawns: %d, reachable cells: %d" % (W, H, len(items), len(SPAWNS), reach))
    print("preview ->", p)
    for w in warnings:
        print("  [警告]", w)
    for b in bad:
        print("  [走不到]", b)
    if bad:
        sys.exit(1)


if __name__ == "__main__":
    main()
