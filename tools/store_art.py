#!/usr/bin/env python3
"""Maakt het app-icoon en de banner af uit de plaatjes van Blender (art/store): python3 tools/store_art.py"""
import math
import os
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART, STORE = os.path.join(ROOT, "art", "store"), os.path.join(ROOT, "store")
os.makedirs(os.path.join(ROOT, "android"), exist_ok=True)
os.makedirs(STORE, exist_ok=True)


def background(n):
    """Avondlucht met lichtstralen."""
    im = Image.new("RGB", (n, n))
    d = ImageDraw.Draw(im)
    stops = [(0, (27, 42, 77)), (.42, (122, 74, 104)), (.72, (232, 101, 63)), (1, (255, 162, 77))]
    for y in range(n):
        t = y / (n - 1)
        for (a, c), (b, e) in zip(stops, stops[1:]):
            if a <= t <= b:
                k = (t - a) / (b - a)
                d.line([(0, y), (n, y)], fill=tuple(round(p + (q - p) * k) for p, q in zip(c, e)))
                break
    rays = Image.new("L", (n, n), 0)
    d = ImageDraw.Draw(rays)
    for i in range(12):
        a = math.tau * (i + .25) / 12
        d.polygon([(n / 2, n * .6)] + [(n / 2 + math.cos(a + s) * n * 1.5, n * .6 + math.sin(a + s) * n * 1.5) for s in (-.13, .13)], fill=62)
    im.paste((255, 214, 130), (0, 0), rays.filter(ImageFilter.GaussianBlur(n / 220)))
    return im


bear = Image.open(os.path.join(ART, "bear.png")).convert("RGBA")
bear = bear.crop(bear.getbbox())


def with_bear(im, wide, top):
    n = im.width
    b = bear.resize((round(n * wide), round(n * wide * bear.height / bear.width)), Image.LANCZOS)
    at = ((n - b.width) // 2, round(n * top))
    shade = Image.new("RGBA", im.size, (20, 20, 50, 0))
    a = Image.new("L", im.size, 0)
    a.paste(b.getchannel("A").point(lambda v: v * 110 // 255), (at[0], at[1] + n // 50))
    shade.putalpha(a.filter(ImageFilter.GaussianBlur(n / 50)))
    im = im.convert("RGBA")
    im.alpha_composite(shade)
    im.alpha_composite(b, at) if at[1] + b.height <= n else im.paste(b, at, b)
    return im


BIG = 1024
icon = with_bear(background(BIG), .86, .13)
icon.convert("RGB").resize((512, 512), Image.LANCZOS).save(os.path.join(STORE, "icoon_512.png"))
icon.resize((192, 192), Image.LANCZOS).save(os.path.join(ROOT, "android", "icon_192.png"))
icon.resize((256, 256), Image.LANCZOS).save(os.path.join(ROOT, "icon.png"))
background(432).save(os.path.join(ROOT, "android", "icon_back.png"))
# Alleen het middelste deel is altijd in beeld.
front = with_bear(Image.new("RGBA", (BIG, BIG), (0, 0, 0, 0)), .6, .235)
front.resize((432, 432), Image.LANCZOS).save(os.path.join(ROOT, "android", "icon_front.png"))
mono = Image.new("RGBA", (BIG, BIG), (255, 255, 255, 0))
mono.putalpha(front.getchannel("A").point(lambda v: 255 if v > 200 else 0))
mono.resize((432, 432), Image.LANCZOS).save(os.path.join(ROOT, "android", "icon_mono.png"))

logo = Image.open(os.path.join(ROOT, "game", "art", "logo.png")).convert("RGBA")
logo = logo.crop(logo.getbbox())
banner = Image.open(os.path.join(ART, "banner.png")).convert("RGBA")
dark = Image.new("RGBA", banner.size, (18, 28, 54, 0))
dark.putalpha(Image.linear_gradient("L").rotate(-90).resize(banner.size).point(lambda v: max(0, v - 110)))
banner.alpha_composite(dark)
w = 440
small = logo.resize((w, round(w * logo.height / logo.width)), Image.LANCZOS)
banner.alpha_composite(small, (28, 120))
banner.convert("RGB").save(os.path.join(STORE, "banner_1024x500.png"))

# Beginbeeld van Android, terwijl het spel laadt.
poster = Image.open(os.path.join(ROOT, "web", "poster.jpg")).convert("RGBA")
w = 640
small = logo.resize((w, round(w * logo.height / logo.width)), Image.LANCZOS)
poster.alpha_composite(small, ((poster.width - w) // 2, 150))
poster.convert("RGB").resize((720, 1477), Image.LANCZOS).save(os.path.join(ROOT, "android", "splash.png"))
