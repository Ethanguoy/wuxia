#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""荒野怪物素材导入：把 AI 生成的怪物原图 (tools/src/monsters/) 加工成工程内使用的文件。

目录约定:
  tools/src/monsters/<id>.png       AI 生成的原图 (白底水墨插画)
  tools/src/monsters/cut/<id>.png   抠好图的透明底版本 (可选; 存在就优先用它)
  tools/src/monsters/wild_battle_bg.png   荒野战斗背景原图

处理步骤:
  1) 去背景: 有 cut/ 版本就直接用; 没有则从四周向内漫水填充"接近背景色"的像素
  2) 裁掉四周透明边, 统一身高后输出 战斗立绘 (portraits) 与 地图小人 (sprites)
  3) 荒野战斗背景缩放到 1280x720

白底图里的浅色毛发 (白虎) 和被身体围住的空白 (盘蛇) 用漫水填充容易出错,
所以白底原图只当备份: 重新生成原图后, 先用抠图工具去掉背景并存到 cut/ 再跑本脚本。

用法:  python tools/import_monsters.py
"""
import os
from collections import deque

import numpy as np
from PIL import Image, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.dirname(HERE)
SRC = os.path.join(HERE, "src", "monsters")
ART = os.path.join(PROJECT, "assets", "art")

PORTRAIT_H = 220      # 战斗立绘统一身高 (与人物立绘一致, 显示倍率由战斗面板按物种给)
SPRITE_SCALE = 2      # 地图小人是显示尺寸的 2 倍 (游戏里按 0.5 缩放显示)

# 物种 -> (原图, 地图上的显示高度 px, 说明)
SPECIES = {
    "wolf": ("wolf.png", 38, "山狼"),
    "boar": ("boar.png", 40, "野猪"),
    "snake": ("snake.png", 30, "毒蛇"),
    "bear": ("bear.png", 58, "黑熊"),
    "tiger": ("tiger.png", 46, "白虎"),
}

BG_DIST = 30          # 与背景色的最大通道差: 超过就不算背景
EDGE_LO, EDGE_HI = 14, 40   # 边缘柔化: 通道差在这两个值之间按比例给半透明


def estimate_bg(rgb):
    """取四个角各 24x24 的中位数当背景色"""
    k = 24
    h, w, _ = rgb.shape
    corners = np.concatenate([
        rgb[:k, :k].reshape(-1, 3), rgb[:k, w - k:].reshape(-1, 3),
        rgb[h - k:, :k].reshape(-1, 3), rgb[h - k:, w - k:].reshape(-1, 3)])
    return np.median(corners, axis=0)


def cut_out(im):
    """白底图 -> 透明底。返回 RGBA。"""
    rgb = np.asarray(im.convert("RGB")).astype(np.int16)
    h, w, _ = rgb.shape
    bg = estimate_bg(rgb)
    dist = np.abs(rgb - bg).max(axis=2)
    cand = dist <= BG_DIST

    # 1) 从四条边出发做漫水填充, 只有连通的"像背景"的像素才算背景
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

    # 2) 只保留主体: 删掉不与主体相连的小碎块 (面积不到主体 1% 的)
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

    # 3) 边缘柔化: 紧挨背景的两圈像素按"离背景色多远"给半透明, 去掉白边
    alpha = np.where(is_bg, 0, 255).astype(np.float32)
    near = np.asarray(Image.fromarray((is_bg * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(5))) > 0
    soft = keep & near
    ramp = np.clip((dist - EDGE_LO) / float(EDGE_HI - EDGE_LO), 0.0, 1.0) * 255.0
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


def load_body(sid, fn):
    """优先用 cut/ 里抠好图的版本, 没有再对白底原图做漫水填充"""
    cut = os.path.join(SRC, "cut", fn)
    if os.path.exists(cut):
        return crop_alpha(Image.open(cut).convert("RGBA")), "cut"
    return crop_alpha(cut_out(Image.open(os.path.join(SRC, fn)))), "flood"


def import_species():
    p_out = os.path.join(ART, "characters", "portraits")
    s_out = os.path.join(ART, "characters", "sprites")
    os.makedirs(p_out, exist_ok=True)
    os.makedirs(s_out, exist_ok=True)
    for sid, (fn, map_h, label) in SPECIES.items():
        src = os.path.join(SRC, fn)
        if not os.path.exists(src) and not os.path.exists(os.path.join(SRC, "cut", fn)):
            print("  [跳过] 缺少原图", src)
            continue
        body, how = load_body(sid, fn)
        p = fit_height(body, PORTRAIT_H)
        p.save(os.path.join(p_out, f"{sid}.png"))
        s = fit_height(body, map_h * SPRITE_SCALE)
        s.save(os.path.join(s_out, f"{sid}.png"))
        print(f"  [{sid}] {label} ({how}): 立绘 {p.width}x{p.height}  小人 {s.width}x{s.height}")
    print(f"[monsters] {len(SPECIES)} 个物种 -> portraits / sprites")


def import_background():
    src = os.path.join(SRC, "wild_battle_bg.png")
    if not os.path.exists(src):
        print("  [跳过] 缺少背景原图", src)
        return
    im = Image.open(src).convert("RGB")
    tw, th = 1280, 720
    # 等比缩放后居中裁成 16:9
    k = max(tw / im.width, th / im.height)
    im = im.resize((int(round(im.width * k)), int(round(im.height * k))), Image.LANCZOS)
    x = (im.width - tw) // 2
    y = (im.height - th) // 2
    im.crop((x, y, x + tw, y + th)).save(os.path.join(ART, "backgrounds", "wild_battle_bg.png"))
    print(f"[bg] wild_battle_bg.png {tw}x{th}")


if __name__ == "__main__":
    import_species()
    import_background()
    print("[done]")
