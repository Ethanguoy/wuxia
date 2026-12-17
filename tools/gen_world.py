#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""《初入江湖》新手村世界生成器。
- 定义 48x36 的村庄地图, 输出 data/village_map.txt (供瓦片构建与寻路使用)
- 定义全部物件摆放, 输出 scenes/props/*.tscn 与 scenes/village.tscn
- 输出 /tmp/world_preview.png 供人工核对

地图字符:
  g 草地   d 土路   w 溪水/池塘(不可走)   s 石板   t 耕地   c 作物
  T/M/B 木桥上/中/下   F 森林(不可走)   o 草地(有障碍物, 不可走)
  D/S 带障碍物的土路/石板 (不可走)
用法: python3 tools/gen_world.py
"""
import math
import os
import random
import tempfile

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
W, H = 48, 36
T = 32

# 物件表: 贴图, 尺寸, 碰撞矩形(相对脚底中心 x0,y0,x1,y1), 是否写入导航障碍
PROPS = {
    "tree_round": ("tree_round.png", (64, 80), (-7, -6, 7, 2), True),
    "tree_pine": ("tree_pine.png", (64, 96), (-6, -6, 6, 2), True),
    "bamboo": ("bamboo.png", (48, 88), (-13, -4, 13, 2), True),
    "bush": ("bush.png", (40, 28), None, False),
    "rock": ("rock.png", (28, 20), (-9, -5, 9, 1), True),
    "rock_big": ("rock_big.png", (52, 36), (-19, -9, 19, 1), True),
    "flowers_white": ("flowers_white.png", (32, 24), None, False),
    "flowers_red": ("flowers_red.png", (32, 24), None, False),
    "flowers_yellow": ("flowers_yellow.png", (32, 24), None, False),
    "fence_h": ("fence_h.png", (32, 28), (-16, -4, 16, 2), True),
    "fence_v": ("fence_v.png", (16, 32), (-4, -30, 4, 2), True),
    "well": ("well.png", (56, 64), (-20, -14, 20, 0), True),
    "gate_pillar": ("gate_pillar.png", (24, 92), (-8, -10, 8, 0), True),
    "notice_board": ("notice_board.png", (44, 56), (-16, -4, 16, 0), True),
    "lantern_post": ("lantern_post.png", (20, 60), None, False),
    "weapon_rack": ("weapon_rack.png", (56, 44), (-24, -6, 24, 0), True),
    "forge": ("forge.png", (60, 60), (-26, -28, 26, 0), True),
    "anvil": ("anvil.png", (32, 24), (-11, -8, 11, 0), True),
    "barrel": ("barrel.png", (22, 26), (-8, -6, 8, 0), True),
    "crate": ("crate.png", (24, 24), (-9, -8, 9, 0), True),
    "haystack": ("haystack.png", (48, 40), (-18, -12, 18, 0), True),
    "banner": ("banner.png", (28, 84), None, False),
    "signpost": ("signpost.png", (32, 40), (-3, -2, 3, 0), True),
    "lotus": ("lotus.png", (24, 18), None, False),
    "reeds": ("reeds.png", (24, 36), None, False),
    "house_elder": ("house_elder.png", (176, 150), (-72, -20, 72, 0), True),
    "house_smith": ("house_smith.png", (160, 142), (-64, -20, 64, 0), True),
    "house_thatch": ("house_thatch.png", (144, 128), (-56, -18, 56, 0), True),
    "house_herb": ("house_herb.png", (152, 138), (-60, -20, 60, 0), True),
}


def cell_bottom(cx, cy):
    """格子的底边中点"""
    return ((cx + 0.5) * T, (cy + 1) * T)


def make_map():
    g = [['g'] * W for _ in range(H)]

    def rect(x0, y0, x1, y1, ch):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                g[y][x] = ch

    # 森林边界
    for y in range(H):
        for x in range(W):
            if x < 2 or x >= W - 2 or y < 2 or y >= H - 2:
                g[y][x] = 'F'
    # 溪流 (南北走向, 石桥处固定在 x=29..31)
    stream = {}
    for y in range(H):
        cx = 30 + int(round(1.6 * math.sin(y / 4.2)))
        if 16 <= y <= 19:
            cx = 30
        stream[y] = cx
        for dx in (-1, 0, 1):
            g[y][cx + dx] = 'w'
    # 村中广场
    rect(11, 15, 17, 20, 's')
    # 南北主路 (牌坊 -> 广场 -> 村长家), 广场内为石板
    rect(13, 10, 14, 14, 'd')
    rect(13, 21, 14, 33, 'd')
    # 村北山道: 从主路绕过村长家往北, 通向荒野"苍狼岭"
    rect(15, 10, 17, 10, 'd')
    rect(16, 2, 17, 9, 'd')
    # 东西主路 (铁匠铺 -> 广场 -> 石桥 -> 练武场)
    rect(8, 17, 28, 18, 'd')
    rect(32, 17, 34, 18, 'd')
    for x in (29, 30, 31):
        g[17][x] = 'T'
        g[18][x] = 'B'
    # 练武场
    rect(35, 12, 43, 21, 's')
    # 两条小巷
    rect(8, 28, 12, 28, 'd')
    rect(15, 28, 19, 28, 'd')
    # 农田
    for y in range(4, 9):
        for x in range(4, 10):
            g[y][x] = 'c' if (x + y) % 2 == 0 else 't'
    # 池塘
    for y in range(24, 33):
        for x in range(34, 46):
            if ((x - 40) / 5.0) ** 2 + ((y - 28.5) / 3.2) ** 2 <= 1.0:
                g[y][x] = 'w'
    return g, stream


def build_world():
    g, stream = make_map()
    rng = random.Random(20261113)
    items = []      # (类型, x, y, 额外属性)
    glows = []      # (x, y, 缩放, 颜色)

    def add(kind, x, y, **kw):
        items.append((kind, x, y, kw))

    def at(kind, cx, cy, dx=0, dy=0, **kw):
        x, y = cell_bottom(cx, cy)
        add(kind, x + dx, y + dy, **kw)

    # ---------------- 建筑 ----------------
    add("house_elder", 448, 320)
    add("house_smith", 176, 544)
    add("house_herb", 704, 544)
    add("house_thatch", 192, 896)
    add("house_thatch", 704, 896)
    add("forge", 320, 544)
    add("anvil", 272, 542)
    add("barrel", 80, 544)
    add("crate", 112, 576)
    add("barrel", 816, 544)
    add("haystack", 368, 224)
    add("haystack", 272, 896)
    # 村口牌坊
    add("gate_pillar", 400, 1024)
    add("gate_pillar", 496, 1024)
    # 广场
    add("well", 448, 544)
    add("notice_board", 560, 480)
    # 练武场
    add("weapon_rack", 1280, 384)
    add("banner", 1126, 512)
    add("banner", 1126, 640)
    # 路灯
    reserved = set()      # 这些格子里不再随机摆花草石头, 免得和路灯叠在一起
    for (cx, cy) in [(12, 12), (15, 12), (11, 21), (17, 21), (11, 31), (16, 31), (33, 16), (33, 20)]:
        at("lantern_post", cx, cy)
        x, y = cell_bottom(cx, cy)
        glows.append((x + 6, y - 32, 0.9, (1.0, 0.72, 0.42, 0.55)))
        for dy in (-1, 0):
            for dx in (-1, 0, 1):
                reserved.add((cx + dx, cy + dy))
    glows.append((320, 500, 1.0, (1.0, 0.55, 0.25, 0.6)))
    # 路牌
    at("signpost", 27, 16)
    # ---------------- 栅栏 (农田) ----------------
    for x in range(4, 10):
        at("fence_h", x, 3)
        if x not in (6, 7):
            at("fence_h", x, 9)
    for y in range(4, 9):
        at("fence_v", 3, y)
        at("fence_v", 10, y)
    # ---------------- 竹林 ----------------
    for (cx, cy) in [(24, 5), (26, 4), (25, 7), (27, 6), (24, 9), (27, 9), (26, 8), (25, 4), (27, 3)]:
        at("bamboo", cx, cy, dx=rng.randint(-5, 5))
    # ---------------- 村内树木 ----------------
    inner = [(4, 11, "tree_pine"), (8, 12, "tree_round"), (10, 22, "tree_round"), (6, 21, "tree_pine"),
             (5, 31, "tree_round"), (9, 31, "tree_pine"), (18, 23, "tree_round"), (22, 22, "tree_pine"),
             (25, 24, "tree_round"), (19, 31, "tree_round"), (24, 31, "tree_pine"), (18, 6, "tree_round"),
             (22, 5, "tree_pine"), (27, 13, "tree_round"), (26, 20, "tree_round"), (25, 30, "tree_pine"),
             (10, 26, "tree_round"), (34, 10, "tree_pine"), (36, 9, "tree_round"), (43, 9, "tree_pine"),
             (44, 14, "tree_round"), (44, 23, "tree_round"), (35, 23, "tree_pine"), (33, 27, "tree_round"),
             (34, 32, "tree_round"), (44, 32, "tree_pine"), (41, 24, "tree_round"), (20, 10, "tree_pine"),
             (8, 24, "tree_pine"), (17, 12, "tree_round")]
    for (cx, cy, kind) in inner:
        at(kind, cx, cy, dx=rng.randint(-4, 4))
    # 森林边缘的一圈树 (压住森林瓦片的硬边)
    def border_tree(cx, cy):
        if g[cy][cx] != 'g':
            return
        kind = rng.choice(["tree_round", "tree_round", "tree_pine"])
        at(kind, cx, cy, dx=rng.randint(-8, 8), dy=rng.randint(-2, 2))

    for cx in range(2, 46):
        if cx % 3 != 1 and rng.random() < 0.75:
            before = len(items)
            border_tree(cx, 2)
            if 15 <= cx <= 18:      # 山道口留空 (随机数照常消耗, 其它地方的摆位不变)
                del items[before:]
        if not 11 <= cx <= 16 and cx % 3 != 0 and rng.random() < 0.75:
            border_tree(cx, 33)
    for cy in range(3, 33):
        if cy % 3 != 2 and rng.random() < 0.8:
            border_tree(2, cy)
        if cy % 3 != 1 and rng.random() < 0.8:
            border_tree(45, cy)
    # ---------------- 池塘点缀 ----------------
    pond = [(x, y) for y in range(24, 33) for x in range(34, 46) if g[y][x] == 'w']
    for (cx, cy) in [(38, 27), (41, 28), (39, 30), (43, 29), (37, 29)]:
        x, y = cell_bottom(cx, cy)
        add("lotus", x - 4, y - 10)
    edge = [(x, y) for (x, y) in pond
            if any(g[y + dy][x + dx] == 'g' for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))]
    rng.shuffle(edge)
    for (cx, cy) in edge[:9]:
        x, y = cell_bottom(cx, cy)
        add("reeds", x, y - 6)
    # 溪边石头 (自动贴着水岸)
    for i, y in enumerate([7, 11, 22, 26, 30]):
        big = i % 2 == 0
        at("rock_big" if big else "rock", stream[y] - 2, y, dx=12, dy=-4)
        at("rock" if big else "rock_big", stream[y] + 2, y, dx=-12, dy=-4)
    # ---------------- 花草 ----------------
    free = [(x, y) for y in range(2, 34) for x in range(2, 46) if g[y][x] == 'g']
    rng.shuffle(free)
    used = set()
    count = {"flowers": 0, "bush": 0, "rock": 0}
    for (cx, cy) in free:
        if (cx, cy) in used:
            continue
        r = rng.random()
        if (cx, cy) in reserved:
            continue
        if r < 0.07 and count["flowers"] < 22:
            at(rng.choice(["flowers_white", "flowers_red", "flowers_yellow"]), cx, cy, dy=6)
            count["flowers"] += 1
        elif r < 0.10 and count["bush"] < 12:
            at("bush", cx, cy, dy=4)
            count["bush"] += 1
        elif r < 0.115 and count["rock"] < 8:
            at("rock", cx, cy, dy=-2)
            count["rock"] += 1
        else:
            continue
        used.add((cx, cy))

    # ---------------- 写入导航障碍 'o' ----------------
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
                    if ch == 'g':
                        g[cy][cx] = 'o'
                    elif ch == 'd':
                        g[cy][cx] = 'D'
                    elif ch == 's':
                        g[cy][cx] = 'S'
                    elif ch in ('w', 'F', 'T', 'B'):
                        warnings.append("%s@(%d,%d) 压在了 '%s' 格上" % (kind, cx, cy, ch))
    return g, items, glows, warnings


# ---------------------------------------------------------------------
#  输出
# ---------------------------------------------------------------------
def write_map(g):
    p = os.path.join(ROOT, "data", "village_map.txt")
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w", encoding="utf-8") as f:
        f.write("# 青石村地图 %dx%d  g草 d土路 w水 s石板 t耕地 c作物 T/M/B木桥 F森林 o障碍草地\n" % (W, H))
        for row in g:
            f.write("".join(row) + "\n")


def prop_scene(kind):
    tex, (w, h), rect, _ = PROPS[kind]
    name = "".join(s.capitalize() for s in kind.split("_"))
    lines = ["[gd_scene load_steps=%d format=3]" % (3 if rect else 2), "",
             '[ext_resource type="Texture2D" path="res://assets/art/props/%s" id="1_tex"]' % tex, ""]
    if rect:
        x0, y0, x1, y1 = rect
        lines += ['[sub_resource type="RectangleShape2D" id="RectangleShape2D_1"]',
                  "size = Vector2(%d, %d)" % (x1 - x0, y1 - y0), ""]
    lines += ['[node name="%s" type="StaticBody2D"]' % name,
              "collision_layer = 1", "collision_mask = 0", "",
              '[node name="Sprite" type="Sprite2D" parent="."]',
              'texture = ExtResource("1_tex")',
              "offset = Vector2(0, %d)" % (-h // 2), ""]
    if rect:
        lines += ['[node name="Collision" type="CollisionShape2D" parent="."]',
                  "position = Vector2(%d, %d)" % ((x0 + x1) / 2, (y0 + y1) / 2),
                  'shape = SubResource("RectangleShape2D_1")', ""]
    p = os.path.join(ROOT, "scenes", "props", kind + ".tscn")
    os.makedirs(os.path.dirname(p), exist_ok=True)
    open(p, "w", encoding="utf-8").write("\n".join(lines))


def write_simple_scenes():
    s = os.path.join(ROOT, "scenes", "props")
    open(os.path.join(s, "gate_beam.tscn"), "w", encoding="utf-8").write(
        '[gd_scene load_steps=2 format=3]\n\n'
        '[ext_resource type="Texture2D" path="res://assets/art/props/gate_beam.png" id="1_tex"]\n\n'
        '[node name="GateBeam" type="Node2D"]\n\n'
        '[node name="Sprite" type="Sprite2D" parent="."]\n'
        'texture = ExtResource("1_tex")\n'
        'offset = Vector2(0, -30)\n')
    open(os.path.join(s, "glow.tscn"), "w", encoding="utf-8").write(
        '[gd_scene load_steps=3 format=3]\n\n'
        '[ext_resource type="Texture2D" path="res://assets/art/fx/glow.png" id="1_tex"]\n'
        '[ext_resource type="Script" path="res://scripts/props/glow.gd" id="2_script"]\n\n'
        '[sub_resource type="CanvasItemMaterial" id="CanvasItemMaterial_1"]\n'
        'blend_mode = 1\n\n'
        '[node name="Glow" type="Sprite2D"]\n'
        'modulate = Color(1, 0.72, 0.42, 0.55)\n'
        'material = SubResource("CanvasItemMaterial_1")\n'
        'texture = ExtResource("1_tex")\n'
        'script = ExtResource("2_script")\n')


def write_village(g, items, glows):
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

    # 地面
    nodes.append('[node name="Map" parent="." instance=ExtResource("%s")]' % res("res://scenes/village_map.tscn"))
    nodes.append("")
    # 特效层 (放在 World 之前, 保证路径点画在角色脚下)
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
    # 世界 (Y 排序)
    nodes.append('[node name="World" type="Node2D" parent="."]')
    nodes.append("y_sort_enabled = true")
    nodes.append("")

    for (kind, x, y, kw) in items:
        counter[kind] = counter.get(kind, 0) + 1
        name = "".join(s.capitalize() for s in kind.split("_")) + str(counter[kind])
        if kind == "notice_board":
            inst(name, "World", "res://scenes/props/talk_prop.tscn", x, y,
                 {"prompt": "查看", "texture_path": "res://assets/art/props/notice_board.png",
                  "click_rect": "Rect2(-22, -56, 44, 58)",
                  "lines": ["【告示】近日山中有野猪出没，村民切勿独自进山。",
                            "【告示】练武场每日卯时开课，迟到者罚站一个时辰。",
                            "落款：青石村 村长 白老"]})
        elif kind == "well":
            inst(name, "World", "res://scenes/props/talk_prop.tscn", x, y,
                 {"prompt": "喝水", "texture_path": "res://assets/art/props/well.png",
                  "collision_size": "Vector2(40, 14)", "collision_offset": "Vector2(0, -7)",
                  "click_rect": "Rect2(-28, -64, 56, 66)", "heal": True,
                  "lines": ["井水清冽见底，映出一张年轻的脸。",
                            "喝了几口，全队的气血与法力都恢复了。"]})
        elif kind == "signpost":
            inst(name, "World", "res://scenes/props/talk_prop.tscn", x, y,
                 {"prompt": "查看", "texture_path": "res://assets/art/props/signpost.png",
                  "collision_size": "Vector2(6, 4)", "collision_offset": "Vector2(0, -2)",
                  "click_rect": "Rect2(-16, -40, 32, 42)",
                  "lines": ["木牌上刻着：东——练武场　西——铁匠铺"]})
        else:
            inst(name, "World", "res://scenes/props/%s.tscn" % kind, x, y)

    # 铜钱
    for i, (cx, cy) in enumerate([(9, 24), (26, 22), (5, 11), (25, 7), (42, 23)]):
        x, y = cell_bottom(cx, cy)
        inst("Coin%d" % (i + 1), "World", "res://scenes/props/coin.tscn", x, y - 14)

    # 木人桩
    for i, (cx, cy) in enumerate([(37, 14), (39, 14), (41, 14)]):
        x, y = cell_bottom(cx, cy)
        inst("Dummy%d" % (i + 1), "World", "res://scenes/props/dummy.tscn", x, y)

    # NPC
    inst("Elder", "World", "res://scenes/props/npc.tscn", 440, 352,
         {"npc_id": "elder", "display_name": "村长 · 白老", "face_dir": 0})
    inst("Smith", "World", "res://scenes/props/npc.tscn", 300, 590,
         {"npc_id": "smith", "display_name": "铁匠 · 石猛", "face_dir": 3})
    inst("Trainer", "World", "res://scenes/props/npc.tscn", 1168, 640,
         {"npc_id": "trainer", "display_name": "教头 · 秦山", "face_dir": 0})
    inst("Child", "World", "res://scenes/props/npc.tscn", 528, 640,
         {"npc_id": "child", "display_name": "小童 · 阿宝", "face_dir": 2})

    # 村北山道口: 主线完成后通往荒野"苍狼岭"
    inst("WildPortal", "World", "res://scenes/props/portal.tscn", 544, 112,
         {"target_scene": "res://scenes/wild.tscn", "require_wild": True, "title": "山道口",
          "prompt_open": "前往苍狼岭", "prompt_locked": "查看",
          "locked_lines": ["山道口立着一块木牌：苍狼岭 —— 野兽出没，闲人免进。",
                            "（先把村里的事情了结，再出村历练吧。）"]})

    # 玩家
    inst("Player", "World", "res://scenes/player.tscn", 448, 1072)

    # 头顶层: 牌坊横梁 + 光晕
    nodes.append("")
    nodes.append('[node name="Overhead" type="Node2D" parent="."]')
    nodes.append("z_index = 20")
    nodes.append("")
    inst("GateBeam", "Overhead", "res://scenes/props/gate_beam.tscn", 448, 938)
    for i, (x, y, sc, col) in enumerate(glows):
        inst("Glow%d" % (i + 1), "Overhead", "res://scenes/props/glow.tscn", x, y,
             {"modulate": "Color(%s, %s, %s, %s)" % col, "scale": "Vector2(%s, %s)" % (sc, sc)})

    # HUD
    nodes.append("")
    nodes.append('[node name="HUD" parent="." instance=ExtResource("%s")]' % res("res://scenes/ui/hud.tscn"))

    out = ["[gd_scene load_steps=%d format=3]" % (len(ext) + 1), ""]
    for (i, p) in ext:
        kind = "Script" if p.endswith(".gd") else ("Texture2D" if p.endswith(".png") else "PackedScene")
        out.append('[ext_resource type="%s" path="%s" id="%s"]' % (kind, p, i))
    out.append('[ext_resource type="Script" path="res://scripts/village.gd" id="script_main"]')
    out.append("")
    out.append('[node name="Village" type="Node2D"]')
    out.append('script = ExtResource("script_main")')
    out.append("")
    open(os.path.join(ROOT, "scenes", "village.tscn"), "w", encoding="utf-8").write("\n".join(out + nodes) + "\n")


def preview(g, items):
    scale = 16
    im = Image.new("RGB", (W * scale, H * scale), (95, 145, 85))
    d = ImageDraw.Draw(im)
    colors = {'g': (95, 145, 85), 'o': (95, 145, 85), 'd': (200, 166, 120), 'D': (200, 166, 120),
              'S': (170, 170, 165), 'w': (70, 130, 160), 's': (170, 170, 165),
              't': (123, 90, 61), 'c': (120, 150, 70), 'T': (168, 116, 60), 'B': (168, 116, 60), 'F': (45, 85, 55)}
    for y in range(H):
        for x in range(W):
            d.rectangle([x * scale, y * scale, x * scale + scale - 1, y * scale + scale - 1], fill=colors[g[y][x]])
    for (kind, x, y, kw) in items:
        if kind in PROPS and PROPS[kind][2]:
            x0, y0, x1, y1 = PROPS[kind][2]
            d.rectangle([(x + x0) / T * scale, (y + y0) / T * scale, (x + x1) / T * scale - 1, (y + y1) / T * scale - 1],
                        outline=(220, 60, 60))
        d.point((x / T * scale, y / T * scale), fill=(255, 255, 0))
    p = os.path.join(tempfile.gettempdir(), "world_preview.png")
    im.save(p)
    return p


def main():
    g, items, glows, warnings = build_world()
    write_map(g)
    for kind in PROPS:
        prop_scene(kind)
    write_simple_scenes()
    write_village(g, items, glows)
    preview(g, items)
    print("map: %dx%d, props: %d, glows: %d" % (W, H, len(items), len(glows)))
    for w in warnings:
        print("  [警告]", w)


if __name__ == "__main__":
    main()
