#!/usr/bin/env python3
"""Zet een kop boven de schermfoto's: python3 tools/store_shots.py /map/van/store_shots.gd  ->  store/schermfotos/<taal>/1..6.jpg"""
import os
import sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HEADS = {
    "en": ["Slide every group to its gate", "250 levels, and more to come", "New places along the way", "Fill the festival", "Build your own festival", "Collect the visitors"],
    "nl": ["Schuif elke groep naar zijn poort", "250 levels, en er komen er meer", "Steeds een andere plek", "Vul het festival", "Bouw je eigen festival", "Verzamel de bezoekers"],
    "de": ["Schiebe jede Gruppe zu ihrem Tor", "250 Level, und mehr folgen", "Immer wieder neue Orte", "Fülle das Festival", "Baue dein eigenes Festival", "Sammle die Besucher"],
    "tr": ["Her grubu kendi kapısına kaydır", "250 seviye ve daha fazlası", "İlerledikçe yeni yerler", "Festivali doldur", "Kendi festivalini kur", "Ziyaretçileri topla"],
}
BACK = [("2b7de0", "1b2a4d"), ("7d48dc", "2b1d5c"), ("ff8a2b", "a83a3a"), ("23a35a", "0f4a3a"), ("e0453a", "5c1d3a"), ("2b7de0", "1b2a4d")]
W, H = 1080, 1920
rgb = lambda s: tuple(int(s[i:i + 2], 16) for i in (0, 2, 4))


def font(size):
    f = ImageFont.truetype(os.path.join(ROOT, "game", "baloo2.ttf"), size)
    f.set_variation_by_axes([800])
    return f


for lang, heads in HEADS.items():
    out = os.path.join(ROOT, "store", "schermfotos", lang)
    os.makedirs(out, exist_ok=True)
    for i, head in enumerate(heads):
        a, b = (Image.new("RGB", (W, H), rgb(c)) for c in BACK[i])
        im = Image.composite(b, a, Image.linear_gradient("L").resize((W, H)))
        shot = Image.open(os.path.join(sys.argv[1], "%s_%d.png" % (lang, i + 1))).convert("RGB")
        w = 860
        shot = shot.resize((w, round(w * shot.height / shot.width)), Image.LANCZOS)
        x, y = (W - w) // 2, 252
        mask = Image.new("L", shot.size, 0)
        ImageDraw.Draw(mask).rounded_rectangle((0, 0, shot.width - 1, shot.height + 80), 54, fill=255)
        shade = Image.new("L", (W, H), 0)
        ImageDraw.Draw(shade).rounded_rectangle((x - 14, y - 14, x + w + 14, H + 80), 66, fill=150)
        im.paste((10, 14, 34), (0, 0), shade.filter(ImageFilter.GaussianBlur(26)))
        ImageDraw.Draw(im).rounded_rectangle((x - 14, y - 14, x + w + 14, H + 80), 66, fill=(248, 244, 234))
        im.paste(shot, (x, y), mask)
        d = ImageDraw.Draw(im)
        size = 92
        while d.textlength(head, font(size)) > W - 90:
            size -= 2
        d.text((W / 2, 122), head, font=font(size), fill=(255, 250, 238), anchor="mm")
        im.save(os.path.join(out, "%d.jpg" % (i + 1)), quality=92)
