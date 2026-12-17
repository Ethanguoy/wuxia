#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""素材导入管线：把 D:\\AIworks\\wuxia\\assets_library 里的免费素材包加工成工程内使用的文件。

来源目录 (只读, 不要改):
  assets_library/jianghu_immortal_peaks   主角 8 方向像素动画 (yusufkrtp)
  assets_library/xianxia_characters       512 张 256x256 水墨立绘 (QUACH NHAT TAN)
  assets_library/xianxia_ui               像素仙侠 UI 套件 (Ruins0707)

输出到工程 assets/art/ 下 (见 README.md 的目录说明):
  characters/hero/        主角行走 / 站立 / 出剑 的 4 方向帧条
  characters/portraits/   立绘原图 (战斗面板用)
  characters/sprites/     缩到地图尺寸的半身小人 (村庄里用)
  characters/faces/       头像裁切 (对话框 / 队伍面板用)
  ui/panels|menu|slots|bars|buttons|cursor|checkbox|slider   UI 九宫格与图标
  ui/misc/                旧版遗留的铜钱 / 剑 / 印章 / 暗角

用法:  python tools/import_assets.py
"""
import os
import shutil

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.dirname(HERE)
ART = os.path.join(PROJECT, "assets", "art")
LIB = os.path.normpath(os.path.join(PROJECT, "..", "assets_library"))

HERO_SRC = os.path.join(LIB, "jianghu_immortal_peaks", "JianghuImmortalPeaksLite", "PNG", "32x32", "heroes", "sword_immortal")
CHAR_SRC = os.path.join(LIB, "xianxia_characters", "Set5_Characters")
UI_SRC = os.path.join(LIB, "xianxia_ui", "XianxiaUI_v1", "sprites_1x")

# 工程角色名 -> (立绘编号, 地图上的身高倍率, 说明)
CASTING = {
    "hero": ("C002", 1.0, "少侠：青衫少年剑客"),
    "yan": ("C021", 0.95, "燕小七：白衣女剑客"),
    "shen": ("C038", 0.95, "沈青衣：采药师"),
    "elder": ("C004", 0.95, "白老：村长"),
    "smith": ("C043", 1.05, "石猛：铁匠"),
    "trainer": ("C003", 1.0, "秦教头"),
    "child": ("C161", 0.68, "村童"),
    "bandit_boss": ("C251", 1.12, "恶徒头目"),
    "bandit_a": ("C189", 1.0, "恶徒喽啰·甲"),
    "bandit_b": ("C190", 1.0, "恶徒喽啰·乙"),
    "bandit_c": ("C191", 1.0, "恶徒喽啰·丙"),
    "bandit_d": ("C249", 0.95, "山贼喽啰·丁 (荒野)"),
    "bandit_e": ("C250", 1.0, "山贼喽啰·戊 (荒野)"),
    "hunter": ("C108", 1.0, "老猎户 (荒野营地)"),
}
HERO_ANIMS = ["walk", "idle", "attack"]
HERO_DIRS = ["south", "east", "north", "west"]
SPRITE_H = 104        # 地图小人图片高度 (游戏里按 0.5 缩放显示, 在 2x 窗口里正好 1:1 清晰)
PORTRAIT_H = 220      # 战斗立绘统一身高 (乘以每个角色的 scale)
FACE_H = 96           # 头像边长


def find_portrait(code):
    for fn in os.listdir(CHAR_SRC):
        if fn.startswith(code) and fn.lower().endswith(".png"):
            return os.path.join(CHAR_SRC, fn)
    raise FileNotFoundError(code)


def alpha_bbox(im):
    return im.getchannel("A").getbbox()


def head_crop(im):
    """从全身立绘上裁一个正方形头部区域"""
    b = alpha_bbox(im)
    h = b[3] - b[1]
    top = b[1]
    # 头部中心: 取最上面 12% 那一截不透明像素的水平中心 (避开头上方的剑/飘带)
    band = im.crop((0, top, im.width, top + max(2, int(h * 0.12))))
    bb = alpha_bbox(band)
    cx = (bb[0] + bb[2]) * 0.5
    side = h * 0.36
    cy = top + h * 0.17
    box = (int(cx - side * 0.5), int(cy - side * 0.5), int(cx + side * 0.5), int(cy + side * 0.5))
    face = im.crop(box).resize((FACE_H, FACE_H), Image.LANCZOS)
    out = Image.new("RGBA", (FACE_H, FACE_H), (0, 0, 0, 0))
    out.paste(face, (0, 0), face)
    return out


def import_hero():
    out = os.path.join(ART, "characters", "hero")
    os.makedirs(out, exist_ok=True)
    n = 0
    for anim in HERO_ANIMS:
        for d in HERO_DIRS:
            shutil.copyfile(os.path.join(HERO_SRC, f"{anim}_{d}.png"), os.path.join(out, f"{anim}_{d}.png"))
            n += 1
    print(f"[hero] {n} 条帧条 -> {os.path.relpath(out, PROJECT)}")


def import_cast():
    p_out = os.path.join(ART, "characters", "portraits")
    s_out = os.path.join(ART, "characters", "sprites")
    f_out = os.path.join(ART, "characters", "faces")
    for d in (p_out, s_out, f_out):
        os.makedirs(d, exist_ok=True)
    for name, (code, scale, _) in CASTING.items():
        src = find_portrait(code)
        im = Image.open(src).convert("RGBA")
        b = alpha_bbox(im)
        body = im.crop(b)
        # 立绘去掉四周透明边, 并统一身高 (战斗面板里脚底才能对齐站位, 个子高矮由 scale 决定)
        target_p = int(round(PORTRAIT_H * scale))
        body.resize((int(round(body.width * target_p / body.height)), target_p), Image.LANCZOS).save(
            os.path.join(p_out, f"{name}.png"))
        target_h = int(round(SPRITE_H * scale))
        w = int(round(body.width * target_h / body.height))
        body.resize((w, target_h), Image.LANCZOS).save(os.path.join(s_out, f"{name}.png"))
        head_crop(im).save(os.path.join(f_out, f"{name}.png"))
    print(f"[cast] {len(CASTING)} 个角色 -> portraits / sprites / faces")


BAR_SIZES = [(96, 16), (64, 10), (624, 10)]   # 队伍栏 / 战斗 / 回合倒计时


def make_bars(ui_out):
    """把 48x8 的血条框和 46x4 的填充条按九宫格拉成几种固定尺寸,
    这样 TextureProgressBar 不用九宫格也能精确裁切填充条。"""
    bars = os.path.join(ui_out, "bars")
    frame = Image.open(os.path.join(bars, "bar_frame.png")).convert("RGBA")
    fills = {k: Image.open(os.path.join(bars, f"bar_fill_{k}.png")).convert("RGBA")
             for k in ("hp", "mp", "exp")}
    for w, h in BAR_SIZES:
        m = 3
        fw = Image.new("RGBA", (w, h))
        for (sx, sy, sw, sh, dx, dy, dw, dh) in [
            (0, 0, m, m, 0, 0, m, m), (frame.width - m, 0, m, m, w - m, 0, m, m),
            (0, frame.height - m, m, m, 0, h - m, m, m), (frame.width - m, frame.height - m, m, m, w - m, h - m, m, m),
            (m, 0, frame.width - 2 * m, m, m, 0, w - 2 * m, m),
            (m, frame.height - m, frame.width - 2 * m, m, m, h - m, w - 2 * m, m),
            (0, m, m, frame.height - 2 * m, 0, m, m, h - 2 * m),
            (frame.width - m, m, m, frame.height - 2 * m, w - m, m, m, h - 2 * m),
            (m, m, frame.width - 2 * m, frame.height - 2 * m, m, m, w - 2 * m, h - 2 * m),
        ]:
            fw.paste(frame.crop((sx, sy, sx + sw, sy + sh)).resize((dw, dh), Image.NEAREST), (dx, dy))
        fw.save(os.path.join(bars, f"frame_{w}x{h}.png"))
        ix, iy = max(1, round(w / 48)), max(2, round(h / 4))
        for k, f in fills.items():
            f.resize((w - 2 * ix, h - 2 * iy), Image.NEAREST).save(os.path.join(bars, f"fill_{k}_{w}x{h}.png"))


def fix_slider(ui_out):
    """素材包自带的滑杆轨道只有 6px 高且上下边距吃满, 九宫格中间为 0 画不出来。
    这里按同样的配色重新拼一条 8px 高的轨道和 6px 高的填充。"""
    sl = os.path.join(ui_out, "slider")
    brown, groove, lite = (102, 52, 36, 255), (25, 25, 36, 255), (48, 48, 62, 255)
    tr = Image.new("RGBA", (48, 8), (0, 0, 0, 0))
    px = tr.load()
    for x in range(48):
        for y in (1, 6):
            px[x, y] = brown
    for y in range(2, 6):
        px[0, y] = brown
        px[47, y] = brown
        for x in range(1, 47):
            px[x, y] = lite if y == 2 else groove
    tr.save(os.path.join(sl, "slider_track.png"))
    gold, hi, lo = (209, 160, 63, 255), (240, 204, 110, 255), (160, 112, 36, 255)
    fl = Image.new("RGBA", (46, 6), gold)
    px = fl.load()
    for x in range(46):
        px[x, 0] = hi
        px[x, 5] = lo
    fl.save(os.path.join(sl, "slider_fill.png"))


def import_ui():
    ui_out = os.path.join(ART, "ui")
    n = 0
    for root, _, files in os.walk(UI_SRC):
        rel = os.path.relpath(root, UI_SRC)
        dst = os.path.join(ui_out, rel)
        os.makedirs(dst, exist_ok=True)
        for fn in files:
            if fn.lower().endswith(".png"):
                shutil.copyfile(os.path.join(root, fn), os.path.join(dst, fn))
                n += 1
    make_bars(ui_out)
    fix_slider(ui_out)
    # 鼠标指针 2 倍图 (640x360 视口在 1280x720 窗口里是 2 倍显示)
    cur = os.path.join(ui_out, "cursor")
    for src, dst in (("cursor_brush.png", "cursor_2x.png"), ("cursor_brush_click.png", "cursor_click_2x.png")):
        im = Image.open(os.path.join(cur, src))
        im.resize((im.width * 2, im.height * 2), Image.NEAREST).save(os.path.join(cur, dst))
    print(f"[ui] {n} 张 -> {os.path.relpath(ui_out, PROJECT)}")


def import_backgrounds():
    """旧版生成的水墨背景, 从 bg/ 挪到 backgrounds/ (幂等)"""
    old = os.path.join(ART, "bg")
    new = os.path.join(ART, "backgrounds")
    os.makedirs(new, exist_ok=True)
    if os.path.isdir(old):
        for fn in os.listdir(old):
            shutil.move(os.path.join(old, fn), os.path.join(new, fn))
        os.rmdir(old)
    print(f"[bg] -> {os.path.relpath(new, PROJECT)}: {sorted(os.listdir(new))}")


def cleanup_legacy():
    """旧版程序生成的角色表与零散 UI 图, 已被新素材取代"""
    old_chars = os.path.join(ART, "chars")
    if os.path.isdir(old_chars):
        shutil.rmtree(old_chars)
        print("[clean] 删除 assets/art/chars (旧版角色表)")
    misc = os.path.join(ART, "ui", "misc")
    os.makedirs(misc, exist_ok=True)
    for fn in ("coin.png", "sword.png", "icon.png", "vignette.png"):
        src = os.path.join(ART, "ui", fn)
        if os.path.exists(src):
            shutil.move(src, os.path.join(misc, fn))
    pycache = os.path.join(HERE, "__pycache__")
    if os.path.isdir(pycache):
        shutil.rmtree(pycache)


if __name__ == "__main__":
    import_hero()
    import_cast()
    import_ui()
    import_backgrounds()
    cleanup_legacy()
    print("[done]")
