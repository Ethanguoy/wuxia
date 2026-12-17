#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""新美术导入：把 tools/src/art/<id>.png (AI 生成的白底 / 深蓝底原图) 加工成工程内使用的文件。

目录约定:
  tools/src/art/<id>.png          原图 (纯色底水墨插画)
  tools/src/art/cut/<id>.png      手工抠好的透明底版本 (可选; 存在就优先用它)
  tools/src/art/<id>_battle_bg.png   战斗背景原图

输出:
  assets/art/characters/portraits/<id>.png   战斗立绘, 统一 220 高
  assets/art/characters/sprites/<id>.png     地图小人 (显示尺寸的 2 倍)
  assets/art/characters/faces/<id>.png       头像 (仅人物, 96x96)
  assets/art/backgrounds/<id>_battle_bg.png  战斗背景, 1280x720

用法:  python3 tools/import_art.py [id ...]     (不带参数 = 全部重做)
"""
import os
import sys
from collections import deque

import numpy as np
from PIL import Image, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.dirname(HERE)
SRC = os.path.join(HERE, "src", "art")
ART = os.path.join(PROJECT, "assets", "art")

PORTRAIT_H = 220
SPRITE_SCALE = 2
FACE_H = 96

# id: (类型, 地图上的显示高度 px, 背景容差, 说明)
#   类型 human = 人物 (额外裁头像) / monster = 野兽与机关
#   容差: 与背景色的最大通道差
#   key: "white" 白底 / "blue" 深蓝底 (按颜色特征抠, 容忍底纹与脚下投影)
#   shadow: 白底图脚下的浅灰投影是否一并去掉
ART_SPEC = {
    # ---- 伙伴 ----
    "tie": ("human", 56, 30, "铁山", "white", True), "mo": ("human", 52, 30, "墨离", "white", True), "ye": ("human", 52, 30, "夜无声", "white", True),
    # ---- 邯郸城 NPC ----
    "cheng_shou": ("human", 56, 30, "城守赵烈", "white", True), "mo_xin": ("human", 52, 30, "墨辛", "white", True),
    "yao_shi": ("human", 50, 48, "回春堂药师", "blue", False), "bing_qi": ("human", 50, 30, "神兵阁掌柜", "white", True),
    "bao_shi": ("human", 50, 30, "宝石斋掌柜", "white", True), "tie_jiang": ("human", 56, 30, "铁匠欧冶", "white", True),
    "zhang_gui": ("human", 50, 30, "客栈掌柜", "white", True), "ta_shi": ("human", 52, 24, "守塔人", "white", True),
    "lei_tai": ("human", 54, 30, "擂台教头", "white", True), "shuo_shi": ("human", 48, 30, "说书人", "white", True),
    "xiao_er": ("human", 46, 30, "酒肆伙计", "white", True),
    # ---- 黑风寨 ----
    "fz_archer": ("monster", 52, 30, "山贼弓手", "white", True), "fz_dog": ("monster", 42, 30, "恶犬", "white", True),
    "fz_shield": ("monster", 54, 30, "刀盾兵", "white", True), "fz_cyclops": ("monster", 62, 30, "独眼龙", "white", True),
    "fz_chief": ("monster", 70, 30, "屠千钧", "white", True),
    # ---- 云梦泽 ----
    "sw_croc": ("monster", 36, 30, "泽鳄", "white", True), "sw_spider": ("monster", 40, 30, "毒蛛", "white", True),
    "sw_toad": ("monster", 36, 30, "瘴气蛙", "white", True), "sw_ghost": ("monster", 54, 30, "水鬼", "white", True),
    "sw_adept": ("monster", 54, 30, "阴阳方士", "white", True), "sw_shaman": ("monster", 54, 30, "巫祝", "white", True),
    "sw_priest": ("monster", 62, 30, "邹玄", "white", True),
    # ---- 太虚雪峰 ----
    "sn_wolf": ("monster", 44, 48, "雪狼", "blue", False), "sn_ape": ("monster", 64, 48, "冰猿", "blue", False),
    "sn_owl": ("monster", 44, 48, "雪枭", "blue", False), "sn_spirit": ("monster", 56, 52, "冰魄灵", "blue", False),
    "sn_rogue": ("monster", 54, 30, "剑宗弃徒", "white", True), "sn_demon": ("monster", 64, 48, "冷千秋", "blue", False),
    # ---- 机关城 ----
    "mc_dog": ("monster", 44, 30, "机关犬", "white", True), "mc_yong": ("monster", 60, 30, "机关俑", "white", True),
    "mc_ballista": ("monster", 46, 30, "机关弩", "white", True), "mc_beast": ("monster", 62, 30, "青铜兽", "white", True),
    "mc_rogue": ("monster", 54, 30, "墨家叛徒", "white", True), "mc_giant": ("monster", 78, 30, "玄机", "white", True),
}
BACKGROUNDS = ["fort", "swamp", "snow", "mech"]


def estimate_bg(rgb):
    k = 24
    h, w, _ = rgb.shape
    corners = np.concatenate([
        rgb[:k, :k].reshape(-1, 3), rgb[:k, w - k:].reshape(-1, 3),
        rgb[h - k:, :k].reshape(-1, 3), rgb[h - k:, w - k:].reshape(-1, 3)])
    return np.median(corners, axis=0)


def cut_out(im, tol=30, key="white", shadow=False):
    """纯色底图 -> 透明底。返回 RGBA。
    key = "white": 白底; "blue": 深蓝底 (按"偏蓝且偏暗"判断, 不受底纹深浅影响)
    shadow = True: 白底图脚下的浅灰投影也一并去掉
    """
    rgb = np.asarray(im.convert("RGB")).astype(np.int16)
    h, w, _ = rgb.shape
    bg = estimate_bg(rgb)
    dist = np.abs(rgb - bg).max(axis=2)
    if key == "blue":
        r_, g_, b_ = rgb[..., 0], rgb[..., 1], rgb[..., 2]
        cand = ((b_ - np.maximum(r_, g_)) > 10) & (np.maximum(np.maximum(r_, g_), b_) < 150)
    else:
        cand = dist <= tol
        if shadow:
            # 脚下投影: 图片下方三成里的浅灰 (接近中性色、偏亮) 像素, 只有连着背景才算
            mx = rgb.max(axis=2)
            mn = rgb.min(axis=2)
            grey = (mx - mn <= 22) & (mx >= 165) & (mx <= 248)
            rows = np.zeros((h, 1), bool)
            rows[int(h * 0.68):, 0] = True
            cand = cand | (grey & rows)

    is_bg = np.zeros((h, w), bool)
    q = deque()
    for x in range(w):
        for y in (0, h - 1):
            if cand[y, x] and not is_bg[y, x]:
                is_bg[y, x] = True
                q.append((y, x))
    for y in range(h):
        for x in (0, w - 1):
            if cand[y, x] and not is_bg[y, x]:
                is_bg[y, x] = True
                q.append((y, x))
    while q:
        y, x = q.popleft()
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            ny, nx = y + dy, x + dx
            if 0 <= ny < h and 0 <= nx < w and cand[ny, nx] and not is_bg[ny, nx]:
                is_bg[ny, nx] = True
                q.append((ny, nx))

    # 只保留主体: 删掉不与主体相连的小碎块 (面积不到主体 1% 的)
    fg = ~is_bg
    label = np.zeros((h, w), np.int32)
    sizes = [0]
    cur = 0
    for sy in range(h):
        for sx in range(w):
            if fg[sy, sx] and label[sy, sx] == 0:
                cur += 1
                n = 0
                stack = [(sy, sx)]
                label[sy, sx] = cur
                while stack:
                    y, x = stack.pop()
                    n += 1
                    for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        ny, nx = y + dy, x + dx
                        if 0 <= ny < h and 0 <= nx < w and fg[ny, nx] and label[ny, nx] == 0:
                            label[ny, nx] = cur
                            stack.append((ny, nx))
                sizes.append(n)
    biggest = int(np.argmax(sizes))
    keep = np.zeros((h, w), bool)
    for i in range(1, cur + 1):
        if sizes[i] >= sizes[biggest] * 0.01:
            keep |= label == i
    is_bg = ~keep

    # 边缘柔化: 紧挨背景的两圈像素按"离背景色多远"给半透明, 去掉底色边
    alpha = np.where(is_bg, 0, 255).astype(np.float32)
    near = np.asarray(Image.fromarray((is_bg * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(5))) > 0
    soft = keep & near
    lo, hi = 14, max(16, tol + 10)
    ramp = np.clip((dist - lo) / float(hi - lo), 0.0, 1.0) * 255.0
    alpha = np.where(soft, np.minimum(alpha, ramp), alpha)

    out = np.zeros((h, w, 4), np.uint8)
    out[..., :3] = np.clip(rgb, 0, 255).astype(np.uint8)
    out[..., 3] = alpha.astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def crop_alpha(im, pad=2):
    b = im.getchannel("A").getbbox()
    if b is None:
        return im
    x0, y0, x1, y1 = b
    return im.crop((max(0, x0 - pad), max(0, y0 - pad), min(im.width, x1 + pad), min(im.height, y1 + pad)))


def fit_height(im, height):
    w = max(1, int(round(im.width * height / im.height)))
    return im.resize((w, height), Image.LANCZOS)


def head_crop(im):
    """从全身立绘上裁一个正方形头部区域"""
    b = im.getchannel("A").getbbox()
    h = b[3] - b[1]
    top = b[1]
    band = im.crop((0, top, im.width, top + max(2, int(h * 0.12))))
    bb = band.getchannel("A").getbbox()
    cx = (bb[0] + bb[2]) * 0.5 if bb else im.width * 0.5
    side = h * 0.34
    cy = top + h * 0.16
    box = (int(cx - side * 0.5), int(cy - side * 0.5), int(cx + side * 0.5), int(cy + side * 0.5))
    face = im.crop(box).resize((FACE_H, FACE_H), Image.LANCZOS)
    out = Image.new("RGBA", (FACE_H, FACE_H), (0, 0, 0, 0))
    out.paste(face, (0, 0), face)
    return out


def load_body(aid, tol, key, shadow):
    cut = os.path.join(SRC, "cut", aid + ".png")
    if os.path.exists(cut):
        return crop_alpha(Image.open(cut).convert("RGBA")), "cut"
    return crop_alpha(cut_out(Image.open(os.path.join(SRC, aid + ".png")), tol, key, shadow)), "flood"


def import_art(only):
    p_out = os.path.join(ART, "characters", "portraits")
    s_out = os.path.join(ART, "characters", "sprites")
    f_out = os.path.join(ART, "characters", "faces")
    for d in (p_out, s_out, f_out):
        os.makedirs(d, exist_ok=True)
    done = 0
    for aid, (kind, map_h, tol, label, key, shadow) in ART_SPEC.items():
        if only and aid not in only:
            continue
        src = os.path.join(SRC, aid + ".png")
        if not os.path.exists(src) and not os.path.exists(os.path.join(SRC, "cut", aid + ".png")):
            print("  [跳过] 缺少原图", src)
            continue
        body, how = load_body(aid, tol, key, shadow)
        p = fit_height(body, PORTRAIT_H)
        p.save(os.path.join(p_out, aid + ".png"))
        s = fit_height(body, map_h * SPRITE_SCALE)
        s.save(os.path.join(s_out, aid + ".png"))
        extra = ""
        if kind == "human":
            head_crop(body).save(os.path.join(f_out, aid + ".png"))
            extra = "  头像 %dx%d" % (FACE_H, FACE_H)
        print(f"  [{aid}] {label} ({how}): 立绘 {p.width}x{p.height}  小人 {s.width}x{s.height}{extra}")
        done += 1
    print(f"[art] {done} 个角色 -> portraits / sprites / faces")


def import_backgrounds(only):
    out = os.path.join(ART, "backgrounds")
    os.makedirs(out, exist_ok=True)
    tw, th = 1280, 720
    for name in BACKGROUNDS:
        if only and (name + "_battle_bg") not in only:
            continue
        src = os.path.join(SRC, name + "_battle_bg.png")
        if not os.path.exists(src):
            print("  [跳过] 缺少背景原图", src)
            continue
        im = Image.open(src).convert("RGB")
        k = max(tw / im.width, th / im.height)
        im = im.resize((int(round(im.width * k)), int(round(im.height * k))), Image.LANCZOS)
        x = (im.width - tw) // 2
        y = (im.height - th) // 2
        im.crop((x, y, x + tw, y + th)).save(os.path.join(out, name + "_battle_bg.png"))
        print(f"[bg] {name}_battle_bg.png {tw}x{th}")


def contact_sheet(path):
    """把全部立绘 / 小人 / 头像拼到一张图上, 方便肉眼检查抠图"""
    p_out = os.path.join(ART, "characters", "portraits")
    s_out = os.path.join(ART, "characters", "sprites")
    f_out = os.path.join(ART, "characters", "faces")
    ids = [a for a in ART_SPEC if os.path.exists(os.path.join(p_out, a + ".png"))]
    cell_w, cell_h = 200, 250
    cols = 8
    rows = (len(ids) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * cell_w, rows * cell_h), (86, 110, 86))
    for i, aid in enumerate(ids):
        x0 = (i % cols) * cell_w
        y0 = (i // cols) * cell_h
        p = Image.open(os.path.join(p_out, aid + ".png")).convert("RGBA")
        if p.width > cell_w - 8:
            p = fit_height(p, int(p.height * (cell_w - 8) / p.width))
        sheet.paste(p, (x0 + (cell_w - p.width) // 2, y0 + 4), p)
        s = Image.open(os.path.join(s_out, aid + ".png")).convert("RGBA")
        sheet.paste(s, (x0 + 6, y0 + cell_h - s.height - 6), s)
        f = os.path.join(f_out, aid + ".png")
        if os.path.exists(f):
            face = Image.open(f).convert("RGBA").resize((48, 48), Image.LANCZOS)
            sheet.paste(face, (x0 + cell_w - 54, y0 + cell_h - 54), face)
    sheet.save(path)
    print("[sheet]", path)


if __name__ == "__main__":
    only = set(sys.argv[1:])
    import_art(only)
    import_backgrounds(only)
    contact_sheet(os.path.join("/tmp", "art_contact.png"))
