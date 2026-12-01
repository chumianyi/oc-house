#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""把 AI 生成图裁掉水印、压成应用用的 JPEG；同时生成应用图标。"""
import glob
import os

from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PACK = os.path.join(ROOT, 'pack')

SRC = sorted(glob.glob("pack//images/*.png"))
OUT = os.path.join(PACK, 'images')

MAPPING = [
    "bg_ch01", "bg_ch02", "bg_ch03", "bg_ch04", "bg_ch05", "bg_ch06",
    "bg_parkour_1", "bg_parkour_2", "bg_parkour_3",
]


def trim_watermark(im: Image.Image) -> Image.Image:
    w, h = im.size
    # 右下角水印区域整体裁掉
    return im.crop((0, 0, int(w * 0.995), int(h * 0.925)))


def main() -> None:
    assert len(SRC) >= len(MAPPING), len(SRC)
    for path, name in zip(SRC, MAPPING):
        im = Image.open(path).convert("RGB")
        im = trim_watermark(im)
        # 统一到 16:10，再缩放
        target_ratio = 1280 / 800
        w, h = im.size
        ratio = w / h
        if ratio > target_ratio:
            new_w = int(h * target_ratio)
            left = (w - new_w) // 2
            im = im.crop((left, 0, left + new_w, h))
        else:
            new_h = int(w / target_ratio)
            top = (h - new_h) // 2
            im = im.crop((0, top, w, top + new_h))
        im = im.resize((1280, 800), Image.LANCZOS)
        out = os.path.join(OUT, name + ".jpg")
        im.save(out, "JPEG", quality=90, optimize=True, progressive=True)
        print(f"{name}.jpg {os.path.getsize(out) / 1024:.0f} KB")

    # 清理原始 PNG（体积大且带水印）
    for path in SRC:
        os.remove(path)


def icon() -> None:
    size = 1024
    im = Image.new("RGB", (size, size), "#2B1D1A")
    draw = ImageDraw.Draw(im)
    # 渐变底
    for y in range(size):
        t = y / size
        r = int(43 + (201 - 43) * t * 0.85)
        g = int(29 + (122 - 29) * t * 0.85)
        b = int(26 + (91 - 26) * t * 0.85)
        draw.line([(0, y), (size, y)], fill=(r, g, b))

    # 门（从底部升起的一扇门，像一条可以走进去的入口）
    door_w = int(size * 0.50)
    door_h = int(size * 0.74)
    dx = (size - door_w) // 2
    dy = size - door_h
    radius = int(door_w * 0.5)
    door = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    dd = ImageDraw.Draw(door)
    dd.rounded_rectangle(
        [dx, dy, dx + door_w, dy + door_h + radius],
        radius=radius,
        fill=(255, 231, 196, 255),
    )
    # 门里的身影
    head_r = int(size * 0.040)
    hx = size // 2
    hy = int(size * 0.545)
    dd.ellipse([hx - head_r, hy - head_r, hx + head_r, hy + head_r], fill=(74, 42, 34, 255))
    body_w = int(size * 0.115)
    dd.rounded_rectangle(
        [hx - body_w // 2, hy + head_r + int(size * 0.008), hx + body_w // 2, size],
        radius=int(size * 0.045),
        fill=(74, 42, 34, 255),
    )
    # 门框高光（只描拱形，不描底边）
    dd.arc(
        [dx, dy, dx + door_w, dy + door_w],
        start=180,
        end=360,
        fill=(255, 255, 255, 120),
        width=int(size * 0.012),
    )
    dd.line([(dx, dy + door_w // 2), (dx, size)], fill=(255, 255, 255, 120), width=int(size * 0.012))
    dd.line([(dx + door_w, dy + door_w // 2), (dx + door_w, size)], fill=(255, 255, 255, 120), width=int(size * 0.012))
    glow = door.filter(ImageFilter.GaussianBlur(int(size * 0.035)))
    im = Image.alpha_composite(im.convert("RGBA"), glow)
    im = Image.alpha_composite(im, door)

    # 顶部小光点
    dot = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    dobj = ImageDraw.Draw(dot)
    dobj.ellipse(
        [hx - int(size * 0.018), dy + int(size * 0.10), hx + int(size * 0.018), dy + int(size * 0.136)],
        fill=(255, 250, 235, 230),
    )
    im = Image.alpha_composite(im, dot)

    os.makedirs("/root/work/icon", exist_ok=True)
    im.convert("RGB").save("/root/work/icon/ic_launcher_1024.png")

    res = {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }
    base = os.path.join(ROOT, 'android', 'app', 'src', 'main', 'res')
    for folder, px in res.items():
        target = os.path.join(base, folder)
        os.makedirs(target, exist_ok=True)
        im.convert("RGB").resize((px, px), Image.LANCZOS).save(
            os.path.join(target, "ic_launcher.png"), "PNG", optimize=True
        )
    print("图标已生成")


if __name__ == "__main__":
    main()
    icon()
