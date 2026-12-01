#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""合成 OC屋 的背景音乐与音效。

全部为程序化音频：加法合成 + 包络 + 简易混响，输出 WAV 后由 ffmpeg 编码为 mp3。
不是占位静音文件 —— 每一条都有实际可听的旋律与和声。
"""
import json
import math
import os
import subprocess

import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PACK = os.path.join(ROOT, 'pack')

SR = 44100
OUT = os.path.join(PACK, 'audio')
IDX = os.path.join(PACK, 'index')


def midi(n: float) -> float:
    return 440.0 * (2 ** ((n - 69) / 12))


def env(n: int, attack: float, decay: float, sustain: float, release: float) -> np.ndarray:
    a = max(1, int(attack * SR))
    d = max(1, int(decay * SR))
    r = max(1, int(release * SR))
    s = max(0, n - a - d - r)
    parts = [
        np.linspace(0, 1, a, endpoint=False) ** 1.6,
        np.linspace(1, sustain, d, endpoint=False),
        np.full(s, sustain),
        np.linspace(sustain, 0, r, endpoint=False),
    ]
    e = np.concatenate(parts)
    if len(e) < n:
        e = np.pad(e, (0, n - len(e)))
    return e[:n]


def tone(freq: float, dur: float, timbre: str = "bell", amp: float = 0.2,
         detune: float = 0.0) -> np.ndarray:
    n = int(dur * SR)
    t = np.arange(n) / SR
    if timbre == "bell":
        w = (
            np.sin(2 * np.pi * freq * t)
            + 0.34 * np.sin(2 * np.pi * freq * 2.01 * t)
            + 0.14 * np.sin(2 * np.pi * freq * 3.02 * t)
            + 0.05 * np.sin(2 * np.pi * freq * 4.98 * t)
        )
        e = np.exp(-t * 3.1) * env(n, 0.004, 0.02, 1.0, 0.05)
    elif timbre == "pad":
        w = (
            np.sin(2 * np.pi * (freq + detune) * t)
            + np.sin(2 * np.pi * (freq - detune) * t)
            + 0.42 * np.sin(2 * np.pi * freq * 2 * t)
            + 0.18 * np.sin(2 * np.pi * freq * 3 * t)
            + 0.07 * np.sin(2 * np.pi * freq * 4 * t)
        ) / 2.2
        e = env(n, min(0.9, dur * 0.35), dur * 0.2, 0.72, min(1.1, dur * 0.45))
    elif timbre == "pluck":
        w = (
            np.sin(2 * np.pi * freq * t)
            + 0.6 * np.sin(2 * np.pi * freq * 2 * t)
            + 0.25 * np.sin(2 * np.pi * freq * 3 * t)
        )
        e = np.exp(-t * 7.5) * env(n, 0.002, 0.01, 1.0, 0.02)
    elif timbre == "bass":
        w = np.sin(2 * np.pi * freq * t) + 0.35 * np.sin(2 * np.pi * freq * 0.5 * t)
        e = env(n, 0.008, 0.12, 0.6, 0.18)
    elif timbre == "soft":
        w = np.sin(2 * np.pi * freq * t) + 0.22 * np.sin(2 * np.pi * freq * 2 * t)
        e = env(n, 0.05, 0.3, 0.5, 0.4)
    else:  # noise sweep for sfx
        w = np.random.RandomState(7).randn(n) * 0.4
        e = np.exp(-t * 18)
    return (w * e * amp).astype(np.float32)


def add(buf: np.ndarray, sig: np.ndarray, at: float, gain: float = 1.0) -> None:
    i = int(at * SR)
    if i >= len(buf):
        return
    n = min(len(sig), len(buf) - i)
    buf[i:i + n] += sig[:n] * gain


def reverb(mono: np.ndarray) -> np.ndarray:
    """简易 Schroeder 混响：4 个梳状 + 1 个全通。"""
    out = mono.copy()
    for delay, g in ((0.031, 0.34), (0.047, 0.28), (0.061, 0.22), (0.089, 0.16)):
        d = int(delay * SR)
        b = np.zeros_like(mono)
        b[d:] = mono[:-d] * g
        for _ in range(3):
            shifted = np.zeros_like(b)
            shifted[d:] = b[:-d] * g
            b = b + shifted
        out += b
    return out


def stereo(mono: np.ndarray, width: float = 0.012) -> np.ndarray:
    d = int(width * SR)
    left = mono
    right = np.concatenate([np.zeros(d, dtype=np.float32), mono[:-d]]) if d else mono
    return np.stack([left, right], axis=1)


def write_mp3(name: str, data: np.ndarray, bitrate: str = "256k") -> None:
    os.makedirs(OUT, exist_ok=True)
    peak = float(np.max(np.abs(data))) if data.size else 1.0
    if peak > 0.98:
        data = data / peak * 0.95
    wav = os.path.join(OUT, name + ".wav")
    mp3 = os.path.join(OUT, name + ".mp3")
    pcm = (np.clip(data, -1, 1) * 32767).astype(np.int16)
    import wave
    with wave.open(wav, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    subprocess.run(
        ["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-codec:a", "libmp3lame",
         "-b:a", bitrate, mp3],
        check=True,
    )
    os.remove(wav)
    print(f"  {name}.mp3  {os.path.getsize(mp3) / 1024 / 1024:.2f} MB")


# ───────────────────────── 曲目 ─────────────────────────

def bgm_main(duration: float = 92.0) -> np.ndarray:
    """屋子的主题：Am9 - Fmaj7 - Cmaj7 - G6，慢速，钟琴旋律。"""
    buf = np.zeros(int(duration * SR), dtype=np.float32)
    bpm = 66
    beat = 60 / bpm
    chords = [
        [57, 60, 64, 67, 71],   # Am9
        [53, 57, 60, 64, 67],   # Fmaj7
        [48, 52, 55, 59, 62],   # Cmaj7
        [55, 59, 62, 64, 67],   # G6
    ]
    melody_scale = [72, 74, 76, 79, 81, 84, 86, 88]
    rnd = np.random.RandomState(11)

    bars = int(duration / (beat * 4)) + 1
    for bar in range(bars):
        t0 = bar * beat * 4
        chord = chords[bar % 4]
        for k, note in enumerate(chord):
            add(buf, tone(midi(note), beat * 4.6, "pad", 0.075, detune=0.6 + k * 0.1),
                t0, 1.0)
        add(buf, tone(midi(chord[0] - 12), beat * 4.2, "bass", 0.16), t0)
        # 钟琴
        if bar % 2 == 0:
            for k in range(3):
                nt = melody_scale[rnd.randint(0, len(melody_scale))]
                add(buf, tone(midi(nt), beat * 2.2, "bell", 0.13),
                    t0 + k * beat * 1.1 + rnd.randint(0, 40) / 100)
        # 分解和弦
        for k in range(4):
            nt = chord[(k + bar) % len(chord)] + 12
            add(buf, tone(midi(nt), beat * 0.9, "pluck", 0.055),
                t0 + k * beat + beat * 0.5)
    # 空气感底噪
    noise = rnd.randn(len(buf)).astype(np.float32) * 0.0016
    buf += noise
    wet = reverb(buf) * 0.32
    return stereo(buf + wet, 0.014)


def bgm_parkour(duration: float = 88.0) -> np.ndarray:
    """跑酷：124 BPM，四拍底鼓 + 反拍踩镲 + 八分音符贝斯。"""
    buf = np.zeros(int(duration * SR), dtype=np.float32)
    bpm = 124
    beat = 60 / bpm
    roots = [45, 45, 48, 43]  # A A C G
    rnd = np.random.RandomState(23)

    def kick() -> np.ndarray:
        n = int(0.18 * SR)
        t = np.arange(n) / SR
        f = 110 * np.exp(-t * 26) + 45
        return (np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 16) * 0.55).astype(np.float32)

    def hat() -> np.ndarray:
        n = int(0.06 * SR)
        t = np.arange(n) / SR
        return (rnd.randn(n) * np.exp(-t * 60) * 0.12).astype(np.float32)

    def snare() -> np.ndarray:
        n = int(0.16 * SR)
        t = np.arange(n) / SR
        return ((rnd.randn(n) * 0.5 + np.sin(2 * np.pi * 190 * t) * 0.35)
                * np.exp(-t * 22) * 0.3).astype(np.float32)

    bars = int(duration / (beat * 4)) + 1
    for bar in range(bars):
        t0 = bar * beat * 4
        root = roots[bar % 4]
        for b in range(4):
            add(buf, kick(), t0 + b * beat)
            add(buf, hat(), t0 + b * beat + beat * 0.5)
        add(buf, snare(), t0 + beat)
        add(buf, snare(), t0 + beat * 3)
        for e in range(8):
            nt = root if e % 2 == 0 else root + 12
            add(buf, tone(midi(nt), beat * 0.42, "pluck", 0.16), t0 + e * beat * 0.5)
        # 主旋律（五声音阶）
        for k in range(4):
            if (bar + k) % 3 == 0:
                nt = [69, 72, 74, 76, 79][(bar * 3 + k) % 5]
                add(buf, tone(midi(nt), beat * 1.1, "bell", 0.09), t0 + k * beat + beat * 0.5)
    wet = reverb(buf) * 0.18
    return stereo(buf + wet, 0.008)


def bgm_reader(duration: float = 86.0) -> np.ndarray:
    """阅读：极简钢琴，慢速单音，留白很多。"""
    buf = np.zeros(int(duration * SR), dtype=np.float32)
    scale = [57, 60, 62, 64, 67, 69, 72, 74, 76]
    rnd = np.random.RandomState(31)
    t = 0.0
    step = 1.35
    while t < duration - 4:
        nt = scale[rnd.randint(0, len(scale))]
        add(buf, tone(midi(nt), 3.4, "soft", 0.16), t)
        if rnd.random() < 0.5:
            add(buf, tone(midi(nt - 12), 3.0, "pad", 0.05), t)
        t += step + rnd.random() * 0.5
    # 低频铺底
    for i in range(0, int(duration / 8), 2):
        add(buf, tone(midi([45, 41, 48, 43][i // 2 % 4]), 7.0, "pad", 0.07), i * 8)
    wet = reverb(buf) * 0.4
    return stereo(buf + wet, 0.02)


def bgm_diary(duration: float = 74.0) -> np.ndarray:
    """日记：带一点怀旧的八音盒。"""
    buf = np.zeros(int(duration * SR), dtype=np.float32)
    bpm = 84
    beat = 60 / bpm
    notes = [76, 79, 81, 84, 83, 79, 76, 74]
    rnd = np.random.RandomState(41)
    bar_count = int(duration / (beat * 4))
    for bar in range(bar_count):
        t0 = bar * beat * 4
        for k in range(4):
            nt = notes[(bar * 4 + k) % len(notes)]
            add(buf, tone(midi(nt), beat * 1.6, "bell", 0.10),
                t0 + k * beat + (0.0 if k % 2 == 0 else 0.06))
        add(buf, tone(midi([45, 41, 48, 43][bar % 4]), beat * 4.2, "pad", 0.06), t0)
        add(buf, tone(midi([45, 41, 48, 43][bar % 4] - 12), beat * 4.0, "bass", 0.12), t0)
        if rnd.random() < 0.5:
            add(buf, tone(midi(88), beat * 1.2, "bell", 0.05), t0 + beat * 2.5)
    wet = reverb(buf) * 0.35
    return stereo(buf + wet, 0.016)


def bgm_customize(duration: float = 78.0) -> np.ndarray:
    """换装：轻快的拨弦，像在翻抽屉。"""
    buf = np.zeros(int(duration * SR), dtype=np.float32)
    bpm = 104
    beat = 60 / bpm
    roots = [48, 53, 55, 50]
    rnd = np.random.RandomState(53)
    bars = int(duration / (beat * 4))
    for bar in range(bars):
        t0 = bar * beat * 4
        root = roots[bar % 4]
        for k in range(8):
            nt = root + [0, 7, 12, 16, 19, 16, 12, 7][k]
            add(buf, tone(midi(nt), beat * 0.5, "pluck", 0.11), t0 + k * beat * 0.5)
        for k in range(2):
            add(buf, tone(midi(root - 12), beat * 1.8, "bass", 0.13), t0 + k * beat * 2)
        if rnd.random() < 0.6:
            add(buf, tone(midi(root + 24), beat * 0.8, "bell", 0.06), t0 + beat * rnd.choice([1, 2, 3]))
    wet = reverb(buf) * 0.22
    return stereo(buf + wet, 0.01)


def sfx() -> None:
    items = {}

    n = int(0.09 * SR)
    t = np.arange(n) / SR
    items["tap"] = (np.sin(2 * np.pi * 920 * t) * np.exp(-t * 42) * 0.35).astype(np.float32)

    n = int(0.22 * SR)
    t = np.arange(n) / SR
    f = 300 + 520 * (t / 0.22) ** 0.7
    items["jump"] = (np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 12) * 0.34).astype(np.float32)

    n = int(0.28 * SR)
    buf = np.zeros(n, dtype=np.float32)
    for i, (fr, at) in enumerate(((1046.5, 0.0), (1568.0, 0.07))):
        seg = tone(fr, 0.2, "bell", 0.3)
        add(buf, seg, at)
    items["coin"] = buf

    n = int(0.9 * SR)
    buf = np.zeros(n, dtype=np.float32)
    for i, fr in enumerate((523.25, 659.25, 783.99, 1046.5)):
        add(buf, tone(fr, 0.42, "bell", 0.26), i * 0.11)
    items["win"] = buf

    n = int(0.55 * SR)
    t = np.arange(n) / SR
    f = 380 * np.exp(-t * 2.2) + 130
    items["fail"] = (np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 5) * 0.3).astype(np.float32)

    n = int(0.18 * SR)
    t = np.arange(n) / SR
    noise = np.random.RandomState(5).randn(n) * 0.25
    kernel = np.ones(12) / 12
    items["page"] = np.convolve(noise, kernel, mode="same").astype(np.float32) * np.exp(-t * 26)

    paths = {}
    os.makedirs(OUT, exist_ok=True)
    for name, data in items.items():
        peak = float(np.max(np.abs(data))) or 1.0
        data = data / peak * 0.85
        mp3 = os.path.join(OUT, f"sfx_{name}.mp3")
        wav = os.path.join(OUT, f"sfx_{name}.wav")
        stereo_data = np.stack([data, data], axis=1)
        pcm = (np.clip(stereo_data, -1, 1) * 32767).astype(np.int16)
        import wave
        with wave.open(wav, "wb") as w:
            w.setnchannels(2)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes(pcm.tobytes())
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav,
                        "-codec:a", "libmp3lame", "-b:a", "128k", mp3], check=True)
        os.remove(wav)
        paths[name] = f"audio/sfx_{name}.mp3"
        print(f"  sfx_{name}.mp3  {os.path.getsize(mp3) / 1024:.0f} KB")

    bgm = {
        "main": "audio/bgm_main.mp3",
        "parkour": "audio/bgm_parkour.mp3",
        "reader": "audio/bgm_reader.mp3",
        "diary": "audio/bgm_diary.mp3",
        "customize": "audio/bgm_customize.mp3",
    }
    index = {
        "bgm": [{"id": k, "file": v, "loop": True} for k, v in bgm.items()],
        "sfx": paths,
        "sampleRate": SR,
        "format": "mp3",
    }
    os.makedirs(IDX, exist_ok=True)
    with open(os.path.join(IDX, "audio.json"), "w", encoding="utf-8") as f:
        json.dump(index, f, ensure_ascii=False, indent=1)


def main() -> None:
    print("合成 bgm_main ...")
    write_mp3("bgm_main", bgm_main())
    print("合成 bgm_parkour ...")
    write_mp3("bgm_parkour", bgm_parkour())
    print("合成 bgm_reader ...")
    write_mp3("bgm_reader", bgm_reader())
    print("合成 bgm_diary ...")
    write_mp3("bgm_diary", bgm_diary())
    print("合成 bgm_customize ...")
    write_mp3("bgm_customize", bgm_customize())
    print("合成音效 ...")
    sfx()


if __name__ == "__main__":
    main()
