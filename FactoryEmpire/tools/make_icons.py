#!/usr/bin/env python3
"""Procedurally generates Factory Empire's original icon art (no third-party
assets). Outputs:
  assets/icons/icon.png               512x512 app icon (Godot project icon)
  assets/icons/icon_foreground.png    432x432 adaptive icon foreground
  assets/icons/icon_background.png    432x432 adaptive icon background
  store/play_icon_512.png             512x512 Google Play store icon
  store/feature_graphic_1024x500.png  1024x500 Play feature graphic
Usage: python3 tools/make_icons.py   (run from the project root)
"""
import os
from PIL import Image, ImageDraw, ImageFont

SS = 4  # supersampling factor for anti-aliasing


def shade(c, f):
    return tuple(max(0, min(255, int(v * f))) for v in c[:3]) + ((c[3],) if len(c) == 4 else ())


def iso_box(d, cx, cy, a, h, col):
    top = [(cx, cy - h - a / 2), (cx + a, cy - h), (cx, cy - h + a / 2), (cx - a, cy - h)]
    left = [(cx - a, cy - h), (cx, cy - h + a / 2), (cx, cy + a / 2), (cx - a, cy)]
    right = [(cx, cy - h + a / 2), (cx + a, cy - h), (cx + a, cy), (cx, cy + a / 2)]
    d.polygon(left, fill=shade(col, 0.85))
    d.polygon(right, fill=shade(col, 0.65))
    d.polygon(top, fill=shade(col, 1.15))


def draw_factory(d, cx, cy, s):
    """Isometric factory with saw-tooth roof, chimney, gear and conveyor."""
    # ground plate
    iso_box(d, cx, cy + 0.20 * s, 0.62 * s, 0.05 * s, (90, 110, 130))
    # main hall
    iso_box(d, cx - 0.05 * s, cy + 0.12 * s, 0.38 * s, 0.30 * s, (231, 126, 34))
    # saw-tooth roof sheds
    for k in range(3):
        x = cx - 0.05 * s - 0.24 * s + k * 0.16 * s
        y = cy + 0.12 * s - 0.30 * s - 0.08 * s + k * 0.08 * s
        d.polygon([(x - 0.08 * s, y + 0.04 * s), (x + 0.08 * s, y - 0.04 * s), (x + 0.08 * s, y - 0.14 * s)], fill=(52, 73, 94))
    # chimney
    iso_box(d, cx + 0.24 * s, cy - 0.02 * s, 0.07 * s, 0.50 * s, (192, 57, 43))
    for i, r in enumerate([0.07, 0.09, 0.11]):
        ox = cx + 0.27 * s + i * 0.06 * s
        oy = cy - 0.62 * s - i * 0.09 * s
        d.ellipse([ox - r * s, oy - r * s, ox + r * s, oy + r * s], fill=(236, 240, 241, 230))
    # conveyor with boxes
    d.line([(cx - 0.62 * s, cy + 0.34 * s), (cx - 0.12 * s, cy + 0.59 * s)], fill=(44, 62, 80), width=int(0.07 * s))
    for k in range(3):
        bx = cx - 0.52 * s + k * 0.15 * s
        by = cy + 0.36 * s + k * 0.075 * s
        iso_box(d, bx, by, 0.045 * s, 0.05 * s, (241, 196, 15))
    # gear badge
    gx, gy, gr = cx + 0.40 * s, cy + 0.36 * s, 0.13 * s
    import math
    for k in range(8):
        ang = k * math.pi / 4
        d.line([(gx, gy), (gx + math.cos(ang) * gr * 1.25, gy + math.sin(ang) * gr * 1.25)], fill=(241, 196, 15), width=int(0.06 * s))
    d.ellipse([gx - gr, gy - gr, gx + gr, gy + gr], fill=(241, 196, 15))
    d.ellipse([gx - gr * 0.45, gy - gr * 0.45, gx + gr * 0.45, gy + gr * 0.45], fill=(27, 34, 48))


def background(w, h, rounded=True):
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    top, bot = (41, 128, 185), (27, 34, 48)
    for y in range(h):
        t = y / max(1, h - 1)
        c = tuple(int(top[i] * (1 - t) + bot[i] * t) for i in range(3)) + (255,)
        d.line([(0, y), (w, y)], fill=c)
    if rounded:
        mask = Image.new("L", (w, h), 0)
        ImageDraw.Draw(mask).rounded_rectangle([0, 0, w - 1, h - 1], radius=int(w * 0.18), fill=255)
        img.putalpha(mask)
    return img


def make_icon(size, path, rounded=True, with_bg=True):
    S = size * SS
    img = background(S, S, rounded) if with_bg else Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    draw_factory(d, S * 0.5, S * 0.52, S * 0.62)
    img = img.resize((size, size), Image.LANCZOS)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path)


def font(sz):
    for p in ["/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", "/usr/share/fonts/dejavu/DejaVuSans-Bold.ttf"]:
        if os.path.exists(p):
            return ImageFont.truetype(p, sz)
    return ImageFont.load_default()


def make_feature(path):
    W, H = 1024 * SS, 500 * SS
    img = background(W, H, rounded=False)
    d = ImageDraw.Draw(img)
    draw_factory(d, W * 0.78, H * 0.55, H * 0.85)
    f1, f2 = font(92 * SS), font(44 * SS)
    d.text((60 * SS, 140 * SS), "FACTORY", font=f1, fill=(255, 255, 255))
    d.text((60 * SS, 240 * SS), "EMPIRE", font=f1, fill=(243, 156, 18))
    d.text((64 * SS, 350 * SS), "Industrial Tycoon", font=f2, fill=(236, 240, 241))
    img = img.resize((1024, 500), Image.LANCZOS).convert("RGB")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path)


if __name__ == "__main__":
    make_icon(512, "assets/icons/icon.png")
    make_icon(432, "assets/icons/icon_foreground.png", rounded=False, with_bg=False)
    bg = background(432, 432, rounded=False)
    bg.save("assets/icons/icon_background.png")
    make_icon(512, "store/play_icon_512.png", rounded=False)
    make_feature("store/feature_graphic_1024x500.png")
    print("icons written")
