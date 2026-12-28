"""Vormen van dikke letters, netjes zonder overlap: python3 art/letters.py FESTIVAL 0.03 -> [[buiten, gat, ...], ...] als JSON.
Nodig: pip install fonttools shapely"""
import json
import os
import sys
from fontTools.pens.recordingPen import DecomposingRecordingPen
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont
from shapely.geometry import Polygon
from shapely.ops import unary_union

what, grow, gap = sys.argv[1], float(sys.argv[2]), float(sys.argv[3])
font = instantiateVariableFont(TTFont(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "game", "baloo2.ttf")), {"wght": 800})
glyphs, names, em = font.getGlyphSet(), font.getBestCmap(), font["head"].unitsPerEm
x, parts = 0, []
for letter in what:
    g = glyphs[names[ord(letter)]]
    pen = DecomposingRecordingPen(glyphs)
    g.draw(pen)
    rings, now = [], []
    for op, a in pen.value:
        if op == "moveTo":
            now = [a[0]]
        elif op == "lineTo":
            now.append(a[0])
        elif op == "qCurveTo":
            pts = [now[-1], *a]
            # Tussen twee stuurpunten ligt steeds een echt punt.
            for i in range(1, len(pts) - 1):
                p0 = now[-1]
                p1 = pts[i]
                p2 = pts[i + 1] if i == len(pts) - 2 else ((p1[0] + pts[i + 1][0]) / 2, (p1[1] + pts[i + 1][1]) / 2)
                for n in range(1, 9):
                    t = n / 8
                    now.append(tuple((1 - t) ** 2 * p0[k] + 2 * t * (1 - t) * p1[k] + t * t * p2[k] for k in (0, 1)))
        elif op == "closePath":
            rings.append(now)
    area = lambda r: sum(p[0] * q[1] - q[0] * p[1] for p, q in zip(r, r[1:] + r[:1]))
    solid = unary_union([Polygon(r).buffer(0) for r in rings if area(r) < 0])
    holes = [Polygon(r).buffer(0) for r in rings if area(r) > 0]
    shape = solid.difference(unary_union(holes)) if holes else solid
    parts.append((shape, x))
    x += g.width + gap * em
out = []
from shapely.affinity import affine_transform
whole = unary_union([affine_transform(s, [1 / em, 0, 0, 1 / em, (dx - x / 2) / em, 0]) for s, dx in parts])
whole = whole.buffer(grow, quad_segs=6).buffer(-.004).buffer(.004).simplify(.0012)
for p in getattr(whole, "geoms", [whole]):
    out.append([list(p.exterior.coords)[:-1]] + [list(h.coords)[:-1] for h in p.interiors if Polygon(h).area > .0006])
print(json.dumps(out))
