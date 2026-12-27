"""Vult web/shell.html vanuit web/shell.src.html: titel en logo als vormen, poppetje ingebakken.
Alleen nodig als het laadscherm verandert: pip install fonttools brotli; python3 web/make_shell.py <Sora.woff2>"""
import base64
import os
import sys

from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont

HERE = os.path.dirname(os.path.abspath(__file__))


def letters(font, text, size, track=0.0):
    """Per letter (pad, x, breedte) in schermmaten, basislijn op y = 0."""
    glyphs, cmap, k, x, out = font.getGlyphSet(), font.getBestCmap(), size / font["head"].unitsPerEm, 0, []
    for ch in text:
        g = glyphs[cmap[ord(ch)]]
        pen = SVGPathPen(glyphs, ntos=lambda v: ("%.1f" % v).rstrip("0").rstrip("."))
        g.draw(TransformPen(pen, (k, 0, 0, -k, 0, 0)))
        out.append((pen.getCommands(), x, g.width * k))
        x += g.width * k + track * size
    return out, x


def title():
    font = TTFont(os.path.join(HERE, "..", "game", "baloo2.ttf"))
    if "fvar" in font:
        font = instantiateVariableFont(font, {"wght": 800})
    out, n = [], 0
    for text, size, base, cls in (("Festival", 104, 96, "w"), ("Jam", 158, 212, "y")):
        row, width = letters(font, text, size, -.012)
        for d, x, w in row:
            mid = x + w / 2 - width / 2
            # Lichte boog: buitenste letters lager en gedraaid.
            y, turn = base + (mid / 200) ** 2 * 26, mid / 200 * 8
            use = "".join('<path class="%s" d="%s"/>' % (c, d) for c in ("s", "o", cls))
            out.append('<g transform="translate(%.1f %.1f) rotate(%.1f)"><g class="l" style="--n:%d"><g transform="translate(%.1f 0)">%s</g></g></g>'
                       % (240 + mid, y, turn, n, -w / 2, use))
            n += 1
    return "".join(out)


def brand(path):
    font = TTFont(path)
    out, x = [], 76
    for text, weight in (("ao", 700), ("solutions", 400)):
        row, width = letters(instantiateVariableFont(TTFont(path), {"wght": weight}), text, 42, -.04)
        out += ['<path transform="translate(%.1f 46)" d="%s"/>' % (x + dx, d) for d, dx, _ in row]
        x += width
    return "".join(out), x


src = open(os.path.join(HERE, "shell.src.html"), encoding="utf8").read()
word, wide = brand(sys.argv[1])
run = base64.b64encode(open(os.path.join(HERE, "runner.webp"), "rb").read()).decode()
for key, value in {"%TITLE%": title(), "%BRAND%": word, "%WIDE%": "%.0f" % (wide + 2), "%RUNNER%": run}.items():
    assert key in src, key
    src = src.replace(key, value)
open(os.path.join(HERE, "shell.html"), "w", encoding="utf8").write(src)
print("shell.html", len(src))
