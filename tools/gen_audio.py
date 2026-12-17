#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""《初入江湖》音频资源生成器：全部用 numpy 合成（拨弦配乐、环境声、音效）。
用法: python3 tools/gen_audio.py
"""
import math
import os

import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "audio")
SR = 22050

# D 宫五声音阶 (D E F# A B)
NOTE = {
    "3,": 185.00, "5,": 220.00, "6,": 246.94,
    "1": 293.66, "2": 329.63, "3": 369.99, "5": 440.00, "6": 493.88,
    "1'": 587.33, "2'": 659.26, "3'": 739.99, "5'": 880.00, "6'": 987.77,
    "1''": 1174.66,
}


def write_wav(name, x, peak=0.85):
    x = np.asarray(x, dtype=np.float64)
    m = np.max(np.abs(x)) or 1.0
    x = x / m * peak
    data = (x * 32767).astype("<i2")
    import wave
    path = os.path.join(OUT, name)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    print("  %-18s %5.1fs" % (name, len(x) / SR))


def lowpass(x, k=6):
    for _ in range(k):
        x = 0.5 * (x + np.roll(x, 1))
    return x


def pluck(freq, dur, decay=0.9965, bright=0.6, seed=0):
    """Karplus-Strong 拨弦（古筝/琵琶感）"""
    n = int(SR / freq)
    rng = np.random.default_rng(seed + int(freq))
    buf = rng.uniform(-1, 1, n)
    for _ in range(int((1 - bright) * 5)):
        buf = 0.5 * (buf + np.roll(buf, 1))
    buf -= buf.mean()
    total = int(dur * SR)
    out = np.zeros(total)
    pos = 0
    while pos < total:
        m = min(n, total - pos)
        out[pos:pos + m] = buf[:m]
        buf = decay * 0.5 * (buf + np.roll(buf, 1))
        pos += m
    t = np.arange(total) / SR
    env = np.minimum(1, t / 0.002) * np.clip((dur - t) / 0.03, 0, 1)
    return out * env


def flute(freq, dur, vib=5.2, seed=0):
    """箫/笛感的长音"""
    total = int(dur * SR)
    t = np.arange(total) / SR
    v = 1 + 0.007 * np.sin(2 * np.pi * vib * t) * np.clip((t - 0.2) / 0.4, 0, 1)
    ph = 2 * np.pi * np.cumsum(freq * v) / SR
    x = np.sin(ph) + 0.30 * np.sin(2 * ph) + 0.10 * np.sin(3 * ph)
    env = np.minimum(1, t / 0.09) * np.minimum(1, (dur - t) / 0.14)
    rng = np.random.default_rng(seed + int(freq))
    breath = lowpass(rng.normal(0, 1, total), 3) * 0.25
    return (x * 0.7 + breath) * env


def drum(dur=0.6):
    total = int(dur * SR)
    t = np.arange(total) / SR
    f = 70 + 60 * np.exp(-t * 22)
    x = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 7)
    rng = np.random.default_rng(7)
    x += lowpass(rng.normal(0, 1, total), 4) * np.exp(-t * 40) * 0.5
    return x


def bell(freq, dur, seed=0):
    """铃/磬感：几个不成整数倍的分音各自衰减"""
    total = int(dur * SR)
    t = np.arange(total) / SR
    x = np.zeros(total)
    for ratio, amp, dec in [(1.0, 1.0, 2.2), (2.76, 0.45, 3.6), (5.4, 0.22, 6.0), (8.9, 0.10, 9.0)]:
        x += amp * np.sin(2 * np.pi * freq * ratio * t + ratio) * np.exp(-t * dec)
    env = np.minimum(1, t / 0.003) * np.clip((dur - t) / 0.05, 0, 1)
    return x * env


def tick(dur=0.09, seed=0):
    """金属敲击：高频不成谐波的分音 + 一点噪声"""
    total = int(dur * SR)
    t = np.arange(total) / SR
    rng = np.random.default_rng(seed + 11)
    x = np.zeros(total)
    for f, amp, dec in [(2110.0, 1.0, 55.0), (3170.0, 0.7, 70.0), (4730.0, 0.5, 90.0), (6350.0, 0.3, 120.0)]:
        x += amp * np.sin(2 * np.pi * f * t) * np.exp(-t * dec)
    x += rng.normal(0, 1, total) * np.exp(-t * 260) * 0.6
    return x


def reverb(x, tail=1.2, mix=0.28, seed=5):
    rng = np.random.default_rng(seed)
    n = int(tail * SR)
    t = np.arange(n) / SR
    ir = rng.normal(0, 1, n) * np.exp(-t / (tail * 0.28))
    ir[: int(0.012 * SR)] = 0
    ir = lowpass(ir, 3)
    ir /= np.sqrt(np.sum(ir ** 2))
    size = 1 << int(math.ceil(math.log2(len(x) + n)))
    y = np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(ir, size), size)[: len(x) + n]
    wet = y[len(x):]
    return np.concatenate([y[: len(x)] * (1 - mix) + x * mix, wet])


def loopify(x, loop_len):
    """把混响尾巴折回开头, 保证无缝循环"""
    out = x[:loop_len].copy()
    tail = x[loop_len:]
    out[: len(tail)] += tail
    return out


def place(buf, x, at, gain=1.0):
    i = int(at * SR)
    if i >= len(buf):
        return
    m = min(len(x), len(buf) - i)
    buf[i:i + m] += x[:m] * gain


def render(notes, beat, loop_beats, accompaniment=None, lead="pluck", gain=1.0, seed=1):
    """notes: [(音名或None, 拍数)], 返回可无缝循环的整段"""
    total = int(loop_beats * beat * SR)
    buf = np.zeros(total)
    t = 0.0
    for i, (name, beats) in enumerate(notes):
        if name:
            if lead == "flute":
                x = flute(NOTE[name], beats * beat * 0.98, seed=seed + i)
            elif lead == "bell":
                x = bell(NOTE[name], min(4.0, beats * beat + 2.2))
                x = np.concatenate([x, np.zeros(max(0, int(beats * beat * SR) - len(x)))])
            else:
                x = pluck(NOTE[name], min(3.2, beats * beat + 1.6), seed=seed + i)
                x = np.concatenate([x, np.zeros(max(0, int(beats * beat * SR) - len(x)))])
            place(buf, x, t, gain)
        t += beats * beat
    if accompaniment:
        for (bar_start, pat, g) in accompaniment:
            for k, name in enumerate(pat):
                if name:
                    place(buf, pluck(NOTE[name], 2.4, decay=0.995, bright=0.35, seed=seed + 100 + k),
                          (bar_start + k * 0.5) * beat, g)
    y = reverb(buf, tail=1.4)
    return loopify(y, total)


def bgm_menu():
    beat = 60.0 / 66
    mel = [
        ("5", 2), ("6", 1), ("1'", 1),
        ("2'", 3), ("1'", 1), ("6", .5), ("5", .5),
        ("3", 2), ("5", 1), ("6", 1),
        ("5", 4),
        ("1'", 2), ("2'", 1), ("3'", 1),
        ("5'", 3), ("3'", 1), ("2'", .5), ("1'", .5),
        ("6", 2), ("1'", 1), ("2'", 1),
        ("1", 4),
    ]
    acc = []
    roots = [["1", "5,", "1", "3"], ["6,", "3", "6,", "3"], ["3,", "5,", "3,", "5,"], ["5,", "2", "5,", "1"]]
    for b in range(8):
        acc.append((b * 4, roots[b % 4], 0.42))
    y = render(mel, beat, 32, acc, lead="pluck", gain=1.0, seed=11)
    d = drum()
    for b in (0, 16):
        place(y, d, b * beat, 0.30)
    for b in range(0, 32, 4):
        place(y, drum(0.3), b * beat, 0.08)
    return y


def bgm_village():
    beat = 60.0 / 92
    mel = [
        ("3", 1), ("5", 1), ("6", 1), ("5", 1),
        ("1'", 2), ("6", 1), ("5", 1),
        ("3", 1), ("5", 1), ("6", 1), ("1'", 1),
        ("2'", 2), ("1'", 1), ("6", 1),
        ("5", 1), ("6", 1), ("1'", 1), ("2'", 1),
        ("3'", 2), ("2'", 1), ("1'", 1),
        ("6", 1), ("5", 1), ("3", 1), ("2", 1),
        ("1", 2), ("5,", 1), ("1", 1),
    ]
    chords = [["1", "3", "5", "3", "1", "3", "5", "3"],
              ["6,", "1", "3", "1", "6,", "1", "3", "1"],
              ["3,", "5,", "1", "5,", "3,", "5,", "1", "5,"],
              ["5,", "1", "2", "1", "5,", "1", "2", "1"]]
    acc = [(b * 4, chords[b % 4], 0.36) for b in range(8)]
    y = render(mel, beat, 32, acc, lead="flute", gain=0.85, seed=23)
    return y


def bgm_wild():
    """荒野：箫 + 拨弦, 56 拍循环 (约 44 秒)"""
    beat = 60.0 / 76
    mel = [
        ("5,", 2), ("6,", 1), ("1", 1),
        ("2", 2), ("1", 1), ("6,", 1),
        ("5,", 2), ("3,", 1), ("5,", 1),
        ("6,", 4),
        ("1", 2), ("2", 1), ("3", 1),
        ("5", 3), ("3", 1),
        ("2", 2), ("1", 1), ("6,", 1),
        ("1", 4),
        ("3", 2), ("5", 1), ("6", 1),
        ("1'", 2), ("6", 1), ("5", 1),
        ("3", 2), ("2", 1), ("1", 1),
        ("2", 4),
        ("5,", 1), ("6,", 1), ("1", 2),
        ("2", 1), ("3", 1), ("5", 2),
        ("6", 2), ("5", 1), ("3", 1),
        ("1", 4),
    ]
    roots = [["1", "5,", "1", "3"], ["6,", "3", "6,", "3"], ["3,", "5,", "3,", "5,"], ["5,", "2", "5,", "1"]]
    acc = [(b * 4, roots[b % 4], 0.34) for b in range(14)]
    return render(mel, beat, 56, acc, lead="flute", gain=0.8, seed=37)


def bgm_battle():
    """战斗：急促拨弦 + 鼓点, 48 拍循环 (约 21 秒)"""
    beat = 60.0 / 138
    mel = [
        ("6,", 1), ("6,", .5), ("1", .5), ("2", 1), ("1", 1),
        ("6,", 1), ("1", .5), ("2", .5), ("3", 2),
        ("3", 1), ("3", .5), ("5", .5), ("6", 1), ("5", 1),
        ("3", 1), ("2", .5), ("1", .5), ("6,", 2),
        ("5,", 1), ("6,", .5), ("1", .5), ("2", 1), ("3", 1),
        ("5", 1), ("6", .5), ("5", .5), ("3", 2),
        ("2", 1), ("3", .5), ("5", .5), ("6", 1), ("1'", 1),
        ("2'", 1), ("1'", .5), ("6", .5), ("5", 2),
        ("6", 1), ("6", .5), ("1'", .5), ("2'", 1), ("1'", 1),
        ("6", 1), ("1'", .5), ("2'", .5), ("3'", 2),
        ("5", 1), ("3", .5), ("2", .5), ("1", 1), ("2", 1),
        ("6,", 4),
    ]
    roots = [["6,", "6,", "3", "6,"], ["3,", "3,", "5,", "3,"], ["5,", "5,", "2", "5,"], ["6,", "6,", "1", "6,"]]
    acc = [(b * 4, roots[b % 4], 0.40) for b in range(12)]
    y = render(mel, beat, 48, acc, lead="pluck", gain=0.95, seed=53)
    for b in range(48):
        place(y, drum(0.3), b * beat, 0.16 if b % 4 else 0.34)
    return y


def bgm_town():
    """邯郸城：热闹的集市，拨弦快板 + 轻鼓，48 拍循环"""
    beat = 60.0 / 104
    mel = [
        ("1'", 1), ("2'", 1), ("3'", 2), ("2'", 1), ("1'", 1), ("6", 2),
        ("5", 1), ("6", 1), ("1'", 2), ("6", 1), ("5", 1), ("3", 2),
        ("2", 1), ("3", 1), ("5", 2), ("6", 1), ("1'", 1), ("2'", 2),
        ("1'", 1), ("6", 1), ("5", 2), ("6", 4),
        ("3'", 1), ("5'", 1), ("3'", 2), ("2'", 1), ("1'", 1), ("6", 2),
        ("1'", 1), ("2'", 1), ("3'", 2), ("5'", 2), ("3'", 2),
        ("2'", 1), ("1'", 1), ("6", 2), ("5", 1), ("6", 1), ("1'", 2),
        ("2'", 1), ("3'", 1), ("2'", 2), ("1'", 4),
    ]
    chords = [["1", "3", "5", "3", "1", "3", "5", "3"],
              ["6,", "1", "3", "1", "6,", "1", "3", "1"],
              ["3,", "5,", "1", "5,", "3,", "5,", "1", "5,"],
              ["5,", "1", "2", "1", "5,", "1", "2", "1"]]
    acc = [(b * 4, chords[b % 4], 0.34) for b in range(12)]
    y = render(mel, beat, 48, acc, lead="pluck", gain=0.9, seed=61)
    for b in range(48):
        place(y, drum(0.3), b * beat, 0.07 if b % 2 else 0.13)
    return y


def bgm_fort():
    """黑风寨：低音区拨弦 + 密鼓，48 拍循环"""
    beat = 60.0 / 112
    mel = [
        ("5,", 2), ("5,", 1), ("6,", 1), ("1", 2), ("6,", 2),
        ("5,", 2), ("3,", 1), ("5,", 1), ("6,", 4),
        ("1", 2), ("2", 1), ("1", 1), ("6,", 2), ("5,", 2),
        ("6,", 4), ("5,", 4),
        ("1", 1), ("1", 1), ("2", 1), ("3", 1), ("5", 2), ("3", 2),
        ("2", 1), ("3", 1), ("2", 1), ("1", 1), ("6,", 4),
        ("5,", 1), ("6,", 1), ("1", 1), ("2", 1), ("3", 2), ("2", 2),
        ("1", 2), ("6,", 2), ("5,", 4),
    ]
    roots = [["5,", "5,", "3,", "5,"], ["6,", "6,", "1", "6,"], ["3,", "3,", "5,", "3,"], ["5,", "5,", "2", "5,"]]
    acc = [(b * 4, roots[b % 4], 0.40) for b in range(12)]
    y = render(mel, beat, 48, acc, lead="pluck", gain=0.95, seed=67)
    for b in range(48):
        place(y, drum(0.35), b * beat, 0.20 if b % 4 else 0.38)
        place(y, drum(0.2), (b + 0.5) * beat, 0.08)
    return y


def bgm_swamp():
    """云梦泽：慢板箫声 + 稀疏低音，32 拍循环"""
    beat = 60.0 / 60
    mel = [
        ("5,", 4), ("6,", 2), ("1", 2),
        ("2", 3), ("1", 1), ("6,", 4),
        ("3,", 4), ("5,", 2), ("3,", 2),
        ("5,", 4), ("6,", 4),
        ("1", 3), ("2", 1), ("3", 2), ("2", 2),
        ("1", 4), ("6,", 4),
        ("5,", 2), ("3,", 2), ("5,", 4),
    ]
    low = [["5,", None, None, None, "3,", None, None, None],
           ["6,", None, None, None, "3,", None, None, None],
           ["3,", None, None, None, "5,", None, None, None],
           ["5,", None, None, None, "6,", None, None, None]]
    acc = [(b * 4, low[b % 4], 0.42) for b in range(8)]
    y = render(mel, beat, 32, acc, lead="flute", gain=0.8, seed=71)
    # 远处的水滴声
    for at, nm in [(3.5, "1''"), (11.2, "6'"), (19.6, "1''"), (26.3, "5'")]:
        place(y, bell(NOTE[nm], 1.2), at * beat, 0.10)
    return y


def bgm_snow():
    """太虚雪峰：稀疏的铃音，32 拍循环"""
    beat = 60.0 / 66
    mel = [
        ("1'", 2), ("6", 2), ("5", 2), ("3", 2),
        ("2", 4), ("1", 4),
        ("3", 2), ("5", 2), ("6", 2), ("1'", 2),
        ("2'", 4), ("1'", 4),
        ("5'", 2), ("3'", 2), ("2'", 2), ("1'", 2),
        ("6", 4), ("5", 4),
        ("3", 2), ("2", 2), ("1", 2), ("6,", 2),
        ("5,", 4), ("1", 4),
    ]
    low = [["1", None, None, None, "5,", None, None, None],
           ["6,", None, None, None, "3,", None, None, None],
           ["3,", None, None, None, "5,", None, None, None],
           ["5,", None, None, None, "1", None, None, None]]
    acc = [(b * 4, low[b % 4], 0.30) for b in range(8)]
    return render(mel, beat, 32, acc, lead="bell", gain=0.7, seed=79)


def bgm_mech():
    """机关城：拨弦固定音型 + 金属敲击，64 拍循环"""
    beat = 60.0 / 120
    mel = [
        ("6,", 1), ("6,", 1), ("1", 1), ("6,", 1), ("3", 1), ("6,", 1), ("1", 1), ("6,", 1),
        ("5,", 1), ("5,", 1), ("2", 1), ("5,", 1), ("3", 1), ("5,", 1), ("2", 1), ("5,", 1),
        ("6,", 1), ("6,", 1), ("1", 1), ("6,", 1), ("3", 1), ("5", 1), ("6", 1), ("1'", 1),
        ("2'", 2), ("1'", 2), ("6", 2), ("5", 2),
        ("6,", 1), ("6,", 1), ("1", 1), ("6,", 1), ("3", 1), ("6,", 1), ("1", 1), ("6,", 1),
        ("5,", 1), ("5,", 1), ("2", 1), ("5,", 1), ("3", 1), ("5,", 1), ("2", 1), ("5,", 1),
        ("1", 1), ("2", 1), ("3", 1), ("5", 1), ("6", 1), ("1'", 1), ("2'", 1), ("3'", 1),
        ("5'", 4), ("3'", 2), ("2'", 2),
    ]
    roots = [["6,", "3", "6,", "1"], ["5,", "2", "5,", "3"], ["6,", "3", "6,", "1"], ["5,", "3", "2", "5,"]]
    acc = [(b * 4, roots[b % 4], 0.36) for b in range(16)]
    y = render(mel, beat, 64, acc, lead="pluck", gain=0.85, seed=83)
    for b in range(64):
        place(y, tick(0.09, seed=b), b * beat, 0.10 if b % 2 else 0.16)
        place(y, tick(0.05, seed=b + 200), (b + 0.5) * beat, 0.05)
        if b % 2 == 0:
            place(y, drum(0.3), b * beat, 0.16)
    return y


def ambience():
    """山间环境声：微风 + 稀疏鸟鸣, 12 秒循环"""
    total = int(12 * SR)
    rng = np.random.default_rng(31)
    wind = lowpass(rng.normal(0, 1, total), 40)
    t = np.arange(total) / SR
    wind *= 0.5 + 0.3 * np.sin(2 * np.pi * t / 6.0) + 0.2 * np.sin(2 * np.pi * t / 4.0 + 1.0)
    # 风声首尾衔接
    fade = int(1.0 * SR)
    w = np.concatenate([wind[-fade:], wind, wind[:fade]])
    k = np.linspace(0, 1, fade)
    w[fade:2 * fade] = w[fade:2 * fade] * k + w[:fade] * (1 - k)
    wind = w[fade:fade + total]
    buf = wind * 0.6
    for start, base, n in [(0.8, 2900, 3), (3.1, 3500, 2), (5.6, 2600, 4), (7.4, 3900, 2), (9.8, 3100, 3)]:
        for j in range(n):
            d = 0.07 + 0.02 * rng.random()
            tt = np.arange(int(d * SR)) / SR
            f = base * (1 + 0.35 * np.sin(2 * np.pi * tt / d * 0.5) + 0.08 * j)
            chirp = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.sin(np.pi * tt / d) ** 2
            place(buf, chirp, start + j * 0.16, 0.16)
    return buf


def sfx():
    out = {}
    rng = np.random.default_rng(41)
    # 脚步
    for i in range(3):
        n = int(0.09 * SR)
        t = np.arange(n) / SR
        x = lowpass(rng.normal(0, 1, n), 14) * np.exp(-t * 45)
        x += np.sin(2 * np.pi * (90 + 12 * i) * t) * np.exp(-t * 60) * 0.5
        out["step_%d" % i] = x
    # 界面
    t = np.arange(int(0.05 * SR)) / SR
    out["ui_move"] = np.sin(2 * np.pi * 880 * t) * np.exp(-t * 70) * 0.6
    t = np.arange(int(0.12 * SR)) / SR
    out["ui_click"] = (np.sin(2 * np.pi * (1250 - 3500 * t) * t) * np.exp(-t * 55)
                       + lowpass(rng.normal(0, 1, len(t)), 2) * np.exp(-t * 200) * 0.4)
    t = np.arange(int(0.3 * SR)) / SR
    out["ui_start"] = pluck(NOTE["5"], 0.3, seed=3) * 0.8 + np.pad(pluck(NOTE["1'"], 0.3, seed=4), (int(0.06 * SR), 0))[: len(t)] * 0.8
    # 挥剑
    n = int(0.22 * SR)
    t = np.arange(n) / SR
    noise = rng.normal(0, 1, n)
    k = np.exp(-((t - 0.09) / 0.05) ** 2)
    hp = noise - lowpass(noise, 8)   # 去掉低频, 留下"呼"的风声
    out["swing"] = hp * k
    # 击中木人桩
    t = np.arange(int(0.25 * SR)) / SR
    hit = np.sin(2 * np.pi * (140 - 200 * t) * t) * np.exp(-t * 22)
    hit += lowpass(rng.normal(0, 1, len(t)), 3) * np.exp(-t * 60) * 0.8
    hit += np.sin(2 * np.pi * 620 * t) * np.exp(-t * 45) * 0.25
    out["hit"] = hit
    # 拾取铜钱
    t1 = np.arange(int(0.07 * SR)) / SR
    t2 = np.arange(int(0.3 * SR)) / SR
    c1 = np.sin(2 * np.pi * 1318.5 * t1) * np.exp(-t1 * 20)
    c2 = (np.sin(2 * np.pi * 1760 * t2) + 0.3 * np.sin(2 * np.pi * 3520 * t2)) * np.exp(-t2 * 14)
    out["coin"] = np.concatenate([c1, c2])
    # 任务完成
    q = np.zeros(int(2.4 * SR))
    for i, nm in enumerate(["1'", "3'", "5'", "1''", "5'"]):
        place(q, pluck(NOTE[nm], 2.0, seed=60 + i), i * 0.13, 0.9)
    out["quest"] = reverb(q, tail=0.8, mix=0.2)
    # 对话提示音
    t = np.arange(int(0.045 * SR)) / SR
    out["talk"] = np.sin(2 * np.pi * 560 * t) * np.sin(np.pi * t / 0.045) * 0.5
    # 遭遇敌人: 一记鼓 + 三个上行的拨弦
    e = np.zeros(int(0.9 * SR))
    place(e, drum(0.6), 0.0, 0.9)
    for i, nm in enumerate(["5,", "6,", "1"]):
        place(e, pluck(NOTE[nm], 0.5, seed=70 + i), 0.06 + i * 0.07, 0.7)
    out["encounter"] = reverb(e, tail=0.5, mix=0.15)
    # 胜利: 上行琶音 + 收尾和弦
    v = np.zeros(int(2.2 * SR))
    for i, nm in enumerate(["1'", "3'", "5'", "1''"]):
        place(v, pluck(NOTE[nm], 1.6, seed=80 + i), i * 0.11, 0.85)
    for i, nm in enumerate(["1", "5", "1'"]):
        place(v, pluck(NOTE[nm], 1.8, decay=0.997, seed=90 + i), 0.5, 0.55)
    out["victory"] = reverb(v, tail=0.9, mix=0.22)
    # 失败: 缓慢下行
    f = np.zeros(int(2.6 * SR))
    for i, nm in enumerate(["5", "3", "2", "1"]):
        place(f, flute(NOTE[nm], 0.6, seed=100 + i), i * 0.42, 0.7)
    out["defeat"] = reverb(f, tail=0.9, mix=0.25)
    # 购物: 两声铜钱
    b = np.concatenate([out["coin"], np.zeros(int(0.05 * SR)), out["coin"]])
    out["buy"] = b
    return out


def main():
    write_wav("bgm_menu.wav", bgm_menu(), 0.8)
    write_wav("bgm_village.wav", bgm_village(), 0.75)
    write_wav("bgm_wild.wav", bgm_wild(), 0.75)
    write_wav("bgm_battle.wav", bgm_battle(), 0.8)
    write_wav("bgm_town.wav", bgm_town(), 0.75)
    write_wav("bgm_fort.wav", bgm_fort(), 0.8)
    write_wav("bgm_swamp.wav", bgm_swamp(), 0.7)
    write_wav("bgm_snow.wav", bgm_snow(), 0.7)
    write_wav("bgm_mech.wav", bgm_mech(), 0.75)
    write_wav("amb_birds.wav", ambience(), 0.5)
    for k, v in sfx().items():
        write_wav("sfx_%s.wav" % k, v, 0.8)
    print("audio generated ->", OUT)


if __name__ == "__main__":
    main()
