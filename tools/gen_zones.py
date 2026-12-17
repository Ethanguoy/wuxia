#!/usr/bin/env python3
"""生成五张新地图: 邯郸城 / 黑风寨 / 云梦泽 / 太虚雪峰 / 机关城。

每张地图产出三样东西:
  data/<id>_map.txt        字符地图 (图例见 build_world.gd 的 _zone_tile)
  data/zones/<id>.json     运行时布置: 出生点 / 道具 / NPC / 传送口 / 野兽 / 区域名 / 灯光
  scenes/<id>.tscn         极简场景 (Map 瓦片 + World/Player + Effects + HUD), 脚本是 scripts/zone.gd
瓦片场景 scenes/<id>_map.tscn 由 tools/build_world.gd 根据字符地图生成 (跑完本脚本后要再跑它)。

用法: python3 tools/gen_zones.py [地图 id ...]
"""
import json
import os
import random
import sys
from collections import deque

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
T = 32
SOLID = set("wFoDSRPWVaqvH")
# 野兽离出生点 / 传送口 / NPC 至少这么多格: 追击距离 (最大 190 像素) + 游荡半径 (最大 120 像素) 约 9.7 格,
# 留到 10 格, 免得玩家一进门就被追着打
SAFE_SPAWN = 10


class Zone:
    def __init__(self, zid, w, h, fill):
        self.id, self.w, self.h = zid, w, h
        self.g = [[fill] * w for _ in range(h)]
        self.props, self.npcs, self.portals, self.monsters = [], [], [], []
        self.points, self.areas, self.glows, self.signs = {}, [], [], []
        self.blocked = set()      # 被道具 / NPC 占住的格子 (寻路时不可走)
        self.hint = ""
        self.defeat = ""

    # ---------------- 画地图 ----------------
    def get(self, x, y):
        return self.g[y][x] if 0 <= x < self.w and 0 <= y < self.h else ""

    def put(self, x, y, ch):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.g[y][x] = ch

    def rect(self, x0, y0, x1, y1, ch):
        for y in range(max(0, y0), min(self.h, y1 + 1)):
            for x in range(max(0, x0), min(self.w, x1 + 1)):
                self.g[y][x] = ch

    def ellipse(self, cx, cy, rx, ry, ch, keep=None):
        for y in range(cy - ry, cy + ry + 1):
            for x in range(cx - rx, cx + rx + 1):
                if 0 <= x < self.w and 0 <= y < self.h:
                    if ((x - cx) / (rx + 0.5)) ** 2 + ((y - cy) / (ry + 0.5)) ** 2 <= 1.0:
                        if keep is None or self.get(x, y) in keep:
                            self.g[y][x] = ch

    def border(self, ch, n=2):
        for y in range(self.h):
            for x in range(self.w):
                if x < n or y < n or x >= self.w - n or y >= self.h - n:
                    self.g[y][x] = ch

    def corridor(self, a, b, ch, width=2, rnd=None):
        """从 a 走到 b 的弯弯曲曲的通道"""
        x, y = a
        tx, ty = b
        guard = 0
        while (x, y) != (tx, ty) and guard < 400:
            guard += 1
            dx, dy = tx - x, ty - y
            go_x = abs(dx) > abs(dy) if rnd is None else (rnd.random() < abs(dx) / max(1, abs(dx) + abs(dy)))
            if go_x and dx != 0:
                x += 1 if dx > 0 else -1
            elif dy != 0:
                y += 1 if dy > 0 else -1
            for oy in range(width):
                for ox in range(width):
                    self.put(x + ox, y + oy, ch)

    def rows(self):
        return ["".join(r) for r in self.g]

    # ---------------- 摆放 ----------------
    @staticmethod
    def foot(cx, cy):
        return cx * T + T // 2, cy * T + T - 6

    def solid(self, x, y, map_only=False):
        return self.get(x, y) in SOLID or (not map_only and (x, y) in self.blocked)

    def key_cells(self):
        out = [(m["cx"], m["cy"]) for m in self.monsters]
        out += [(n["x"] // T, (n["y"] + 6) // T - 1) for n in self.npcs]
        out += [(p["x"] // T, (p["y"] + 6) // T - 1) for p in self.portals]
        out += [tuple(c) for c in self.points.values()]
        return out

    def connect(self, ground):
        """把走不到的关键格 (野兽 / NPC / 传送口 / 出生点) 挖一条路接到主陆地上"""
        start = tuple(self.points["start"])
        for _ in range(3):
            seen = {start}
            q = deque([start])
            while q:
                x, y = q.popleft()
                for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                    if 0 <= nx < self.w and 0 <= ny < self.h and (nx, ny) not in seen and not self.solid(nx, ny, True):
                        seen.add((nx, ny))
                        q.append((nx, ny))
            missing = [c for c in self.key_cells() if c not in seen]
            if not missing:
                return
            for (cx, cy) in missing:
                # 找最近的已可达格, 直线挖过去
                best = min(seen, key=lambda c: abs(c[0] - cx) + abs(c[1] - cy))
                x, y = cx, cy
                while (x, y) != best:
                    if self.get(x, y) in SOLID:
                        self.put(x, y, ground)
                    if x != best[0]:
                        x += 1 if best[0] > x else -1
                    elif y != best[1]:
                        y += 1 if best[1] > y else -1
                self.put(cx, cy, ground)

    def house(self, kind, cx, cy, w, h, solid_char="H", cover=0.62):
        """房子: 脚底在第 cy 行下沿; 挡住下面六成的格子"""
        px, py = cx * T + T // 2, (cy + 1) * T
        self.props.append({"kind": kind, "x": px, "y": py})
        x0 = (px - w // 2) // T
        x1 = (px + w // 2 - 1) // T
        rows = max(1, int(h * cover / T))
        for y in range(cy - rows + 1, cy + 1):
            for x in range(x0, x1 + 1):
                self.put(x, y, solid_char)
                self.blocked.add((x, y))

    def prop(self, kind, cx, cy, block=True, dx=0, dy=0):
        px, py = self.foot(cx, cy)
        self.props.append({"kind": kind, "x": px + dx, "y": py + dy})
        if block:
            self.blocked.add((cx, cy))

    def npc(self, nid, name, cx, cy, face=0, lines=None):
        px, py = self.foot(cx, cy)
        d = {"id": nid, "name": name, "x": px, "y": py, "face": face}
        if lines:
            d["lines"] = lines
        self.npcs.append(d)
        self.blocked.add((cx, cy))

    def portal(self, to, spawn, cx, cy, title, prompt, locked):
        px, py = self.foot(cx, cy)
        self.portals.append({"to": to, "spawn": spawn, "x": px, "y": py, "title": title, "prompt": prompt, "locked": locked})

    def monster(self, kind, level, cx, cy):
        self.monsters.append({"kind": kind, "level": level, "cx": cx, "cy": cy})

    def glow(self, cx, cy, scale=1.0, color=(1.0, 0.72, 0.42, 0.55), dx=0, dy=-20):
        px, py = self.foot(cx, cy)
        self.glows.append([px + dx, py + dy, scale, list(color)])

    def sign(self, cx, cy, lines, service="", texture="res://assets/art/props/notice_board.png", prompt="查看"):
        px, py = self.foot(cx, cy)
        self.signs.append({"x": px, "y": py, "texture": texture, "lines": lines, "service": service, "prompt": prompt})
        self.blocked.add((cx, cy))

    def point(self, name, cx, cy):
        self.points[name] = [cx, cy]

    def area(self, name, x0, y0, x1, y1):
        self.areas.append([name, x0, y0, x1 - x0 + 1, y1 - y0 + 1])

    # ---------------- 检查 ----------------
    def reachable(self):
        start = tuple(self.points.get("start", [self.w // 2, self.h // 2]))
        seen = {start}
        q = deque([start])
        while q:
            x, y = q.popleft()
            for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if 0 <= nx < self.w and 0 <= ny < self.h and (nx, ny) not in seen and not self.solid(nx, ny):
                    seen.add((nx, ny))
                    q.append((nx, ny))
        return seen

    def anchors(self):
        """出生点、传送口与 NPC 所在的格子 (都是"玩家会停下来"的地方)。"""
        out = [tuple(c) for c in self.points.values()]
        for p in self.portals + self.npcs:
            out.append((p["x"] // T, (p["y"] + 6) // T - 1))
        return out

    def too_close(self, cx, cy):
        return any((cx - ax) ** 2 + (cy - ay) ** 2 < SAFE_SPAWN ** 2 for ax, ay in self.anchors())

    def clear_spawns(self):
        """离入口太近的野兽挪到最近的、够远又走得到的空地上。返回挪动记录。"""
        seen = self.reachable()
        used = {(m["cx"], m["cy"]) for m in self.monsters}
        notes = []
        for m in self.monsters:
            cx, cy = m["cx"], m["cy"]
            if not self.too_close(cx, cy):
                continue
            best = None
            for d in range(1, 48):
                for y in range(cy - d, cy + d + 1):
                    for x in range(cx - d, cx + d + 1):
                        if max(abs(x - cx), abs(y - cy)) != d:
                            continue
                        c = (x, y)
                        if c in seen and c not in self.blocked and c not in used and not self.too_close(x, y):
                            if best is None or (x - cx) ** 2 + (y - cy) ** 2 < (best[0] - cx) ** 2 + (best[1] - cy) ** 2:
                                best = c
                if best is not None:
                    break
            if best is None:
                notes.append("%s Lv.%d (%d,%d) 离入口太近, 又找不到地方挪" % (m["kind"], m["level"], cx, cy))
                continue
            used.discard((cx, cy))
            used.add(best)
            m["cx"], m["cy"] = best
            notes.append("%s Lv.%d (%d,%d) -> (%d,%d)" % (m["kind"], m["level"], cx, cy, best[0], best[1]))
        return notes

    def validate(self):
        seen = self.reachable()
        seen = seen | {(x, y) for (x, y) in seen}
        bad = []
        for m in self.monsters:
            if (m["cx"], m["cy"]) not in seen:
                bad.append("野兽 %s Lv.%d (%d,%d) 走不到" % (m["kind"], m["level"], m["cx"], m["cy"]))
            elif self.too_close(m["cx"], m["cy"]):
                bad.append("野兽 %s Lv.%d (%d,%d) 离入口太近" % (m["kind"], m["level"], m["cx"], m["cy"]))
        for n in self.npcs:
            c = (n["x"] // T, (n["y"] + 6) // T - 1)
            if c not in seen and (c[0], c[1] + 1) not in seen:
                bad.append("NPC %s (%d,%d) 走不到" % (n["id"], c[0], c[1]))
        for p in self.portals:
            c = (p["x"] // T, (p["y"] + 6) // T - 1)
            if c not in seen:
                bad.append("传送口 %s (%d,%d) 走不到" % (p["to"], c[0], c[1]))
        for name, c in self.points.items():
            if tuple(c) not in seen:
                bad.append("出生点 %s %s 走不到" % (name, c))
        return bad

    def write(self):
        os.makedirs(os.path.join(ROOT, "data", "zones"), exist_ok=True)
        with open(os.path.join(ROOT, "data", "%s_map.txt" % self.id), "w", encoding="utf-8") as f:
            f.write("\n".join(self.rows()) + "\n")
        data = {
            "id": self.id, "hint": self.hint, "defeat": self.defeat,
            "points": self.points, "props": self.props, "signs": self.signs, "npcs": self.npcs,
            "portals": self.portals, "monsters": self.monsters, "areas": self.areas, "glows": self.glows,
        }
        with open(os.path.join(ROOT, "data", "zones", "%s.json" % self.id), "w", encoding="utf-8") as f:
            json.dump(data, f, ensure_ascii=False, indent=1)
        # 场景
        sx, sy = self.points["start"]
        px, py = self.foot(sx, sy)
        scene = f'''[gd_scene load_steps=6 format=3]

[ext_resource type="Script" path="res://scripts/zone.gd" id="1_script"]
[ext_resource type="PackedScene" path="res://scenes/{self.id}_map.tscn" id="2_map"]
[ext_resource type="Script" path="res://scripts/props/path_dots.gd" id="3_dots"]
[ext_resource type="Texture2D" path="res://assets/art/fx/click_marker.png" id="4_marker"]
[ext_resource type="Script" path="res://scripts/props/click_marker.gd" id="5_mark"]
[ext_resource type="PackedScene" path="res://scenes/player.tscn" id="6_player"]
[ext_resource type="PackedScene" path="res://scenes/ui/hud.tscn" id="7_hud"]

[node name="{self.id.capitalize()}" type="Node2D"]
script = ExtResource("1_script")
zone_id = "{self.id}"

[node name="Map" parent="." instance=ExtResource("2_map")]

[node name="Effects" type="Node2D" parent="."]

[node name="PathDots" type="Node2D" parent="Effects"]
script = ExtResource("3_dots")

[node name="ClickMarker" type="Sprite2D" parent="Effects"]
visible = false
texture = ExtResource("4_marker")
script = ExtResource("5_mark")

[node name="World" type="Node2D" parent="."]
y_sort_enabled = true

[node name="Player" parent="World" instance=ExtResource("6_player")]
position = Vector2({px}, {py})

[node name="HUD" parent="." instance=ExtResource("7_hud")]
'''
        with open(os.path.join(ROOT, "scenes", "%s.tscn" % self.id), "w", encoding="utf-8") as f:
            f.write(scene)
        return len(self.props), len(self.npcs), len(self.monsters)


def scatter(z, kinds, n, rnd, keep_chars, avoid):
    """在空地上随机撒装饰; 不挡关键格 (avoid 里的格子及其四邻)"""
    # 关键格 (要避开的地方 / NPC / 传送口 / 出生点) 及其四邻不放东西
    key = set(avoid)
    for n_ in z.npcs:
        key.add((n_["x"] // T, (n_["y"] + 6) // T - 1))
    for p_ in z.portals:
        key.add((p_["x"] // T, (p_["y"] + 6) // T - 1))
    for c_ in z.points.values():
        key.add(tuple(c_))
    avoid = key | {(x + dx, y + dy) for (x, y) in key for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))}
    placed = 0
    tries = 0
    while placed < n and tries < n * 40:
        tries += 1
        x, y = rnd.randrange(3, z.w - 3), rnd.randrange(3, z.h - 3)
        if z.get(x, y) not in keep_chars or (x, y) in z.blocked:
            continue
        if any((x + dx, y + dy) in avoid for dx in (-1, 0, 1) for dy in (-1, 0, 1)):
            continue
        z.prop(rnd.choice(kinds), x, y)
        placed += 1


# =====================================================================
#  邯郸城
# =====================================================================
def gen_town():
    z = Zone("town", 60, 44, "l")
    z.border("W", 2)
    # 四座城门
    z.rect(0, 21, 1, 22, "p")
    z.rect(58, 21, 59, 22, "p")
    z.rect(29, 0, 30, 1, "p")
    z.rect(29, 42, 30, 43, "p")
    # 十字大街与中心广场
    z.rect(2, 21, 57, 22, "p")
    z.rect(29, 2, 30, 41, "p")
    z.rect(22, 16, 37, 27, "p")
    z.area("中心广场", 22, 16, 37, 27)

    # 城守府 (西北)
    z.house("house_town_a", 12, 11, 176, 150)
    z.npc("cheng_shou", "城守 · 赵烈", 12, 12, lines=[
        "邯郸城有我在，乱不了。", "城防要紧，闲杂人等别在府前逗留。", "你若有心报国，先把黑风寨的贼人清了。"])
    z.npc("mo_xin", "墨者 · 墨辛", 17, 13, lines=[
        "墨家讲的是兼爱非攻，可如今……唉。", "机关城那边，已经很久没有消息了。"])
    z.area("城守府", 4, 4, 26, 18)
    # 回春堂 (北街)
    z.house("house_town_b", 23, 11, 160, 142)
    z.npc("yao_shi", "回春堂 · 药师", 23, 12, lines=["救命的丹药，害人的毒草，我都分得清。", "看看需要什么药？"])
    # 神兵阁 / 宝石斋 / 试炼塔 (东北)
    z.house("house_town_b", 38, 11, 160, 142)
    z.npc("bing_qi", "神兵阁 · 掌柜", 38, 12, lines=["刀剑无眼，趁手的兵器能救命。", "神兵阁的东西，件件都拿得出手。"])
    z.house("house_town_c", 47, 11, 152, 138)
    z.npc("bao_shi", "宝石斋 · 掌柜", 47, 12, lines=["宝石虽小，镶对了地方能顶半件装备。", "三颗同阶的能合成一颗高一阶的。"])
    z.house("pagoda", 54, 10, 96, 168)
    z.npc("ta_shi", "试炼塔 · 守塔人", 54, 11, lines=["试炼塔十五层，越往上越凶。", "量力而行，败了也不丢人。"])
    z.area("试炼塔", 50, 3, 57, 14)
    # 铁匠铺 / 客栈 (西南)
    z.house("house_town_c", 9, 30, 152, 138)
    z.npc("tie_jiang", "铁匠 · 欧冶", 9, 31, lines=["好钢要千锤百炼，装备也一样。", "强化、镶嵌都在行囊里办，带够强化石和铜钱就行。"])
    z.prop("forge", 13, 31)
    z.prop("anvil", 15, 32)
    z.house("house_town_a", 21, 30, 176, 150)
    z.npc("zhang_gui", "客栈 · 掌柜", 21, 31, lines=["客官里边请！", "小店虽小，被褥干净。歇歇脚，伤势就好得快。"])
    z.area("客栈", 16, 25, 27, 38)
    # 酒肆 / 说书摊 / 擂台 (东南)
    z.house("house_town_b", 38, 30, 160, 142)
    z.npc("xiao_er", "酒肆 · 伙计", 38, 31, lines=["客官喝点什么？", "店里消息最灵，想听什么只管问。"])
    z.npc("tie", "铁山", 42, 32, face=2, lines=["……喝酒。", "屠千钧那厮，欠我一条命。"])
    z.prop("barrel", 35, 32)
    z.prop("crate", 44, 31)
    z.prop("stall", 47, 27)
    z.npc("shuo_shi", "说书人", 47, 28, lines=["话说这邯郸城里，最近最热闹的事……", "客官且听下回分解。"])
    z.house("arena", 50, 36, 176, 104)
    z.npc("lei_tai", "擂台 · 教头", 50, 37, lines=["邯郸城的擂台，立着就没输过。", "三档对手，一档比一档狠。"])
    z.area("擂台", 45, 31, 56, 40)
    # 广场上的悬赏榜 / 水井 / 摊位
    z.sign(25, 18, ["【邯郸城悬赏榜】", "猎够数就能来领赏，领完还能再接。"], service="bounty", prompt="看悬赏")
    z.prop("well", 34, 18)
    z.prop("stall", 24, 26)
    z.prop("stall", 35, 26)
    for (x, y) in [(22, 16), (37, 16), (22, 27), (37, 27)]:
        z.prop("stone_lantern", x, y)
        z.glow(x, y, 1.4, (1.0, 0.78, 0.45, 0.5), dy=-30)
    # 城门楼
    for (x, y) in [(1, 21), (58, 21), (29, 1), (30, 42)]:
        z.props.append({"kind": "city_gate", "x": x * T + T // 2, "y": (y + 1) * T + 8})

    # 传送口: 四门 + 机关密道
    z.portal("wild", "from_town", 4, 21, "西门", "出城往苍狼岭", "西门外的官道通向西边的苍狼岭。")
    z.portal("fort", "from_town", 55, 21, "东门", "出城往黑风寨", "东门外是黑风岭，山贼盘踞，城守不许百姓出城。")
    z.portal("swamp", "from_town", 29, 4, "南门", "出城往云梦泽", "南门外的泽国常年瘴气弥漫，寻常人进去便出不来。")
    z.portal("snow", "from_town", 30, 39, "北门", "出城往太虚雪峰", "北门外大雪封山，没有墨家的人带路，谁也上不去。")
    z.portal("mech", "from_town", 7, 15, "机关密道", "进入机关城", "一口枯井，井壁上刻着墨家的机关纹。墨辛说，这就是通往机关城的密道。")
    z.point("start", 30, 23)
    z.point("from_wild", 5, 21)
    z.point("from_fort", 54, 21)
    z.point("from_swamp", 29, 5)
    z.point("from_snow", 30, 38)
    z.point("from_mech", 8, 16)
    # 街景
    rnd = random.Random(11)
    scatter(z, ["tree_round", "bamboo", "bush", "flowers_red", "flowers_white", "flowers_yellow", "lantern_post", "banner"], 46, rnd,
            "l", {(x, y) for x in range(z.w) for y in range(z.h) if z.get(x, y) != "l"})
    for n in z.props:
        if n["kind"] == "lantern_post":
            z.glows.append([n["x"], n["y"] - 40, 1.3, [1.0, 0.74, 0.42, 0.5]])
    z.hint = "邯郸城：城守府在西北，回春堂在北街，神兵阁、宝石斋、试炼塔在东北，客栈与铁匠铺在西南，酒肆、说书摊、擂台在东南。按 M 看舆图。"
    return z


# =====================================================================
#  黑风寨
# =====================================================================
def gen_fort():
    z = Zone("fort", 56, 40, "k")
    z.border("V", 2)
    z.rect(0, 19, 1, 20, "k")             # 西门
    z.rect(24, 8, 53, 31, "V")            # 内寨木墙
    z.rect(25, 9, 52, 30, "k")
    z.rect(24, 19, 24, 20, "k")           # 内寨西门
    z.rect(38, 8, 39, 8, "k")             # 北侧小门
    z.rect(44, 14, 52, 25, "r")           # 聚义厅
    z.rect(43, 19, 43, 20, "r")
    z.rect(4, 4, 20, 7, "r")
    z.rect(6, 31, 18, 35, "r")
    z.area("寨门", 2, 14, 12, 25)
    z.area("外寨", 12, 4, 23, 35)
    z.area("内寨", 25, 9, 42, 30)
    z.area("聚义厅", 44, 14, 52, 25)
    z.props.append({"kind": "fort_gate", "x": 2 * T + T // 2, "y": 21 * T + 4})
    z.props.append({"kind": "fort_gate", "x": 24 * T + T // 2, "y": 21 * T + 4})
    # 帐篷与杂物
    z.house("tent_a", 30, 13, 96, 76)
    z.house("tent_b", 36, 13, 80, 68)
    z.house("tent_a", 30, 26, 96, 76)
    z.house("tent_b", 38, 27, 80, 68)
    z.house("tent_a", 48, 12, 96, 76)
    z.prop("watchtower", 8, 16)
    z.prop("watchtower", 8, 24)
    z.prop("watchtower", 22, 16)
    z.prop("campfire", 33, 20)
    z.glow(33, 20, 2.4, (1.0, 0.6, 0.3, 0.6), dy=-10)
    for (x, y, k) in [(27, 17, "crate"), (28, 23, "barrel"), (40, 17, "weapon_rack"), (41, 23, "weapon_rack"),
                      (46, 16, "banner"), (50, 23, "banner"), (34, 23, "crate"), (12, 20, "banner")]:
        z.prop(k, x, y)
    for (x, y) in [(46, 15), (50, 15), (46, 24), (50, 24)]:
        z.prop("brazier", x, y)
        z.glow(x, y, 1.6, (1.0, 0.55, 0.25, 0.6), dy=-34)
    # 野兽
    for (x, y) in [(9, 9), (11, 28), (15, 18), (17, 32), (20, 9), (14, 13)]:
        z.monster("fz_minion", 7, x, y)
    for (x, y) in [(15, 6), (18, 27)]:
        z.monster("fz_dog", 7, x, y)
    for (x, y) in [(27, 19), (33, 11), (35, 29)]:
        z.monster("fz_archer", 8, x, y)
    for (x, y) in [(36, 17), (40, 21)]:
        z.monster("fz_shield", 9, x, y)
    z.monster("fz_cyclops", 9, 41, 19)
    z.monster("fz_chief", 10, 49, 19)
    z.portal("town", "from_fort", 3, 19, "下山的路", "回邯郸城", "")
    z.point("start", 4, 20)
    z.point("from_town", 4, 19)
    z.connect("k")
    rnd = random.Random(5)
    scatter(z, ["rock", "rock_big", "bush", "tree_pine", "crate", "barrel"], 30, rnd, "k",
            {(m["cx"], m["cy"]) for m in z.monsters} | {(4, 19), (4, 20), (3, 19), (24, 19), (24, 20), (43, 19), (43, 20)})
    z.hint = "黑风寨：外寨是喽啰和恶犬，内寨有弓手与刀盾兵，聚义厅里坐着屠千钧。打不过就回邯郸城歇一歇。"
    z.defeat = "全队力竭，被铁山拖回了邯郸城。\n气血已恢复，山贼还在老地方等着。"
    return z


# =====================================================================
#  云梦泽
# =====================================================================
def gen_swamp():
    z = Zone("swamp", 56, 40, "a")
    rnd = random.Random(7)
    for _ in range(30):
        z.ellipse(rnd.randrange(5, 51), rnd.randrange(5, 35), rnd.randrange(2, 5), rnd.randrange(2, 4), "z")
    paths = [((28, 2), (28, 9)), ((28, 9), (20, 14)), ((20, 14), (12, 24)), ((28, 9), (37, 12)), ((37, 12), (48, 9)),
             ((37, 12), (44, 24)), ((44, 24), (47, 32)), ((44, 24), (30, 34)), ((30, 34), (12, 25)), ((20, 14), (10, 9)),
             ((48, 9), (44, 24))]
    for a, b in paths:
        z.corridor(a, b, "z", 2, rnd)
    z.rect(26, 2, 30, 6, "z")
    z.rect(44, 30, 50, 35, "z")            # 祭坛
    z.rect(10, 22, 17, 27, "z")            # 墨离的草庐
    z.border("a", 2)
    for _ in range(16):
        cx, cy = rnd.randrange(4, 52), rnd.randrange(4, 36)
        for _ in range(rnd.randrange(3, 7)):
            x, y = cx + rnd.randrange(-1, 2), cy + rnd.randrange(-1, 2)
            if z.get(x, y) == "z":
                z.put(x, y, "u")
    z.area("泽口", 24, 2, 32, 8)
    z.area("芦苇荡", 6, 6, 24, 16)
    z.area("草庐", 9, 21, 18, 28)
    z.area("祭坛", 43, 29, 51, 36)
    z.house("house_thatch", 13, 23, 144, 128, cover=0.5)
    z.npc("mo", "墨离", 14, 24, lines=["……这琴声，泽里的水鬼都听得见。", "邹玄在东南的祭坛。"])
    for (x, y) in [(44, 30), (50, 30), (44, 35), (50, 35)]:
        z.prop("stone_lantern", x, y)
        z.glow(x, y, 1.5, (0.5, 1.0, 0.8, 0.5), dy=-30)
    z.props.append({"kind": "statue", "x": 47 * T + T // 2, "y": 31 * T})
    z.blocked.update({(47, 30)})
    for (x, y, k) in [(26, 6, "campfire"), (16, 26, "crate"), (20, 16, "reeds"), (36, 14, "reeds")]:
        if z.get(x, y) in "zu":
            z.prop(k, x, y)
    for (x, y, lv) in [(24, 9, 11), (18, 12, 11), (9, 10, 11), (36, 9, 11), (40, 18, 11), (32, 30, 11)]:
        z.monster("sw_croc", lv, x, y)
    for (x, y, lv) in [(22, 18, 11), (14, 18, 11), (46, 11, 11), (42, 27, 11), (26, 33, 11)]:
        z.monster("sw_spider", lv, x, y)
    for (x, y, lv) in [(12, 26, 12), (34, 22, 12), (48, 26, 12), (20, 31, 12)]:
        z.monster("sw_toad", lv, x, y)
    for (x, y, lv) in [(30, 14, 13), (40, 12, 13), (36, 31, 13), (28, 28, 13)]:
        z.monster("sw_ghost", lv, x, y)
    for (x, y, lv) in [(44, 21, 13), (38, 27, 13)]:
        z.monster("sw_adept", lv, x, y)
    for (x, y, lv) in [(46, 28, 14), (42, 33, 14)]:
        z.monster("sw_shaman", lv, x, y)
    z.monster("sw_priest", 14, 48, 33)
    z.portal("town", "from_swamp", 28, 3, "泽口", "回邯郸城", "")
    z.point("start", 28, 5)
    z.point("from_town", 28, 4)
    z.connect("z")
    key = {(m["cx"], m["cy"]) for m in z.monsters} | {(28, 3), (28, 4), (28, 5), (14, 24)}
    scatter(z, ["reeds", "lotus", "dead_tree", "bones", "bush", "rock"], 44, rnd, "z", key)
    z.hint = "云梦泽：毒物藏在草丛里，水鬼在夜里游荡。东南的祭坛是阴阳家祭酒邹玄的老巢。"
    z.defeat = "全队力竭，逃出了泽国。\n气血已恢复，泽里的东西还在老地方等着。"
    return z


# =====================================================================
#  太虚雪峰
# =====================================================================
def gen_snow():
    z = Zone("snow", 56, 40, "q")
    clearings = [(28, 31, 11, 5), (19, 22, 7, 5), (38, 21, 7, 5), (14, 12, 6, 4), (41, 10, 6, 4), (28, 6, 9, 4)]
    for (cx, cy, rx, ry) in clearings:
        z.ellipse(cx, cy, rx, ry, "n")
    for a, b in [((28, 38), (28, 31)), ((28, 31), (19, 22)), ((28, 31), (38, 21)), ((19, 22), (14, 12)), ((38, 21), (41, 10)),
                 ((14, 12), (28, 6)), ((41, 10), (28, 6)), ((19, 22), (38, 21))]:
        z.corridor(a, b, "n", 2)
    z.rect(26, 36, 30, 38, "n")
    z.ellipse(24, 31, 3, 2, "i", keep="n")
    z.ellipse(41, 22, 2, 2, "i", keep="n")
    z.ellipse(13, 13, 2, 1, "i", keep="n")
    z.border("q", 2)
    z.rect(26, 37, 30, 39, "n")
    z.area("山脚", 18, 26, 39, 38)
    z.area("松林", 10, 16, 46, 27)
    z.area("绝顶", 19, 2, 37, 10)
    z.prop("campfire", 36, 28)
    z.glow(36, 28, 2.2, (1.0, 0.62, 0.3, 0.6), dy=-10)
    z.npc("ye", "夜无声", 37, 29, lines=["……", "冷千秋在山顶。他的剑，比这雪还冷。"])
    z.props.append({"kind": "statue", "x": 28 * T + T // 2, "y": 4 * T})
    z.blocked.add((28, 3))
    for (x, y, lv) in [(22, 30, 15), (33, 30, 15), (27, 27, 15), (36, 34, 15), (19, 34, 15)]:
        z.monster("sn_wolf", lv, x, y)
    for (x, y, lv) in [(17, 21, 15), (37, 20, 15)]:
        z.monster("sn_ape", lv, x, y)
    for (x, y, lv) in [(15, 12, 16), (42, 10, 16), (28, 18, 16)]:
        z.monster("sn_owl", lv, x, y)
    for (x, y, lv) in [(21, 7, 17), (35, 7, 17), (24, 11, 17)]:
        z.monster("sn_spirit", lv, x, y)
    for (x, y, lv) in [(33, 10, 17), (39, 14, 17)]:
        z.monster("sn_rogue", lv, x, y)
    z.monster("sn_demon", 18, 28, 6)
    z.portal("town", "from_snow", 28, 37, "下山", "回邯郸城", "")
    z.point("start", 28, 36)
    z.point("from_town", 28, 37)
    z.connect("n")
    rnd = random.Random(3)
    key = {(m["cx"], m["cy"]) for m in z.monsters} | {(28, 36), (28, 37), (37, 29), (36, 28)}
    scatter(z, ["pine_snow", "ice_crystal", "rock_big", "rock"], 40, rnd, "n", key)
    z.hint = "太虚雪峰：山脚的雪狼最弱，越往上越凶。绝顶上住着剑魔冷千秋。"
    z.defeat = "全队力竭，滚下了山。\n气血已恢复，雪峰上的东西还在老地方等着。"
    return z


# =====================================================================
#  机关城
# =====================================================================
def gen_mech():
    z = Zone("mech", 56, 40, "w")
    z.rect(2, 17, 10, 22, "x")             # 入口
    z.rect(11, 19, 18, 20, "y")            # 入口甬道
    z.rect(19, 13, 29, 26, "x")            # 前殿
    z.rect(24, 10, 25, 12, "y")            # 北甬道
    z.rect(20, 3, 30, 9, "x")              # 北殿
    z.rect(24, 27, 25, 29, "y")            # 南甬道
    z.rect(20, 30, 30, 36, "x")            # 南殿
    z.rect(30, 19, 33, 20, "y")            # 东甬道
    z.rect(34, 14, 44, 25, "x")            # 东殿
    z.rect(45, 19, 46, 20, "y")            # 核心甬道
    z.rect(47, 12, 53, 27, "y")            # 核心
    for (x, y) in [(22, 16), (26, 16), (22, 23), (26, 23)]:
        z.put(x, y, "v")
    for (x, y) in [(37, 17), (41, 17), (37, 22), (41, 22)]:
        z.put(x, y, "v")
    z.area("入口", 2, 17, 10, 22)
    z.area("前殿", 19, 13, 29, 26)
    z.area("北殿", 20, 3, 30, 9)
    z.area("南殿", 20, 30, 30, 36)
    z.area("东殿", 34, 14, 44, 25)
    z.area("机关核心", 47, 12, 53, 27)
    for (x, y) in [(20, 14), (28, 14), (20, 25), (28, 25), (21, 4), (29, 4), (21, 35), (29, 35), (35, 15), (43, 15), (35, 24), (43, 24)]:
        z.prop("bronze_pillar", x, y)
    for (x, y) in [(48, 13), (52, 13), (48, 26), (52, 26)]:
        z.prop("brazier", x, y)
        z.glow(x, y, 1.8, (0.4, 0.95, 1.0, 0.55), dy=-34)
    for (x, y) in [(5, 18), (8, 21), (23, 19), (27, 20), (39, 19), (50, 16), (50, 23)]:
        z.prop("gear_pile", x, y)
    z.props.append({"kind": "statue", "x": 53 * T, "y": 20 * T})
    z.blocked.add((52, 19))
    for (x, y, lv) in [(8, 19, 19), (22, 15, 19), (27, 24, 19), (22, 33, 19), (28, 33, 19), (36, 20, 19)]:
        z.monster("mc_dog", lv, x, y)
    for (x, y, lv) in [(22, 24, 19), (27, 15, 19), (23, 6, 19), (28, 6, 19), (26, 33, 19)]:
        z.monster("mc_yong", lv, x, y)
    for (x, y, lv) in [(25, 5, 20), (25, 34, 20), (38, 16, 20), (40, 23, 20)]:
        z.monster("mc_ballista", lv, x, y)
    z.monster("mc_beast", 20, 42, 19)
    z.monster("mc_beast", 20, 36, 23)
    for (x, y, lv) in [(40, 16, 21), (38, 23, 21), (49, 15, 21), (51, 24, 21)]:
        z.monster("mc_rogue", lv, x, y)
    z.monster("mc_giant", 22, 51, 20)
    z.portal("town", "from_mech", 3, 19, "密道", "回邯郸城", "")
    z.point("start", 4, 20)
    z.point("from_town", 4, 19)
    z.hint = "机关城：铜墙铁壁，机关遍地。穿过前殿与东殿，核心大厅里便是机关巨子玄机。"
    z.defeat = "全队力竭，从密道退了出来。\n气血已恢复，机关城还在运转。"
    return z


GENERATORS = {"town": gen_town, "fort": gen_fort, "swamp": gen_swamp, "snow": gen_snow, "mech": gen_mech}


def preview(z, path):
    from PIL import Image, ImageDraw
    colors = {"l": (98, 142, 74), "p": (168, 162, 150), "W": (120, 118, 116), "H": (60, 60, 70), "k": (176, 148, 104),
              "V": (110, 76, 46), "r": (72, 66, 62), "z": (80, 106, 62), "a": (54, 94, 90), "u": (90, 72, 54),
              "n": (226, 234, 240), "i": (170, 210, 228), "q": (34, 66, 54), "x": (150, 118, 70), "y": (118, 96, 66),
              "w": (92, 74, 50), "v": (70, 190, 200)}
    s = 12
    im = Image.new("RGB", (z.w * s, z.h * s), (0, 0, 0))
    d = ImageDraw.Draw(im)
    for y in range(z.h):
        for x in range(z.w):
            d.rectangle([x * s, y * s, x * s + s - 1, y * s + s - 1], fill=colors.get(z.get(x, y), (255, 0, 255)))
    for n in z.props:
        d.rectangle([n["x"] / T * s - 3, n["y"] / T * s - 3, n["x"] / T * s + 3, n["y"] / T * s + 3], outline=(255, 255, 255))
    for n in z.npcs:
        d.ellipse([n["x"] / T * s - 4, n["y"] / T * s - 6, n["x"] / T * s + 4, n["y"] / T * s + 2], fill=(60, 160, 255))
    for n in z.portals:
        d.rectangle([n["x"] / T * s - 4, n["y"] / T * s - 6, n["x"] / T * s + 4, n["y"] / T * s + 2], fill=(255, 220, 0))
    for m in z.monsters:
        d.ellipse([m["cx"] * s + 1, m["cy"] * s + 1, m["cx"] * s + s - 2, m["cy"] * s + s - 2], fill=(230, 50, 50))
        d.text((m["cx"] * s + 1, m["cy"] * s), str(m["level"]), fill=(255, 255, 255))
    im.save(path)


def main():
    ids = sys.argv[1:] or list(GENERATORS)
    for zid in ids:
        z = GENERATORS[zid]()
        for note in z.clear_spawns():
            print("  [入口净空] " + note)
        bad = z.validate()
        n = z.write()
        preview(z, "/tmp/zone_%s.png" % zid)
        print("%s: %dx%d  道具 %d  NPC %d  野兽 %d  %s" % (zid, z.w, z.h, n[0], n[1], n[2], ("问题: " + "; ".join(bad)) if bad else "可达性 OK"))


if __name__ == "__main__":
    main()
