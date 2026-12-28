"""Maakt alle graphics van Festival Jam.   blender -b -P art/build_art.py [-- deel ...]
Delen: light people stage decor ground shadows poster fest fest_icons ui ui_big ui_faces ui_shapes   (zonder deel: alles)

Alles staat in Godot-richtingen: x = rechts, y = omhoog, z = naar de camera.
Hoekpuntkleur: rgb = vaste kleur, a = ingerekende schaduw (AO).
UV.x = lichaamsdeel + buiging, UV.y = materiaal.
"""
import bpy, math, os, random, sys
from mathutils import Matrix, Vector, noise

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "game", "art")
ROOT = os.path.abspath(os.path.join(os.path.dirname(OUT), ".."))
os.makedirs(OUT, exist_ok=True)
FIXED, TINT, SKIN, LAMP, PALE, HAIR, DEEP, DOT, BAR = range(9)
INK, CREAM, WHITE = "1c2638", "f3ecdd", "ffffff"
GOLD, WOOD, LEAF = "ffb938", "c98a55", "4a9a58"
KINDS = ["e0323c", "2b8ef0", "ffc933", "23a35a", "7d48dc", "ff8a2b"]
rnd = random.Random(4)
DETAIL = 1.0      # minder dan 1 = minder driehoeken
ROUND = False     # echt ronde uiteinden en hoeken, voor de plaatjes in de menu's


def rgb(h):
    return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))


def lin(h):
    return tuple(c / 12.92 if c <= .04045 else ((c + .055) / 1.055) ** 2.4 for c in rgb(h))


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.render.engine = "CYCLES"
    s.cycles.device = "CPU"
    s.view_settings.view_transform = "Standard"
    s.render.image_settings.file_format = "PNG"
    s.cycles.use_denoising = False
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    s.world = w
    return s


# --- bouwstenen --------------------------------------------------------------------------

class Model:
    """Verzamelt onderdelen met kleur, materiaal en lichaamsdeel tot één mesh."""

    def __init__(self):
        self.v, self.f, self.col, self.uv, self.clean = [], [], [], [], []

    def add(self, verts, faces, color=WHITE, mat=FIXED, limb=0, bend=None, m=None, clean=False):
        base = len(self.v)
        c = rgb(color)
        for p in verts:
            p = Vector(p)
            p = m @ p if m else p
            w = bend(p) if bend else 1.0     # op de uiteindelijke plek, niet in onderdeelmaat
            self.v.append(p)
            self.uv.append((limb + .9 * max(0, min(1, w)) if limb else 0.0, mat))
            self.col.append(c)
            self.clean.append(clean)      # clean = geen ingerekende schaduw, dus altijd helder
        for f in faces:
            self.f.append([base + i for i in f])
        return self

    def lathe(self, prof, sides=16, m=None, **k):
        sides = max(5, round(sides * DETAIL))
        verts, faces = [], []
        for r, y in prof:
            for s in range(sides):
                a = math.tau * s / sides
                verts.append((math.sin(a) * r, y, math.cos(a) * r))
        for i in range(len(prof) - 1):
            for s in range(sides):
                t = (s + 1) % sides
                faces.append((i * sides + s, i * sides + t, (i + 1) * sides + t, (i + 1) * sides + s))
        if prof[0][0] > .002:
            faces.append(tuple(reversed(range(sides))))
        if prof[-1][0] > .002:
            faces.append(tuple((len(prof) - 1) * sides + s for s in range(sides)))
        return self.add(verts, faces, m=m, **k)

    def ball(self, at, r, sides=14, rings=8, m=None, **k):
        r = r if hasattr(r, "__len__") else (r, r, r)
        rings = max(3, round(rings * DETAIL))
        prof = [(max(.001, math.cos(a)), math.sin(a)) for a in
                (math.pi * i / rings - math.pi / 2 for i in range(rings + 1))]
        mm = Matrix.Translation(at) @ Matrix.Diagonal((*r, 1))
        return self.lathe(prof, sides, m @ mm if m else mm, **k)

    def capsule(self, a, b, r, r2=None, sides=9, m=None, cuts=3, **k):
        a, b = Vector(a), Vector(b)
        r2 = r if r2 is None else r2
        L = (b - a).length
        q = Vector((0, 1, 0)).rotation_difference((b - a).normalized()).to_matrix().to_4x4()
        prof = [(.001, -r), (r * .7, -r * .7)]
        prof += [(r + (r2 - r) * i / cuts, L * i / cuts) for i in range(cuts + 1)]
        prof += [(r2 * .7, L + r2 * .7), (.001, L + r2)]
        if ROUND:
            steps = [math.pi / 2 * i / 7 for i in range(8)]
            prof = [(max(.001, math.sin(t) * r), -math.cos(t) * r) for t in steps]
            prof += [(max(.001, math.cos(t) * r2), L + math.sin(t) * r2) for t in steps]
        mm = Matrix.Translation(a) @ q
        return self.lathe(prof, sides, m @ mm if m else mm, **k)

    def box(self, at, size, bevel=.05, seg=2, m=None, **k):
        import bmesh
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1)
        for v in bm.verts:
            v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
        if bevel:
            bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=seg, profile=.5, affect="EDGES")
        return self._bm(bm, Matrix.Translation(at), m, **k)

    def _bm(self, bm, at, m, **k):
        bm.verts.index_update()
        verts = [v.co.copy() for v in bm.verts]
        faces = [[v.index for v in f.verts] for f in bm.faces]
        bm.free()
        return self.add(verts, faces, m=m @ at if m else at, **k)

    def puffy(self, poly, thick, round_, m=None, seg=3, **k):
        """Opgeblazen vorm in het xy-vlak."""
        if ROUND and len(poly) < 14:
            poly = soft(poly)
        cu = bpy.data.curves.new("c", "CURVE")
        cu.dimensions = "2D"
        cu.fill_mode = "BOTH"
        cu.extrude = thick
        cu.bevel_depth = round_
        cu.bevel_resolution = seg
        sp = cu.splines.new("POLY")
        sp.points.add(len(poly) - 1)
        for p, q in zip(sp.points, poly):
            p.co = (q[0], q[1], 0, 1)
        sp.use_cyclic_u = True
        ob = bpy.data.objects.new("c", cu)
        me = ob.to_mesh()
        verts = [v.co.copy() for v in me.vertices]
        faces = [list(p.vertices) for p in me.polygons]
        ob.to_mesh_clear()
        bpy.data.objects.remove(ob)
        return self.add(verts, faces, m=m, **k)

    def symbol(self, kind, thick, round_, m, seg=3, **k):
        if kind != 0:
            return self.puffy(symbol(kind), thick, round_, m=m, seg=seg, **k)
        # Hart: twee afgeplatte druppels die elkaar onderaan raken.
        flat = m @ Matrix.Diagonal((1, 1, (thick + round_) / .46, 1))
        for s in (-1, 1):
            self.capsule((.03 * s, -.6, 0), (.4 * s, .3, 0), .13, .46, sides=6 + 3 * seg, cuts=2, m=flat, **k)
        return self

    def build(self, name, ao=.55, ao_dist=.7, floor=None, weld=True):
        me = bpy.data.meshes.new(name)
        me.from_pydata([tuple(v) for v in self.v], [], self.f)
        ob = bpy.data.objects.new(name, me)
        bpy.context.collection.objects.link(ob)
        uv = me.uv_layers.new(name="UVMap")
        for l in me.loops:
            u, v = self.uv[l.vertex_index]
            uv.data[l.index].uv = (u, 1.0 - v)      # glTF draait v om
        at = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        for i, c in enumerate(self.col):
            at.data[i].color = (*c, .5 if self.clean[i] else 1)
        me.color_attributes.active_color = at
        me.color_attributes.render_color_index = 0
        # Buitenkant gegarandeerd naar buiten, zachte vloeiende normalen.
        bpy.context.view_layer.objects.active = ob
        ob.select_set(True)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        if weld:
            bpy.ops.mesh.remove_doubles(threshold=.0004)
        bpy.ops.mesh.normals_make_consistent(inside=False)
        bpy.ops.object.mode_set(mode="OBJECT")
        bpy.ops.object.shade_smooth_by_angle(angle=math.radians(50))
        if ao:
            self.bake_ao(ob, ao, ao_dist, floor)
        else:
            for d in me.color_attributes["Col"].data:
                d.color = (*d.color[:3], 1)
        ob.select_set(False)
        return ob

    def bake_ao(self, ob, strength, dist, floor):
        me = ob.data
        sc = bpy.context.scene
        sc.world.light_settings.distance = dist
        sc.cycles.samples = 48
        ground = None
        if floor is not None:
            bpy.ops.mesh.primitive_plane_add(size=60, location=(0, floor, 0), rotation=(math.pi / 2, 0, 0))
            ground = bpy.context.object
            bpy.ops.object.select_all(action="DESELECT")
            ob.select_set(True)
            bpy.context.view_layer.objects.active = ob
        mat = bpy.data.materials.new("m")
        mat.use_nodes = True
        ob.data.materials.append(mat)
        tmp = me.color_attributes.new("AO", "FLOAT_COLOR", "POINT")
        me.color_attributes.active_color = tmp
        bpy.ops.object.bake(type="AO", target="VERTEX_COLORS")
        ao = [d.color[0] for d in me.color_attributes["AO"].data]
        me.color_attributes.remove(me.color_attributes["AO"])
        col = me.color_attributes["Col"]
        for d, a in zip(col.data, ao):
            if d.color[3] < .75:
                a = 1
            d.color = (*d.color[:3], 1 - strength + strength * min(1, a * 1.12))
        me.color_attributes.active_color = col
        if ground:
            bpy.data.objects.remove(ground)


def save(obs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
        o.data.materials.clear()
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=False,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                              export_materials="NONE", export_animations=False)
    tris = {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in obs}
    print("ART", name, os.path.getsize(path) // 1024, "KB", tris)


def soft(poly, part=.24):
    """Hoeken van een veelhoek afronden."""
    out = []
    for i, p in enumerate(poly):
        p, a, b = Vector(p), Vector(poly[i - 1]), Vector(poly[(i + 1) % len(poly)])
        d = min((a - p).length, (b - p).length) * part
        u, v = p + (a - p).normalized() * d, p + (b - p).normalized() * d
        out += [tuple(u * (1 - t) ** 2 + p * 2 * t * (1 - t) + v * t * t) for t in (j / 6 for j in range(7))]
    return out


def rot(x=0, y=0, z=0):
    return Matrix.Rotation(math.radians(y), 4, "Y") @ Matrix.Rotation(math.radians(x), 4, "X") \
        @ Matrix.Rotation(math.radians(z), 4, "Z")


def move(x, y, z):
    return Matrix.Translation((x, y, z))


def size(s):
    return Matrix.Scale(s, 4)


def symbol(kind, fine=1):
    """Zelfde vormen als Palette.shape in Godot, iets smaller zodat de ronding er buitenom past."""
    if kind == 0:
        n = 22 * fine
        return [(16 * math.sin(t) ** 3 / 19, (13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t)
                - math.cos(4 * t) + 2) / 19) for t in (math.tau * i / n for i in range(n))][::-1]
    if kind == 1:
        pts = [(-.6, -.6), (.6, -.6), (.6, .6), (-.6, .6)]
    elif kind == 2:
        pts = [(math.cos(a) * r, math.sin(a) * r) for a, r in
               ((math.pi / 2 + math.tau * i / 10, .92 if i % 2 == 0 else .45) for i in range(10))]
    elif kind == 3:
        pts = [(-.8, -.6), (.8, -.6), (0, .8)]
    elif kind == 4:
        n = 20 * fine
        return [(math.cos(math.tau * i / n) * .78, math.sin(math.tau * i / n) * .78) for i in range(n)]
    else:
        pts = [(0, -.95), (.62, 0), (0, .95), (-.62, 0)]
    return pts


# --- figuren -----------------------------------------------------------------------------

def person(kind):
    k = Model()
    for s, leg, arm in ((-1, 3, 1), (1, 4, 2)):
        down = lambda p: (.34 - p.y) / .1
        k.capsule((.105 * s, .12, 0), (.11 * s, .3, 0), .095, .11, color=INK, limb=leg, bend=down, sides=8, cuts=2)
        k.ball((.11 * s, .065, .045), (.105, .07, .15), 9, 5, color=CREAM, limb=leg)
        out = lambda p, s=s: (abs(p.x) - .19) / .1
        k.capsule((.2 * s, .6, 0), (.36 * s, .37, .05), .092, .082, mat=TINT, limb=arm, bend=out, sides=8)
        k.ball((.385 * s, .325, .06), .075, 8, 5, mat=SKIN, limb=arm)
    # Trui met kraag en een lichte onderrand.
    k.lathe([(.001, .2), (.2, .2), (.275, .235), (.285, .3), (.275, .33), (.29, .37), (.275, .48), (.225, .61),
             (.15, .7), (.001, .74)], 14, mat=TINT)
    k.lathe([(.12, .66), (.19, .665), (.205, .7), (.18, .735), (.1, .74)], 12, mat=DEEP)
    head(k, move(0, .98, .01) @ rot(x=-30), kind)
    return k


def head(k, h, kind, hat=True):
    # Groot hoofd, achterover zodat het gezicht naar de speler kijkt.
    k.ball((0, 0, 0), (.315, .285, .295), 14, 9, m=h, mat=SKIN)
    for s in (-1, 1):
        k.ball((.31 * s, -.03, 0), (.05, .07, .05), 7, 5, m=h, mat=SKIN)
        k.ball((.112 * s, .0, .272), (.042, .058, .03), 9, 6, m=h, color="1a1c28")
        k.ball((.1 * s, .022, .3), (.017, .02, .01), 5, 3, m=h, color=WHITE)
        k.ball((.185 * s, -.075, .222), (.05, .032, .025), 8, 4, m=h, color="e59a80")
    pts = [(.062 * math.sin(a), -.075 - .04 * math.cos(a), .286 - .02 * abs(math.sin(a))) for a in
           (math.radians(d) for d in (-75, -38, 0, 38, 75))]
    for a, b in zip(pts, pts[1:]):
        k.capsule(a, b, .013, sides=5, cuts=1, m=h, color="8a2f3f")
    # Kapsel: per kleur een ander silhouet.
    style = kind % 3
    k.ball((0, .035, -.05), (.335, .3, .3), 12, 7, m=h, mat=HAIR)
    if style == 0:
        for s in (-1, 1):
            k.ball((.3 * s, -.0, .09), (.045, .1, .06), 7, 5, m=h, mat=HAIR)
    elif style == 1:
        for s in (-1, 1):
            k.ball((.27 * s, -.16, -.03), (.1, .21, .13), 9, 6, m=h, mat=HAIR)
        k.ball((0, -.17, -.2), (.25, .22, .13), 10, 6, m=h, mat=HAIR)
    else:
        for s in (-1, 1):
            k.ball((.33 * s, -.13, -.05), .115, 9, 6, m=h, mat=HAIR)
    if not hat:
        return k
    # Muts met omslag.
    k.lathe([(.35, .085), (.352, .15), (.325, .24), (.25, .325), (.13, .375), (.001, .39)], 14, m=h, mat=TINT)
    k.lathe([(.32, .05), (.365, .05), (.385, .09), (.38, .135), (.35, .155)], 14, m=h, mat=PALE)
    return k


def people():
    global DETAIL
    reset()
    DETAIL = .72      # er lopen er tientallen tegelijk
    save([person(i).build("person_%d" % i, ao=.6, ao_dist=.5, floor=0) for i in range(6)], "people")


# --- poortjes, kaarten en podium ----------------------------------------------------------
# Plekken zijn gelijk aan Board in Godot.


def rrect(w, d, r, n=5):
    out = []
    for q, (sx, sy) in enumerate(((1, 1), (-1, 1), (-1, -1), (1, -1))):
        for i in range(n + 1):
            a = math.pi / 2 * (q + i / n)
            out.append((sx * (w / 2 - r) + math.cos(a) * r, sy * (d / 2 - r) + math.sin(a) * r))
    return out


def slab(k, w, d, y0, y1, r, rnd_, m=None, n=5, **kw):
    flat = rot(x=-90)
    t = (y1 - y0) / 2 - rnd_
    mm = move(0, (y0 + y1) / 2, 0) @ flat
    k.puffy(rrect(w - 2 * rnd_, d - 2 * rnd_, r, n), max(t, .001), rnd_, m=m @ mm if m else mm, seg=2, **kw)


def gate_frame():
    k = Model()
    for s in (-1, 1):
        slab(k, .62, .8, 0, .16, .16, .05, m=move(s * 1.2, 0, 0), n=3, color=CREAM)
        k.box((s * 1.2, 1.02, 0), (.42, 1.8, .46), .12, 3, mat=TINT)
        k.box((s * 1.2, .55, .2), (.24, .5, .1), .04, 1, mat=PALE)
        k.ball((s * 1.2, 2.24, 0), .21, 12, 8, color=GOLD, mat=LAMP)
    k.box((0, 1.92, 0), (2.4, .3, .34), .1, 3, mat=TINT)
    for i in range(6):
        k.ball(((i - 2.5) * .34, 1.92, .18), .06, 7, 5, color=GOLD, mat=LAMP)
    return k


def dj():
    """Beer met koptelefoon, voeten op y = 0."""
    k = Model()
    fur, light_fur = "c98352", "f6d3a6"
    k.ball((0, .55, 0), (.42, .5, .36), 14, 9, color="e0453a")
    for s in (-1, 1):
        k.capsule((.34 * s, .78, .05), (.56 * s, .56, .38), .12, .11, color="e0453a")
        k.ball((.58 * s, .54, .43), .13, 9, 6, color=fur)
    h = move(0, 1.32, .02) @ rot(x=-24)
    k.ball((0, 0, 0), (.5, .44, .43), 16, 11, m=h, color=fur)
    k.ball((0, -.12, .34), (.22, .17, .15), 11, 7, m=h, color=light_fur)
    k.ball((0, -.05, .48), (.075, .055, .05), 8, 5, m=h, color=INK)
    for s in (-1, 1):
        k.ball((.33 * s, .38, -.02), (.17, .17, .1), 10, 7, m=h, color=fur)
        k.ball((.33 * s, .38, .06), (.1, .1, .06), 9, 6, m=h, color=light_fur)
        k.ball((.19 * s, .05, .39), (.06, .08, .04), 9, 6, m=h, color="1a1c28")
        k.ball((.175 * s, .085, .43), .022, 5, 3, m=h, color=WHITE)
        k.ball((.5 * s, .0, .0), (.11, .19, .19), 10, 7, m=h, color="ffc933")
    arc = [(.53 * math.cos(a), .53 * math.sin(a) * .98, 0) for a in (math.pi * i / 8 for i in range(9))]
    for p, q in zip(arc, arc[1:]):
        k.capsule(p, q, .05, sides=7, cuts=1, m=h, color=CREAM)
    return k


def main_stage():
    """Het grote podium, midden op de oorsprong; de vloer ligt op y = .75."""
    k = Model()
    slab(k, 8.8, 2.3, 0, .75, .45, .1, n=4, color="2f4470")
    slab(k, 8.4, 2.0, .72, .8, .35, .03, n=4, color="8296bd")
    k.box((0, .56, 1.12), (8.0, .1, .09), .03, 1, color=CREAM)
    for i in range(16):
        k.ball(((i - 7.5) * .5, .32, 1.13), (.11, .11, .07), 9, 6, color=GOLD, mat=LAMP)
    back = move(0, 0, -.85) @ rot(x=-6)
    # Achterwand met stralen, daaromheen een boog met lampen.
    def arch(rx, ry, n, y=.7):
        return [(math.cos(math.pi * i / n) * rx, y + math.sin(math.pi * i / n) * ry) for i in range(n + 1)]
    k.puffy(arch(3.75, 3.1, 24), .06, .04, m=back, seg=1, color="1d2945")
    fan = arch(3.7, 3.05, 18)
    for i in range(0, 18, 2):
        k.puffy([(0, .85), fan[i], fan[i + 1]], .012, .006, m=back @ move(0, 0, .115), seg=0, color="2f4a7c")
    ring = arch(3.85, 3.25, 22)
    for p, q in zip(ring, ring[1:]):
        k.capsule((*p, .1), (*q, .1), .2, sides=9, cuts=1, m=back, color="ff8a2b")
    for i, p in enumerate(arch(3.85, 3.25, 17)):
        k.ball((*p, .31), .1, 9, 6, m=back, color=GOLD, mat=LAMP)
    k.symbol(2, .08, .16, back @ move(0, 3.95, .32) @ size(.85), seg=3, color=GOLD, mat=LAMP)
    # Dansende balken in alle zes kleuren.
    for s in (-1, 1):
        for i in range(5):
            h = (1.0, 1.55, 1.2, .85, .6)[i]
            x = s * (1.25 + i * .46)
            k.box((x, .8 + h / 2, -.45), (.36, h, .2), .07, 2, color=KINDS[(i + (0 if s > 0 else 3)) % 6], mat=BAR, limb=1,
                  bend=lambda p, h=h: (p.y - .9) / (h - .15))
    # Tafel van de dj.
    slab(k, 2.0, .7, .78, 1.42, .2, .06, m=move(0, 0, .35), n=3, color="ffc933")
    k.symbol(4, .02, .05, move(0, 1.1, .74) @ size(.26), seg=1, color=CREAM)
    for s in (-1, 1):
        k.lathe([(.25, 1.42), (.25, 1.47), (.001, 1.48)], 14, m=move(.55 * s, 0, .32), color=INK)
        k.lathe([(.09, 1.48), (.001, 1.5)], 9, m=move(.55 * s, 0, .32), color="ff8a2b")
        # Torens met luidsprekers.
        for y, w in ((.0, 1.15), (1.1, 1.05), (2.1, .9)):
            m = move(s * 4.75, y, .1) @ rot(y=-12 * s)
            k.box((0, .52, 0), (w, 1.0, .85), .1, 2, m=m, color="262d3d")
            k.lathe([(w * .34, 0), (w * .34, .05), (w * .25, .06), (.08, .0), (.001, .03)], 16, m=m @ move(0, .5, .42) @ rot(x=90), color="8f9cb5")
            k.ball((0, .5, .44), (w * .12, w * .12, .07), 9, 6, m=m, color=GOLD)
    return k


def planter():
    """Plantenbak van één vak: staat in de weg."""
    k = Model()
    slab(k, 1.12, 1.12, 0, .42, .16, .06, color=CREAM)
    slab(k, .9, .9, .3, .45, .1, .03, color="7a5138")
    lumpy(k, (0, .66, 0), (.46, .36, .44), "3d9350", 4, 12, 7)
    lumpy(k, (.18, .82, .08), (.28, .24, .28), "5cae62", 7, 10, 6)
    for x, y, z, c in ((-.26, .86, .2, "ffb36b"), (.1, .98, .3, "ffe27a"), (.34, .8, .28, "ffb36b"), (-.05, .72, .42, "ffffff"), (-.3, .9, -.12, "ffe27a")):
        k.ball((x, y, z), .085, 8, 5, color=c)
    return k


def road_case():
    """Flightcase van één vak: verdwijnt als er genoeg groepen weg zijn."""
    k = Model()
    slab(k, 1.1, 1.1, .1, .86, .1, .05, color="c93a36")
    for y in (.12, .44, .84):
        slab(k, 1.15, 1.15, y, y + .07, .1, .02, color="cfd3ea")
    for sx in (-1, 1):
        for sz in (-1, 1):
            k.ball((sx * .5, .88, sz * .5), .1, 10, 6, color="cfd3ea")
            k.box((sx * .53, .5, sz * .53), (.1, .74, .1), .03, 1, color="cfd3ea")
            k.ball((sx * .4, .08, sz * .4), .09, 8, 5, color=INK)
    k.symbol(2, .03, .04, move(0, .5, .57) @ size(.24), seg=3, color=GOLD)
    k.symbol(2, .03, .04, move(0, .92, 0) @ rot(x=-90) @ size(.36), seg=3, color=GOLD)
    return k


def padlock():
    k = Model()
    k.puffy(rrect(.44, .32, .08, 4), .07, .05, seg=2, color=GOLD, clean=True)
    last = None
    for i in range(9):
        a = math.pi * i / 8
        q = Vector((math.cos(a) * .16, .2 + math.sin(a) * .22, 0))
        if last:
            k.capsule(last, q, .055, sides=7, cuts=1, color="1f2a44")
        last = q
    return k


def stages():
    global DETAIL
    reset()
    DETAIL = .9
    obs = []
    make = [("gate", gate_frame, .5), ("planter", planter, .5), ("case", road_case, .5), ("padlock", padlock, 0), ("dj", dj, .5), ("mainstage", main_stage, .6)]
    for name, f, ao in make:
        obs.append(f().build(name, ao=ao, ao_dist=.9, floor=0 if ao else None))
        obs[-1].hide_render = True          # anders werpt deze schaduw op de volgende
    for ob in obs:
        ob.hide_render = False
    save(obs, "stages")


# --- omgeving ----------------------------------------------------------------------------

def lumpy(k, at, r, color, seed, sides=14, rings=8):
    t = Model()
    t.ball((0, 0, 0), (1, 1, 1), sides, rings)
    verts = [Vector(v) * (1 + .13 * noise.noise(Vector(v) * 1.7 + Vector((seed, 0, 0)))) for v in t.v]
    k.add([(v.x * r[0] + at[0], v.y * r[1] + at[1], v.z * r[2] + at[2]) for v in verts], t.f, color=color)


def tree(k, x, z, s, seed):
    c = ["3f8a5a", "4f9b68", "357a4d"]
    k.capsule((x, 0, z), (x, .9 * s, z), .15 * s, .11 * s, sides=8, cuts=1, color="a5714a")
    lumpy(k, (x, 1.45 * s, z), (.85 * s, .8 * s, .85 * s), c[seed % 3], seed)
    lumpy(k, (x + .38 * s, 1.95 * s, z + .1 * s), (.6 * s, .55 * s, .6 * s), c[(seed + 1) % 3], seed + 5)
    lumpy(k, (x - .4 * s, 1.8 * s, z + .2 * s), (.5 * s, .46 * s, .5 * s), c[(seed + 1) % 3], seed + 9)


def bush(k, x, z, s, seed):
    lumpy(k, (x, .3 * s, z), (.62 * s, .46 * s, .5 * s), "3f8a5a", seed, 10, 6)
    lumpy(k, (x + .45 * s, .22 * s, z + .1), (.42 * s, .34 * s, .38 * s), "57a572", seed + 3, 10, 6)


def tent(k, x, z, s, a, b):
    n = 16
    top, rim, y0, y1 = 2.9 * s, 1.55 * s, 1.15 * s, 0
    for i in range(n):
        t0, t1 = math.tau * i / n, math.tau * (i + 1) / n
        c = a if i % 2 else b
        ring = []
        for r, y in ((.06 * s, top), (.5 * s, 2.05 * s), (1.05 * s, 1.5 * s), (rim * 1.1, y0)):
            ring.append([(x + math.sin(t) * r, y, z + math.cos(t) * r) for t in (t0, t1)])
        for p, q in zip(ring, ring[1:]):
            k.add([p[0], p[1], q[1], q[0]], [(0, 1, 2, 3)], color=c)
        w = [(x + math.sin(t) * rim * f, y, z + math.cos(t) * rim * f) for y, f in ((y0 + .05, .98), (0, .98)) for t in (t0, t1)]
        k.add([w[0], w[1], w[3], w[2]], [(0, 1, 2, 3)], color=c)
        tm = (t0 + t1) / 2
        k.ball((x + math.sin(tm) * rim * 1.08, y0 - .03, z + math.cos(tm) * rim * 1.08), (.26 * s, .2 * s, .26 * s), 7, 5, color=c)
    k.capsule((x, top, z), (x, top + .7 * s, z), .035 * s, sides=6, cuts=1, color=CREAM)
    k.add([(x, top + .7 * s, z), (x, top + .35 * s, z), (x + .6 * s, top + .52 * s, z + .05)], [(0, 1, 2)], color=GOLD)
    k.ball((x, top + .74 * s, z), .08 * s, 7, 5, color=GOLD)


def bunting(k, a, b, sag, n, seed=0):
    a, b = Vector(a), Vector(b)
    pts = [a.lerp(b, i / n) - Vector((0, sag * 4 * (i / n) * (1 - i / n), 0)) for i in range(n + 1)]
    cs = ["e0323c", "ffc933", "2b7de0", "ff8a2b", "23a35a", "7d48dc"]
    for i, (p, q) in enumerate(zip(pts, pts[1:])):
        k.capsule(p, q, .022, sides=5, cuts=1, color=CREAM)
        u, d = p.lerp(q, .14), p.lerp(q, .86)
        tip = p.lerp(q, .5) - Vector((0, .42, -.05))
        k.add([u, d, tip], [(0, 1, 2)], color=cs[(i + seed) % 6])
        k.ball(p + Vector((0, .03, .02)), .055, 6, 4, color=GOLD, mat=LAMP)


def pole(k, x, z, h):
    k.capsule((x, 0, z), (x, h, z), .07, .055, sides=8, cuts=1, color=CREAM)
    k.ball((x, h + .08, z), .13, 8, 6, color=GOLD)


# --- licht, grond en schaduwen -----------------------------------------------------------

def light_world(top=(1, .97, .9), side=(.62, .66, .95), low=(.75, .5, .72), power=1.0):
    nt = bpy.context.scene.world.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputWorld")
    bg = nt.nodes.new("ShaderNodeBackground")
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    geo = nt.nodes.new("ShaderNodeTexCoord")
    mp = nt.nodes.new("ShaderNodeMapRange")
    mp.inputs[1].default_value = -1
    nt.links.new(geo.outputs["Generated"], sep.inputs[0])
    nt.links.new(sep.outputs["Y"], mp.inputs[0])
    nt.links.new(mp.outputs[0], ramp.inputs[0])
    nt.links.new(ramp.outputs[0], bg.inputs[0])
    nt.links.new(bg.outputs[0], out.inputs[0])
    e = ramp.color_ramp.elements
    e[0].color = (*low, 1)
    e[1].color = (*top, 1)
    m = ramp.color_ramp.elements.new(.5)
    m.color = (*side, 1)
    bg.inputs[1].default_value = power


def sun(direction, power, angle, color=(1, .93, .8)):
    l = bpy.data.lights.new("sun", "SUN")
    l.energy = power
    l.angle = math.radians(angle)
    l.color = color
    o = bpy.data.objects.new("sun", l)
    o.rotation_mode = "QUATERNION"
    o.rotation_quaternion = (-Vector(direction)).to_track_quat("-Z", "Y")
    bpy.context.collection.objects.link(o)
    return o


SUN = Vector((-.42, .8, .3)).normalized()      # zelfde richting in het hele spel
PITCH = math.radians(52)


def cam_top(w, h, at=(0, 0)):
    c = bpy.data.cameras.new("c")
    c.type = "ORTHO"
    c.ortho_scale = max(w, h)
    c.clip_end = 200
    o = bpy.data.objects.new("c", c)
    # Kijkt langs -y, met -z (ver weg) bovenaan het beeld.
    o.matrix_world = Matrix(((1, 0, 0, at[0]), (0, 0, 1, 60), (0, -1, 0, at[1]), (0, 0, 0, 1)))
    bpy.context.collection.objects.link(o)
    bpy.context.scene.camera = o


def material(name, base, rough=.5, spec=.5):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*base, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Specular IOR Level"].default_value = spec
    return m


def painted(model, name, tint, skin="f2bd92", hair="5a3a30"):
    """Model met de echte kleuren ingevuld, voor plaatjes uit Blender zelf."""
    paint(model, tint, skin, hair)
    ob = model.build(name, ao=0)
    ob.data.materials.append(shiny(name))
    return ob


def paint(model, tint, skin="f2bd92", hair="5a3a30"):
    t, cream = rgb(tint), rgb(CREAM)
    for i, (u, mat) in enumerate(model.uv):
        if mat == TINT:
            model.col[i] = t
        elif mat == PALE:
            model.col[i] = tuple(a * .28 + b * .72 for a, b in zip(t, cream))
        elif mat == DEEP:
            model.col[i] = tuple(a * .72 for a in t)
        elif mat == SKIN:
            model.col[i] = rgb(skin)
        elif mat == HAIR:
            model.col[i] = rgb(hair)
        model.uv[i] = (u, FIXED if mat in (TINT, PALE, DEEP, SKIN, HAIR) else mat)
    return model


def shiny(name, rough=.32):
    """Glanzend speelgoed in de kleuren van het model zelf."""
    m = material(name, (0, 0, 0), rough, .5)
    at = m.node_tree.nodes.new("ShaderNodeVertexColor")
    at.layer_name = "Col"
    g = m.node_tree.nodes.new("ShaderNodeGamma")
    g.inputs[1].default_value = 2.2
    m.node_tree.links.new(at.outputs[0], g.inputs[0])
    b = m.node_tree.nodes["Principled BSDF"]
    m.node_tree.links.new(g.outputs[0], b.inputs["Base Color"])
    b.inputs["Coat Weight"].default_value = .35
    b.inputs["Coat Roughness"].default_value = .18
    return m


def cheer(model, amount):
    """Armen omhoog, zoals person.gdshader dat in het spel doet."""
    for i, (u, _) in enumerate(model.uv):
        limb = int(u + .02)
        if limb in (1, 2):
            s = -1 if limb == 1 else 1
            pivot = Vector((.2 * s, .6, 0))
            bend = min(1, max(0, (u - limb) / .9))
            model.v[i] = pivot + Matrix.Rotation(amount * bend * s, 3, "Z") @ (model.v[i] - pivot)
    return model


def glowing(ob, power=5.0):
    """Lampjes (materiaal LAMP) geven echt licht."""
    nt = ob.data.materials[0].node_tree
    b = nt.nodes["Principled BSDF"]
    uv = nt.nodes.new("ShaderNodeUVMap")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    near = nt.nodes.new("ShaderNodeMath")
    near.operation = "COMPARE"
    near.inputs[1].default_value = 1.0 - LAMP
    near.inputs[2].default_value = .2
    much = nt.nodes.new("ShaderNodeMath")
    much.operation = "MULTIPLY"
    much.inputs[1].default_value = power
    nt.links.new(uv.outputs[0], sep.inputs[0])
    nt.links.new(sep.outputs["Y"], near.inputs[0])
    nt.links.new(near.outputs[0], much.inputs[0])
    b.inputs["Emission Color"].default_value = (*lin("ffc956"), 1)
    nt.links.new(much.outputs[0], b.inputs["Emission Strength"])
    return ob


def look(eye, aim, lens, w, h):
    s = bpy.context.scene
    cam = bpy.data.cameras.new("c")
    cam.lens = lens
    cam.sensor_fit = "VERTICAL"
    o = bpy.data.objects.new("c", cam)
    eye, aim = Vector(eye), Vector(aim)
    back = (eye - aim).normalized()
    right = Vector((0, 1, 0)).cross(back).normalized()
    up = back.cross(right)
    o.matrix_world = Matrix(((right.x, up.x, back.x, eye.x), (right.y, up.y, back.y, eye.y), (right.z, up.z, back.z, eye.z), (0, 0, 0, 1)))
    bpy.context.collection.objects.link(o)
    s.camera = o
    s.render.resolution_x, s.render.resolution_y = w, h
    s.cycles.samples = 32
    s.cycles.use_denoising = True


def lamp(at, aim, color, power, wide):
    l = bpy.data.lights.new("lamp", "AREA")
    l.energy, l.size, l.color = power, wide, lin(color)
    o = bpy.data.objects.new("lamp", l)
    o.rotation_mode = "QUATERNION"
    o.rotation_quaternion = (Vector(aim) - Vector(at)).to_track_quat("-Z", "Y")
    o.location = at
    bpy.context.collection.objects.link(o)


SKINS, HAIRS = ["ffd9b8", "a86d45", "f2bd92", "7a4a2e", "d79a6b", "ffd9b8"], ["6b4030", "2b1f2a", "e3b04f", "2b1f2a", "3b2a3a", "a8623a"]


def poster(wide=False):
    """Laadscherm: het feest in avondlicht. Bovenaan ruimte voor de titel, onderaan voor de balk.
    wide: de banner voor de winkel (store/), met links ruimte voor het logo."""
    global DETAIL
    s = reset()
    DETAIL = 1.6
    s.view_settings.exposure = .1
    bpy.ops.mesh.primitive_circle_add(vertices=96, radius=22, fill_type="NGON", rotation=(-math.pi / 2, 0, 0))
    bpy.context.object.data.materials.append(node_ground())
    # Avondlucht van oranje naar nachtblauw.
    bpy.ops.mesh.primitive_plane_add(size=1, location=(0, 14, -21))
    sky = bpy.context.object
    sky.scale = (60, 40, 1)
    m = bpy.data.materials.new("lucht")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    co = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    em = nt.nodes.new("ShaderNodeEmission")
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(co.outputs["UV"], sep.inputs[0])
    nt.links.new(sep.outputs["Y"], ramp.inputs[0])
    nt.links.new(ramp.outputs[0], em.inputs[0])
    nt.links.new(em.outputs[0], out.inputs[0])
    e = ramp.color_ramp.elements
    e[0].position, e[0].color = .13, (*lin("ffa24d"), 1)
    e[1].position, e[1].color = .62, (*lin("121c36"), 1)
    for at, c in ((.21, "e8653f"), (.33, "7a4a68"), (.46, "2c4573")):
        ramp.color_ramp.elements.new(at).color = (*lin(c), 1)
    sky.data.materials.append(m)
    sky.visible_diffuse = sky.visible_glossy = False
    back = move(0, .2, -4.2) @ size(1.0)
    glowing(painted(main_stage(), "podium", "7d48dc"), 1.6).matrix_world = back
    painted(dj(), "dj", "ffffff").matrix_world = back @ move(0, .78, -.2) @ size(1.3)
    #     x     y    z     draai armen kleur
    spots = [(-1.12, .5, 2.6, 14, 1.75, 0), (1.12, .4, 2.6, -14, 1.7, 2), (.0, .1, 4.0, 4, 1.8, 4),
             (-1.62, .0, 4.6, 18, 1.75, 3), (1.62, .1, 4.6, -18, 1.75, 5), (.0, .75, 1.2, 0, 1.6, 1),
             (-2.15, .3, .7, 14, 1.7, 5), (2.15, .1, .7, -14, 1.7, 3), (-1.1, .1, -.3, 6, 1.5, 2), (1.1, .35, -.3, -8, 1.7, 0)]
    for i, (x, y, z, t, up, kind) in enumerate(spots):
        painted(cheer(person(kind), up), "p%d" % i, KINDS[kind], SKINS[(i * 5 + 1) % 6], HAIRS[(i * 5 + 1) % 6]) \
            .matrix_world = move(x, y, z) @ rot(y=t) @ size(1.12)
    k = Model()
    tent(k, -5.0, -8.4, 1.3, "d1433f", CREAM)
    tent(k, 5.2, -9.0, 1.4, "3a6fb5", CREAM)
    for i, (x, z, q) in enumerate(((-4.6, -3.0, 1.1), (4.7, -3.2, 1.15), (-7.2, -6, 1.5), (7.4, -6.6, 1.5), (-1.8, -11, 1.3), (1.9, -11.6, 1.4), (-3.9, 2.4, .8), (4.0, 2.2, .8))):
        tree(k, x, z, q, i)
    bush(k, -3.5, 1.0, .9, 2)
    bush(k, 3.6, .9, .9, 5)
    bunting(k, (-5.2, 6.2, -1.6), (0, 6.9, -3.4), .7, 11)
    bunting(k, (0, 6.9, -3.4), (5.2, 6.2, -1.6), .7, 11, 3)
    glowing(painted(k, "decor", "ffffff"), 4)
    light_world(top=(.3, .42, .85), side=(.95, .62, .45), low=(.35, .35, .5), power=.55)
    sun((-.4, .62, .68), 2.3, 10, (1, .86, .74))
    lamp((-5, 5, -3), (0, .8, 3), "ff9a45", 420, 2)
    lamp((5, 5, -3), (0, .8, 3), "4f9cf0", 420, 2)
    lamp((0, 6.5, 1), (0, 1.5, -4), "ffd9a0", 260, 3)
    if wide:
        look((-2.6, 3.9, 17.0), (-2.6, 2.7, 0), 68, 1024, 500)
        s.cycles.samples = 64
    else:
        look((0, 5.6, 21.5), (0, 3.45, 0), 52, 780, 1600)
    # Zachte gloed om de lampjes.
    s.use_nodes = True
    ct = s.node_tree
    ct.nodes.clear()
    rl, gl, co = ct.nodes.new("CompositorNodeRLayers"), ct.nodes.new("CompositorNodeGlare"), ct.nodes.new("CompositorNodeComposite")
    gl.glare_type = "BLOOM"
    gl.inputs["Threshold"].default_value = 1.3
    gl.inputs["Strength"].default_value = .5
    gl.inputs["Size"].default_value = .4
    ct.links.new(rl.outputs[0], gl.inputs[0])
    ct.links.new(gl.outputs[0], co.inputs[0])
    s.render.image_settings.file_format = "JPEG"
    s.render.image_settings.quality = 82
    s.render.filepath = os.path.join(ROOT, "art", "store", "banner.png") if wide else os.path.join(ROOT, "web", "poster.jpg")
    if wide:
        s.render.image_settings.file_format = "PNG"
    bpy.ops.render.render(write_still=True)


def letters(what, tall, colour, deep, name, at, turn=0.0):
    """Dikke ronde letters met een donkere rand erachter."""
    import json
    import subprocess
    env = {k: v for k, v in os.environ.items() if not k.startswith("PYTHON")}
    for rim in (True, False):
        run = subprocess.run(["python3", os.path.join(ROOT, "art", "letters.py"), what, str(.055 if rim else -.016), ".035"], check=True, capture_output=True, env=env)
        c = bpy.data.curves.new(name, "CURVE")
        c.dimensions, c.fill_mode = "2D", "BOTH"
        for part in json.loads(run.stdout):
            for ring in part:
                line = c.splines.new("POLY")
                line.points.add(len(ring) - 1)
                line.use_cyclic_u = True
                for q, (x, y) in zip(line.points, ring):
                    q.co = (x * tall, y * tall, 0, 1)
        c.extrude = .2 if rim else .16
        c.bevel_depth = .035
        c.bevel_resolution = 4
        ob = bpy.data.objects.new(name, c)
        ob.matrix_world = move(at[0], at[1], at[2] - (.3 if rim else 0)) @ rot(z=turn)
        ob.data.materials.append(material(name + str(rim), lin(deep if rim else colour), .25, .6))
        bpy.context.collection.objects.link(ob)


def logo():
    """Naam van het spel met doorzichtige achtergrond."""
    s = reset()
    letters("FESTIVAL", 1.62, "fff3dc", "1c2b50", "a", (0, .62, 0))
    letters("JAM", 2.25, "ffb21e", "1c2b50", "b", (0, -.98, .1))
    for x, r in ((-2.72, 14), (2.72, -14)):
        k = Model()
        k.symbol(2, .06, .2, Matrix(), seg=6, color="ff7a2b")
        painted(k, "ster", "ffffff").matrix_world = move(x, -.38, .1) @ rot(z=r) @ size(.56)
    light_world(top=(1, .98, .95), side=(.7, .72, .95), low=(.6, .45, .55), power=.75)
    sun(Vector((-.35, .62, .75)).normalized(), 2.6, 12)
    look((0, -1.0, 16), (0, .1, 0), 92, 1000, 560)
    s.cycles.samples = 64
    s.render.film_transparent = True
    s.render.image_settings.color_mode = "RGBA"
    s.render.filepath = os.path.join(OUT, "logo.png")
    bpy.ops.render.render(write_still=True)


def app_icon():
    """De beer van dichtbij, los van de achtergrond: Android knipt er zelf een vorm uit. tools/store_art.py maakt het af."""
    s = reset()
    global DETAIL
    DETAIL = 2.2
    painted(dj(), "dj", "ffffff").matrix_world = rot(y=-8)
    light_world(top=(.85, .88, 1), side=(.95, .75, .62), low=(.5, .4, .5), power=.7)
    sun(Vector((-.4, .62, .7)).normalized(), 2.6, 10, (1, .93, .85))
    lamp((4, 3, -2), (0, 1.2, 0), "ffb060", 260, 2)
    lamp((-4, 3, -2), (0, 1.2, 0), "6fb0ff", 200, 2)
    look((0, 1.75, 11), (0, 1.17, 0), 138, 1024, 1024)
    s.cycles.samples = 96
    s.render.film_transparent = True
    s.render.image_settings.color_mode = "RGBA"
    s.render.filepath = os.path.join(ROOT, "art", "store", "bear.png")
    bpy.ops.render.render(write_still=True)


def runner():
    """Het poppetje dat over de laadbalk rent, met doorzichtige achtergrond."""
    s = reset()
    ob = painted(cheer(person(0), 1.5), "p", KINDS[0], SKINS[2], HAIRS[1])
    ob.matrix_world = rot(z=-7) @ rot(y=38)
    light_world(top=(.8, .8, 1), side=(.8, .7, .95), low=(.6, .5, .7), power=.8)
    sun((-.4, .62, .68), 2.6, 10)
    look((0, 1.6, 9), (0, .84, 0), 90, 150, 168)
    s.render.film_transparent = True
    s.render.image_settings.file_format = "PNG"
    s.render.image_settings.color_mode = "RGBA"
    s.render.filepath = os.path.join(os.path.dirname(OUT), "..", "web", "runner.png")
    bpy.ops.render.render(write_still=True)


def light():
    """Studiolicht op een bol: rgb = licht op een matte witte bol, a = glans."""
    import numpy as np
    res = {}
    for part in ("matte", "gloss"):
        s = reset()
        s.render.resolution_x = s.render.resolution_y = 128
        s.cycles.samples = 256
        s.render.film_transparent = False
        bpy.ops.mesh.primitive_uv_sphere_add(segments=96, ring_count=64, radius=1)
        bpy.ops.object.shade_smooth()
        ob = bpy.context.object
        # Licht in cameraruimte: wereld gekanteld met de camerahoek.
        tilt = Matrix.Rotation(PITCH, 3, "X")
        c = bpy.data.cameras.new("c")
        c.type = "ORTHO"
        c.ortho_scale = 2.0
        o = bpy.data.objects.new("c", c)
        o.matrix_world = (Matrix.Rotation(-PITCH, 4, "X") @ Matrix.Translation((0, 0, 5)))
        bpy.context.collection.objects.link(o)
        s.camera = o
        if part == "matte":
            ob.data.materials.append(material("w", (.8, .8, .8), 1, 0))
            light_world(top=(.76, .75, .78), side=(.48, .5, .72), low=(.33, .33, .46))
            sun(SUN, 2.35, 25)
        else:
            ob.data.materials.append(material("b", (0, 0, 0), .2, .5))
            light_world(top=(.35, .35, .35), side=(.16, .16, .16), low=(.05, .05, .05))
            l = bpy.data.lights.new("key", "AREA")
            l.shape = "ELLIPSE"
            l.size, l.size_y, l.energy = 2.6, 1.7, 420
            k = bpy.data.objects.new("key", l)
            k.location = SUN * 5.2 + Vector((0, 0, 1.2))
            k.rotation_mode = "QUATERNION"
            k.rotation_quaternion = (-k.location).to_track_quat("-Z", "Y")
            bpy.context.collection.objects.link(k)
        s.render.image_settings.file_format = "OPEN_EXR"
        s.render.filepath = "/tmp/fj_%s.exr" % part
        bpy.ops.render.render(write_still=True)
        im = bpy.data.images.load(s.render.filepath)
        n = im.size[0]
        res[part] = np.array(im.pixels[:]).reshape(n, n, 4)
    m, g = res["matte"][..., :3], res["gloss"][..., :3].mean(-1)
    # Rand van de bol naar buiten uitsmeren, zodat er geen donkere naad ontstaat.
    n = m.shape[0]
    yy, xx = np.mgrid[0:n, 0:n]
    dx, dy = (xx + .5) / n * 2 - 1, (yy + .5) / n * 2 - 1
    r = np.sqrt(dx * dx + dy * dy)
    f = np.minimum(1, .955 / np.maximum(r, 1e-6))
    sx = np.clip(((dx * f + 1) / 2 * n).astype(int), 0, n - 1)
    sy = np.clip(((dy * f + 1) / 2 * n).astype(int), 0, n - 1)
    m, g = m[sy, sx], g[sy, sx]
    print("ART licht max", m.max((0, 1)), "min", m.min((0, 1)), "glans", g.max())
    m = np.clip(m / m.max() , 0, 1) ** (1 / 1.9)
    g = np.clip(g / g.max(), 0, 1) ** .8
    out = np.dstack([m, g])
    im = bpy.data.images.new("o", n, n, alpha=True)
    im.alpha_mode = "CHANNEL_PACKED"
    im.colorspace_settings.name = "Non-Color"
    im.pixels = out.astype("float32").ravel()
    im.filepath_raw = os.path.join(OUT, "light.png")
    im.file_format = "PNG"
    im.save()


def node_ground():
    """Gras met zachte kleurvlekken."""
    m = material("gras", (0, 0, 0), .9, .1)
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    tc = nt.nodes.new("ShaderNodeTexCoord")
    mix = None
    n1 = nt.nodes.new("ShaderNodeTexNoise")
    n1.inputs["Scale"].default_value = .55
    n1.inputs["Detail"].default_value = 1
    r = nt.nodes.new("ShaderNodeValToRGB")
    r.color_ramp.elements[0].position = .3
    r.color_ramp.elements[1].position = .7
    r.color_ramp.elements[0].color = (*lin("47835f"), 1)
    r.color_ramp.elements[1].color = (*lin("4e8c67"), 1)
    nt.links.new(tc.outputs["Object"], n1.inputs["Vector"])
    nt.links.new(n1.outputs["Fac"], r.inputs["Fac"])
    nt.links.new(r.outputs["Color"], b.inputs["Base Color"])
    return m


def plate(k, w, d, x, z, r, y, mat_ob):
    q = Model()
    slab(q, w, d, -.1, y, r, .03, m=move(x, 0, z))
    o = q.build("plaat", ao=0)
    o.data.materials.append(mat_ob)
    return o




def ground_shot(pol, hidden, w, h, z, res, name):
    """Foto van de grond recht van boven. hidden = wel schaduw, zelf niet in beeld."""
    s = bpy.context.scene
    for ob in hidden:
        ob.visible_camera = False
    for ob in (pol.build("pol", ao=0), *hidden):
        m = material("vc", (0, 0, 0), .8, .2)
        at = m.node_tree.nodes.new("ShaderNodeVertexColor")
        at.layer_name = "Col"
        g = m.node_tree.nodes.new("ShaderNodeGamma")
        g.inputs[1].default_value = 2.2
        m.node_tree.links.new(at.outputs[0], g.inputs[0])
        m.node_tree.links.new(g.outputs[0], m.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
        ob.data.materials.append(m)
    light_world(top=(.78, .84, 1), side=(.62, .66, .95), low=(.6, .5, .7), power=.62)
    sun(SUN, 2.35, 7)
    cam_top(w, h, (0, z))
    s.render.resolution_x, s.render.resolution_y = res
    s.cycles.samples = 14
    s.cycles.use_denoising = True
    s.render.filepath = os.path.join(OUT, name + ".png")
    bpy.ops.render.render(write_still=True)


def shadows():
    """Echte zachte schaduw van een figuur als klein plaatje."""
    import numpy as np
    for name, make, w, px in (("person", lambda: person(4), 2.4, 96),):
        res = []
        for with_ob in (False, True):
            s = reset()
            bpy.ops.mesh.primitive_plane_add(size=80, rotation=(-math.pi / 2, 0, 0))
            bpy.context.object.data.materials.append(material("w", (.8, .8, .8), 1, 0))
            if with_ob:
                o = make().build("o", ao=0)
                o.visible_camera = False
                o.data.materials.append(material("o", (.2, .2, .2), 1, 0))
            light_world(top=(.8, .8, .8), side=(.8, .8, .8), low=(.8, .8, .8), power=.62)
            sun(SUN, 2.35, 9)
            cam_top(w, w)
            s.render.resolution_x = s.render.resolution_y = px
            s.cycles.samples = 512
            s.render.image_settings.file_format = "OPEN_EXR"
            s.render.filepath = "/tmp/fj_sh.exr"
            bpy.ops.render.render(write_still=True)
            im = bpy.data.images.load(s.render.filepath)
            res.append(np.array(im.pixels[:]).reshape(px, px, 4)[..., 0])
        a = np.clip(1 - res[1] / res[0].mean(), 0, 1)
        # Uit laten lopen aan de rand van het plaatje.
        yy, xx = np.mgrid[0:px, 0:px]
        e = np.minimum.reduce([xx, yy, px - 1 - xx, px - 1 - yy]) / (px * .08)
        a = a * np.clip(e, 0, 1)
        out = np.ones((px, px, 4), "float32")
        out[..., 3] = a
        im = bpy.data.images.new("s", px, px, alpha=True)
        im.pixels = out.ravel()
        im.filepath_raw = os.path.join(OUT, "shadow_%s.png" % name)
        im.file_format = "PNG"
        im.save()


# --- omgeving ----------------------------------------------------------------------------
# Maten gelijk aan game/board.gd en game/puzzle.gd: veld rond (0, 0), weg eromheen, podium in de verte.
SHOW_Z = -35.0
LW, LH, LZ = 14.0, 54.0, -14.0
RING_X, RING_Z, ROAD = 5.0, 6.35, 1.42       # hart en breedte van de rondweg


def scenery():
    k = Model()
    for i, (x, z, s) in enumerate(((-6.3, -14.2, 1.05), (6.4, -13.6, 1.1),
                                   (-6.4, -18.5, 1.1), (6.5, -18.9, 1.1), (-6.7, -23.5, 1.1), (6.7, -24, 1.15), (-6.6, -29, 1.1), (6.7, -29.5, 1.1),
                                   (-6.6, -36.6, 1.3), (6.7, -36.2, 1.3), (-1.8, -39.5, 1.2), (1.9, -39.8, 1.2))):
        tree(k, x, z, s, i)
    for i, (x, z, s) in enumerate(((-4.9, -13.4, .7), (5.0, -12.9, .65),
                                   (-5.8, -21, .7), (5.8, -26.5, .7))):
        bush(k, x, z, s, i)
    tent(k, -4.5, -39.6, 1.15, "d1433f", CREAM)
    tent(k, 4.6, -39.8, 1.2, "3a6fb5", CREAM)
    for s in (-1, 1):
        pole(k, s * 5.5, -20.0, 2.7)
        pole(k, s * 5.5, -26.0, 2.7)
        bunting(k, (s * 5.5, 2.7, -20.0), (s * 5.5, 2.7, -26.0), .5, 10, 2 + s)
    return k


def decor():
    global DETAIL
    reset()
    DETAIL = .8
    save([scenery().build("decor", ao=.6, ao_dist=1.2, floor=0)], "decor")


def ground():
    s = reset()
    bpy.ops.mesh.primitive_plane_add(size=160, rotation=(-math.pi / 2, 0, 0))
    bpy.context.object.data.materials.append(node_ground())
    curb = material("stoeprand", lin("b9c1cf"), .8, .2)
    path = material("pad", lin("76829c"), .85, .15)
    mark = material("pijltjes", lin("95a1ba"), .85, .15)
    floor_a = material("dansvloer", lin("55688f"), .8, .2)
    floor_b = material("straal", lin("6279a3"), .8, .2)

    def bed(x, z, bw, bd, rad, m, y):
        plate(None, bw, bd, x, z, rad, y, m)
    # Rondweg om het veld, met één weg naar het festival. Eerst alle randen, dan het wegdek: zo sluit alles aan.
    w, d = 2 * RING_X + ROAD, 2 * RING_Z + ROAD
    bed(0, 0, w + .34, d + .34, 1.27, curb, .044)
    bed(0, -13.2, 2.9, 12.9, .1, curb, .0445)
    bed(0, -27.0, 10.4, 18.6, 1.2, curb, .045)
    bed(0, 0, w, d, 1.1, path, .058)
    bed(0, -13.2, 2.56, 13.4, .1, path, .0585)
    bed(0, -27.0, 10.06, 18.26, 1.05, floor_a, .062)
    # Pijltjes in de weg: hierheen naar het feest.
    arrows = Model()

    def chevron(x, z, turn):
        m = move(x, 0, z) @ rot(y=turn)
        for a in (-1, 1):
            pts = [(0, -.2), (a * .34, .14), (a * .34, .34), (0, 0)]
            arrows.add([tuple(m @ Vector((px, .0602, pz))) for px, pz in pts], [(0, 1, 2, 3)[::a]])
    for z in (-8.4, -10.2, -12.0, -13.8, -15.6):
        chevron(0, z, 0)
    arrows.build("pijltjes", ao=0).data.materials.append(mark)
    rays = Model()
    n = 15
    for i in range(0, n, 2):
        pts = [(0, -36.0)]
        for j in range(9):
            a = math.pi * (i + j / 8) / n
            dx, dz = math.cos(a), max(math.sin(a), 1e-4)
            t = min(4.9 / max(abs(dx), 1e-6), 17.0 / dz)
            pts.append((dx * t, -36.0 + dz * t))
        rays.add([(x, .0652, z) for x, z in pts], [(0, j, j + 1) for j in range(1, len(pts) - 1)])
    rays.build("stralen", ao=0).data.materials.append(floor_b)
    pol = Model()
    for i in range(620):
        x, z = rnd.uniform(-8, 8), rnd.uniform(-42, 12)
        if z > -17 or (abs(x) < 1.8 and -20 < z < -7) or (abs(x) < 5.5 and -37 < z < -17.4):
            continue
        c = rnd.choice(["ffffff", "ffe27a", "ffb36b"])
        if i % 3 == 0:
            for j in range(4):
                a = math.tau * j / 4
                pol.ball((x + math.cos(a) * .07, .05, z + math.sin(a) * .07), (.055, .03, .055), 6, 4, color=c)
        else:
            for j in (-1, 0, 1):
                pol.capsule((x + j * .06, 0, z), (x + j * .13, .2, z), .025, .008, sides=5, cuts=1, color="5c9f55")
    stage_ob = main_stage().build("podium", ao=0)
    stage_ob.matrix_world = move(0, 0, SHOW_Z)
    ground_shot(pol, [scenery().build("decor", ao=0), stage_ob], LW, LH, LZ, (1062, 4096), "ground")


# --- je eigen festival -------------------------------------------------------------------
# Volgorde gelijk aan game/festival.gd. Oorsprong van lampjes en goud = midden van het podium.

def fest_lights():
    k = Model()
    for s in (-1, 1):
        # Van de luidsprekers naar de paal, en over de boog; nooit voor de dj langs.
        for a, b, n, sag in (((4.75 * s, 3.25, .3), (5.5 * s, 2.75, 9), 13, .55), ((4.75 * s, 3.25, .3), (.55 * s, 5.0, -.5), 9, -.42)):
            a, b = Vector(a), Vector(b)
            pts = [a.lerp(b, i / n) - Vector((0, sag * 4 * (i / n) * (1 - i / n), 0)) for i in range(n + 1)]
            for i, (p, q) in enumerate(zip(pts, pts[1:])):
                k.capsule(p, q, .035, sides=5, cuts=1, color=CREAM)
                k.ball(p - Vector((0, .18, 0)), (.18, .22, .18), 9, 6, color=("ffd23a", "ff8a2b", "5ab4ff")[i % 3])
    return k


def stall(a, b, sign):
    k = Model()
    slab(k, 1.75, 1.0, 0, .85, .14, .06, color=a)
    slab(k, 1.95, 1.2, .82, .96, .14, .04, color=CREAM)
    for i in range(5):
        k.box(((i - 2) * .33, .42, .5), (.17, .62, .05), .02, 1, color=CREAM)
    for x in (-.82, .82):
        for z in (-.42, .42):
            k.capsule((x, .9, z), (x, 1.95, z), .045, sides=6, cuts=1, color=CREAM)
    for i in range(7):
        x = (i - 3) * .31
        k.box((x, 2.02, .1), (.312, .12, 1.55), .03, 1, m=move(0, 0, 0) @ rot(x=12), color=a if i % 2 == 0 else b)
        k.ball((x, 1.78, .86), (.155, .16, .06), 8, 5, color=a if i % 2 == 0 else b)
    sign(k, move(0, 2.25, 0))
    return k


def icecream(k, m):
    k.lathe([(.03, 0), (.3, .72), (.33, .78), (.3, .8)], 12, m=m, color="e0a052")
    k.ball((-.17, .98, 0), .27, 11, 7, m=m, color="ffb36b")
    k.ball((.17, .98, .02), .27, 11, 7, m=m, color="f3ecdd")
    k.ball((0, 1.27, .02), .27, 11, 7, m=m, color="8fe0c0")
    k.ball((0, 1.56, .02), .09, 8, 5, m=m, color="e0323c")


def popcorn(k, m):
    for i in range(8):
        a0, a1 = math.tau * i / 8, math.tau * (i + 1) / 8
        q = [(math.sin(a) * r, y, math.cos(a) * r) for r, y in ((.3, 0), (.43, .85)) for a in (a0, a1)]
        k.add([q[0], q[1], q[3], q[2]], [(0, 1, 2, 3)], m=m, color="e0323c" if i % 2 else WHITE)
    for i in range(16):
        a, r = i * 2.4, .1 * math.sqrt(i)
        k.ball((math.cos(a) * r, 1.14 - r * .5, math.sin(a) * r), .16, 7, 5, m=m, color="ffe9a8" if i % 3 else "fff8dc")


def fest_balloons():
    k = Model()
    k.ball((0, .1, 0), (.24, .16, .24), 10, 6, color=GOLD)
    for i, (x, y, z) in enumerate(((0, 3.3, 0), (-.5, 2.85, .1), (.5, 2.9, .05), (-.28, 2.4, .32), (.3, 2.35, .3), (0, 2.8, .42), (.02, 2.55, -.35))):
        k.ball((x, y, z), (.36, .43, .36), 11, 8, color=KINDS[i % 6])
        k.lathe([(.07, -.08), (.001, .03)], 6, m=move(x, y - .42, z), color=KINDS[i % 6])
        k.capsule((x, y - .45, z), (0, .2, 0), .014, sides=4, cuts=1, color=CREAM)
    return k


def fest_rockets():
    k = Model()
    slab(k, 1.5, .75, 0, .42, .1, .05, color="8a5a3a")
    slab(k, 1.3, .55, .36, .46, .08, .02, color=INK)
    for x, h, c, d in ((-.42, 1.25, "e0323c", WHITE), (0, 1.6, "2b8ef0", GOLD), (.42, 1.15, "23a35a", "ff8a2b")):
        k.capsule((x, .3, -.05), (x, h, -.05), .03, sides=5, cuts=1, color=WOOD)
        k.lathe([(.16, h - .55), (.16, h), (.23, h), (.001, h + .38)], 11, m=move(x, 0, 0), color=c)
        k.lathe([(.168, h - .36), (.168, h - .2)], 11, m=move(x, 0, 0), color=d)
    k.symbol(2, .03, .05, move(0, .22, .4) @ size(.2), seg=1, color=GOLD)
    return k


def fest_balloon():
    k = Model()
    n = 18
    prof = [(.26, .95), (.62, 1.35), (1.16, 2.05), (1.42, 2.8), (1.3, 3.5), (.85, 4.02), (.35, 4.25), (.001, 4.3)]
    for i in range(n):
        c = ("e0323c", "ffc933", "ff8a2b", "7d48dc", "2b8ef0", "23a35a")[i // 1 % 6]
        for (r0, y0), (r1, y1) in zip(prof, prof[1:]):
            q = [(math.sin(a) * r, y, math.cos(a) * r) for r, y in ((r0, y0), (r1, y1)) for a in (math.tau * i / n, math.tau * (i + 1) / n)]
            if r1 < .01:
                k.add(q[:3], [(0, 1, 2)], color=c)
            else:
                k.add([q[0], q[1], q[3], q[2]], [(0, 1, 2, 3)], color=c)
    k.lathe([(1.435, 2.62), (1.47, 2.8), (1.42, 2.98)], 20, color=CREAM)
    for x in (-.24, .24):
        for z in (-.24, .24):
            k.capsule((x, .42, z), (x * 1.05, 1.1, z * 1.05), .018, sides=4, cuts=1, color=CREAM)
    slab(k, .62, .62, 0, .44, .14, .05, color="b57a45")
    slab(k, .7, .7, .4, .5, .16, .04, color="8a5a3a")
    return k


def wheel_legs():
    k = Model()
    for z in (-.5, .5):
        for s in (-1, 1):
            k.capsule((1.25 * s, 0, z * 1.5), (0, 3.0, z), .11, .08, sides=7, cuts=1, color=CREAM)
    k.capsule((0, 3.0, -.62), (0, 3.0, .62), .2, sides=10, cuts=1, color=GOLD)
    slab(k, 3.3, 1.9, 0, .22, .3, .06, color="2f4470")
    return k


def wheel_ring():
    k = Model()
    n = 8
    for z in (-.34, .34):
        for i in range(24):
            p, q = ((math.cos(math.tau * j / 24) * 2.35, math.sin(math.tau * j / 24) * 2.35, z) for j in (i, i + 1))
            k.capsule(p, q, .075, sides=6, cuts=1, color="ff8a2b")
        for i in range(n):
            a = math.tau * i / n
            k.capsule((0, 0, z), (math.cos(a) * 2.35, math.sin(a) * 2.35, z), .045, sides=5, cuts=1, color=CREAM)
    for i in range(16):
        a = math.tau * (i + .5) / 16
        k.ball((math.cos(a) * 2.35, math.sin(a) * 2.35, .44), .1, 7, 5, color=GOLD, mat=LAMP)
    k.symbol(2, .05, .1, move(0, 0, .5) @ size(.5), seg=2, color=GOLD, mat=LAMP)
    return k


def wheel_cabin():
    k = Model()
    slab(k, .68, .5, -.78, -.42, .14, .05, mat=TINT)
    for x in (-.26, .26):
        k.capsule((x, -.45, 0), (x, -.1, 0), .03, sides=5, cuts=1, color=CREAM)
    k.lathe([(.44, -.12), (.4, -.05), (.001, .1)], 10, mat=TINT)
    return k


def fest_gold():
    k = Model()
    back = move(0, 0, -.85) @ rot(x=-6)
    ring = [(math.cos(math.pi * i / 22) * 3.85, .7 + math.sin(math.pi * i / 22) * 3.25) for i in range(23)]
    for p, q in zip(ring, ring[1:]):
        k.capsule((*p, .1), (*q, .1), .225, sides=9, cuts=1, m=back, color=GOLD)
    m = back @ move(0, 4.72, .3) @ rot(z=0)
    k.lathe([(.44, 0), (.47, .2), (.43, .22)], 14, m=m, color=GOLD)
    for i in range(7):
        a = math.tau * i / 7
        k.capsule((math.sin(a) * .42, .15, math.cos(a) * .42), (math.sin(a) * .55, .62, math.cos(a) * .55), .13, .04, sides=6, cuts=1, m=m, color=GOLD)
        k.ball((math.sin(a) * .56, .7, math.cos(a) * .56), .085, 7, 5, m=m, color=("e0323c", "2b8ef0")[i % 2])
    slab(k, 8.9, 2.4, .6, .78, .45, .06, n=4, color=GOLD)
    # Twee gouden beren naast het podium.
    for s in (-1, 1):
        b = move(3.5 * s, .8, .55) @ size(.62)
        k.lathe([(.55, 0), (.55, .25), (.45, .3)], 14, m=b, color="2f4470")
        k.ball((0, .85, 0), (.45, .55, .4), 12, 8, m=b, color=GOLD)
        k.ball((0, 1.65, .05), .46, 12, 8, m=b, color=GOLD)
        for t in (-1, 1):
            k.ball((.34 * t, 2.0, 0), .17, 8, 6, m=b, color=GOLD)
            k.capsule((.35 * t, 1.05, .05), (.72 * t, 1.75, .1), .13, sides=7, cuts=1, m=b, color=GOLD)
        k.ball((0, 1.55, .44), (.18, .14, .12), 8, 6, m=b, color=CREAM)
    return k


def fest_carousel():
    """Voet van de draaimolen."""
    k = Model()
    k.lathe([(1.25, 0), (1.28, .1), (1.2, .22), (.001, .24)], 26, color="2f4470")
    k.lathe([(1.13, .23), (1.13, .26), (.001, .27)], 26, color="e6dcc4")
    for i in range(12):
        a = math.tau * i / 12
        k.ball((math.sin(a) * 1.25, .12, math.cos(a) * 1.25), .07, 7, 5, color=GOLD, mat=LAMP)
    return k


def carousel_top():
    """Wat draait: paal, paardjes en dak."""
    k = Model()
    k.capsule((0, .25, 0), (0, 2.1, 0), .16, sides=10, cuts=1, color=GOLD)
    n = 12
    for i in range(n):
        t = [math.tau * (i + j) / n for j in (0, 1)]
        c = "e0453a" if i % 2 else CREAM
        ring = [[(math.sin(a) * r, y, math.cos(a) * r) for a in t] for r, y in ((1.36, 1.72), (1.36, 1.92), (.85, 2.3), (.07, 2.72))]
        for p, q in zip(ring, ring[1:]):
            k.add([p[0], p[1], q[1], q[0]], [(0, 1, 2, 3)], color=c)
        m = sum(t) / 2
        k.ball((math.sin(m) * 1.36, 1.72, math.cos(m) * 1.36), (.17, .13, .17), 7, 5, color=c)
    k.ball((0, 2.78, 0), .13, 9, 6, color=GOLD)
    for i in range(6):
        m = rot(y=60 * i) @ move(.88, 0, 0)
        y = .72 + .16 * (i % 2)
        k.capsule((0, .25, 0), (0, 1.75, 0), .025, sides=5, cuts=1, m=m, color=GOLD)
        c = KINDS[i]
        k.capsule((0, y, -.17), (0, y, .17), .13, sides=8, cuts=1, m=m, color=WHITE)
        k.capsule((0, y + .05, .2), (0, y + .33, .3), .08, sides=7, cuts=1, m=m, color=WHITE)
        k.capsule((0, y + .35, .3), (0, y + .29, .46), .07, sides=7, cuts=1, m=m, color=WHITE)
        k.ball((0, y + .3, .2), (.05, .15, .09), 7, 5, m=m, color=c)
        k.ball((0, y + .13, -.02), (.1, .06, .14), 8, 5, m=m, color=c)
        k.capsule((0, y + .02, -.28), (0, y - .15, -.36), .05, sides=5, cuts=1, m=m, color=c)
        for s in (-1, 1):
            for z in (-.15, .15):
                k.capsule((.06 * s, y - .06, z), (.06 * s, y - .32, z * 1.5), .038, sides=5, cuts=1, m=m, color=WHITE)
    return k


# Zelfde baan als COASTER in game/festival.gd.
COASTER = [(-7.4, .3), (-6.5, 4.0), (-5.0, 7.4), (-3.4, 5.6), (-1.9, 4.6), (-.2, 6.6), (1.6, 8.4), (3.4, 6.4), (5.0, 4.6), (6.4, 5.4), (7.4, .3)]


def fest_coaster():
    k = Model()
    def at(t):
        i = min(int(t), len(COASTER) - 2)
        f = t - i
        p = [Vector(COASTER[max(0, min(len(COASTER) - 1, i + d))]) for d in (-1, 0, 1, 2)]
        return .5 * (2 * p[1] + (p[2] - p[0]) * f + (2 * p[0] - 5 * p[1] + 4 * p[2] - p[3]) * f * f + (3 * p[1] - p[0] - 3 * p[2] + p[3]) * f ** 3)
    n = 60
    pts = [at((len(COASTER) - 1) * i / n) for i in range(n + 1)]
    for z in (-.28, .28):
        for p, q in zip(pts, pts[1:]):
            k.capsule((*p, z), (*q, z), .13, sides=6, cuts=1, color="e0453a")
    for i in range(0, n + 1, 2):
        k.capsule((*pts[i], -.28), (*pts[i], .28), .05, sides=5, cuts=1, color=CREAM)
    for i in range(3, n, 6):
        for z in (-.28, .28):
            k.capsule((pts[i].x, 0, z * 2.2), (pts[i].x, pts[i].y - .05, z), .07, sides=6, cuts=1, color=CREAM)
    return k


def coaster_icon():
    k = Model()
    pts = [(math.cos(math.radians(a)) * 2.0, math.sin(math.radians(a)) * 1.5) for a in range(0, 181, 12)]
    for z in (-.3, .3):
        for p, q in zip(pts, pts[1:]):
            k.capsule((*p, z), (*q, z), .1, sides=9, cuts=1, color="e0453a")
    for p in pts[::2]:
        k.capsule((*p, -.3), (*p, .3), .06, sides=6, cuts=1, color=CREAM)
    for i in (2, 5, 7, 10, 13):
        for z in (-.3, .3):
            k.capsule((pts[i][0], -.5, z), (*pts[i], z), .06, sides=6, cuts=1, color=CREAM)
    for a, c in ((122, "2b8ef0"), (92, "ffc933"), (62, "23a35a")):
        t = math.radians(a)
        merge(k, paint(coaster_car(), c), move(math.cos(t) * 2.0, math.sin(t) * 1.5, 0) @ rot(z=a - 90) @ size(.95))
    return k


def coaster_car():
    k = Model()
    slab(k, .95, .8, .1, .52, .2, .09, mat=TINT)
    slab(k, .7, .55, .5, .6, .14, .03, color=INK)
    k.ball((.5, .32, 0), (.14, .16, .3), 9, 6, color=GOLD)
    for z in (-.16, .16):
        k.ball((-.02, .78, z), .17, 9, 6, mat=SKIN)
        k.lathe([(.18, .8), (.17, .92), (.001, 1.0)], 9, m=move(-.02, 0, z), mat=TINT)
    return k


def fest_castle():
    k = Model()
    wall, roof = "d9cdb8", "2f5f94"
    k.box((0, 1.7, 0), (3.2, 3.4, 1.4), .12, 2, color=wall)
    for i in range(5):
        k.box(((i - 2) * .7, 3.5, .5), (.42, .42, .3), .06, 1, color=wall)
    for x, h, r, z in ((-1.9, 4.6, .72, .2), (1.9, 4.6, .72, .2), (0, 6.2, .85, -.4), (-1.0, 5.3, .45, -.3), (1.0, 5.3, .45, -.3)):
        m = move(x, 0, z)
        k.lathe([(r, 0), (r, h - .3), (r * 1.22, h - .1), (r * 1.22, h + .12), (r, h + .14)], 16, m=m, color=wall)
        k.lathe([(r * 1.3, h + .1), (r * .6, h + r * 1.5), (.001, h + r * 2.9)], 16, m=m, color=roof if x else "e0453a")
        k.capsule((0, h + r * 2.8, 0), (0, h + r * 2.8 + .6, 0), .035, sides=5, cuts=1, m=m, color=CREAM)
        k.add([(0, h + r * 2.8 + .6, 0), (0, h + r * 2.8 + .2, 0), (.55, h + r * 2.8 + .4, 0)], [(0, 1, 2)], m=m, color=GOLD)
        k.ball((0, h - .9, r * .98), (r * .2, r * .32, .06), 9, 6, m=m, color=GOLD, mat=LAMP)
    k.puffy([(-.6, .1), (.6, .1), (.6, 1.1), (.42, 1.55), (0, 1.75), (-.42, 1.55), (-.6, 1.1)], .04, .06, m=move(0, 0, .72), seg=2, color="7a4a2e")
    k.symbol(0, .03, .07, move(0, 2.5, .74) @ size(.42), seg=2, color="e0453a")
    return k


def fest_zeppelin():
    k = Model()
    n = 16
    prof = [(.001, -2.6), (.42, -2.4), (.82, -1.8), (1.08, -.8), (1.12, .2), (.98, 1.2), (.66, 2.0), (.3, 2.45), (.001, 2.6)]
    m = rot(z=-90)
    for i in range(n):
        c = GOLD if i % 2 else "fff0b8"
        for (r0, y0), (r1, y1) in zip(prof, prof[1:]):
            q = [(math.sin(a) * r, y, math.cos(a) * r) for r, y in ((r0, y0), (r1, y1)) for a in (math.tau * i / n, math.tau * (i + 1) / n)]
            k.add([q[0], q[1], q[3], q[2]], [(0, 1, 2, 3)], m=m, color=c)
    for a in range(4):
        k.puffy([(-2.75, .25), (-1.75, .72), (-1.9, 1.25), (-2.7, 1.3)], .03, .04, m=rot(x=90 * a), seg=1, color="e0453a")
    slab(k, 1.5, .55, -1.55, -1.12, .2, .08, color="2f4470")
    for i in range(4):
        k.ball(((i - 1.5) * .34, -1.33, .29), (.1, .1, .04), 8, 5, color="ffe9a8", mat=LAMP)
    k.symbol(2, .05, .1, move(.1, 0, 1.12) @ size(.62), seg=2, color="e0453a")
    return k


FEST = [("fest_lights", fest_lights), ("fest_ice", lambda: stall("ff8a2b", CREAM, icecream)), ("fest_popcorn", lambda: stall("2b8ef0", CREAM, popcorn)),
        ("fest_balloons", fest_balloons), ("fest_rockets", fest_rockets), ("fest_balloon", fest_balloon),
        ("fest_legs", wheel_legs), ("fest_ring", wheel_ring), ("fest_cabin", wheel_cabin), ("fest_gold", fest_gold),
        ("fest_carousel", fest_carousel), ("fest_horses", carousel_top), ("fest_coaster", fest_coaster), ("fest_car", coaster_car),
        ("fest_castle", fest_castle), ("fest_zeppelin", fest_zeppelin)]


def fest():
    global DETAIL
    reset()
    DETAIL = .85
    obs = []
    for name, make in FEST:
        obs.append(make().build(name, ao=0 if name == "fest_lights" else .45, ao_dist=.7, floor=0 if name in ("fest_ice", "fest_popcorn", "fest_rockets", "fest_castle") else None))
        obs[-1].hide_render = True
    for ob in obs:
        ob.hide_render = False
    save(obs, "fest")


def merge(k, sub, m=None):
    """Voegt een heel model toe, met behoud van kleur en materiaal."""
    base = len(k.v)
    k.v += [m @ v if m else v for v in sub.v]
    k.f += [[base + i for i in f] for f in sub.f]
    k.col += sub.col
    k.uv += sub.uv
    k.clean += sub.clean
    return k


def whole_wheel():
    k = merge(wheel_legs(), wheel_ring(), move(0, 3, 0))
    for i in range(8):
        a = math.tau * i / 8
        merge(k, paint(wheel_cabin(), KINDS[i % 6]), move(math.cos(a) * 2.35, 3 + math.sin(a) * 2.35, 0))
    return k


def fest_icons():
    """Plaatjes voor het bouwscherm: vier naast elkaar, drie rijen."""
    import numpy as np
    px = 224
    sheet = np.zeros((px * 3, px * 4, 4), "float32")

    def lamps():
        k = Model()
        a, b = Vector((-1.6, 2.4, 0)), Vector((1.6, 2.4, 0))
        for row, sag in ((0, .9), (1, .35)):
            pts = [a.lerp(b, i / 9) - Vector((0, row * -.9 + sag * 4 * (i / 9) * (1 - i / 9), 0)) for i in range(10)]
            for i, (p, q) in enumerate(zip(pts, pts[1:])):
                k.capsule(p, q, .05, sides=6, cuts=1, color=INK)
            for i, p in enumerate(pts):
                k.ball(p - Vector((0, .26, 0)), (.21, .26, .21), 12, 8, color=("ffd23a", "ff8a2b", "5ab4ff")[(i + row) % 3])
        return k

    def crown():
        k = Model()
        k.lathe([(.9, 0), (.96, .42), (.88, .45)], 20, color=GOLD)
        for i in range(7):
            a = math.tau * (i + .5) / 7
            k.capsule((math.sin(a) * .86, .3, math.cos(a) * .86), (math.sin(a) * 1.12, 1.25, math.cos(a) * 1.12), .27, .07, sides=9, cuts=1, color=GOLD)
            k.ball((math.sin(a) * 1.14, 1.42, math.cos(a) * 1.14), .17, 9, 6, color=("e0323c", "2b8ef0")[i % 2])
        return k
    makes = [lamps, FEST[1][1], FEST[2][1], fest_balloons, fest_rockets, fest_balloon, whole_wheel, crown,
             lambda: merge(fest_carousel(), carousel_top()), coaster_icon, fest_castle, fest_zeppelin]
    for i, make in enumerate(makes):
        s = reset()
        ob = make().build("o", ao=0)
        ob.data.materials.append(shiny("vc", .4))
        light_world(power=.75)
        sun(SUN, 2.4, 7)
        lo = Vector(min(v.co[j] for v in ob.data.vertices) for j in range(3))
        hi = Vector(max(v.co[j] for v in ob.data.vertices) for j in range(3))
        mid = (lo + hi) / 2
        look(tuple(mid + Vector((3.2, 3.4, 12))), tuple(mid), 50, px, px)
        cam = s.camera.data
        cam.type = "ORTHO"
        cam.ortho_scale = max(hi.x - lo.x, hi.y - lo.y) * 1.16
        s.render.film_transparent = True
        s.cycles.samples = 48
        s.cycles.use_denoising = True
        s.render.filepath = "/tmp/fj_icon.png"
        bpy.ops.render.render(write_still=True)
        im = bpy.data.images.load(s.render.filepath)
        a = np.array(im.pixels[:]).reshape(px, px, 4)
        y = 2 - i // 4
        sheet[y * px:(y + 1) * px, i % 4 * px:(i % 4 + 1) * px] = a
        bpy.data.images.remove(im)
    im = bpy.data.images.new("sheet", px * 4, px * 3, alpha=True)
    im.pixels = sheet.ravel()
    im.filepath_raw = os.path.join(OUT, "fest_icons.png")
    im.file_format = "PNG"
    im.save()


# --- menu's: knoppen, iconen en gezichten ------------------------------------------------
# Namen en volgorde gelijk aan game/ui.gd.

def tube(k, pts, r, **kw):
    for p, q in zip(pts, pts[1:]):
        k.capsule((*p, 0) if len(p) == 2 else p, (*q, 0) if len(q) == 2 else q, r, sides=14, cuts=1, **kw)
    return k


def arc(cx, cy, r, a0, a1, n=20):
    return [(cx + math.cos(math.radians(a0 + (a1 - a0) * i / n)) * r, cy + math.sin(math.radians(a0 + (a1 - a0) * i / n)) * r) for i in range(n + 1)]


def glyph(name):
    """Wit, zodat het spel er een kleur aan kan geven."""
    k, w = Model(), dict(color=WHITE)
    if name == "next":
        k.puffy([(-.26, -.42), (.42, 0), (-.26, .42)], .06, .17, seg=6, **w)
    elif name == "retry":
        tube(k, arc(0, 0, .5, 62, 335), .135, **w)
        k.puffy([(.62, .16), (.02, .08), (.36, .74)], .06, .12, seg=5, **w)
    elif name == "close":
        for s in (-1, 1):
            tube(k, [(-.42, -.42 * s), (.42, .42 * s)], .17, **w)
    elif name == "check":
        tube(k, [(-.5, .02), (-.14, -.34), (.52, .4)], .16, **w)
    elif name == "plus":
        tube(tube(k, [(-.45, 0), (.45, 0)], .18, **w), [(0, -.45), (0, .45)], .18, **w)
    elif name == "home":
        k.puffy([(-.62, 0), (0, .55), (.62, 0)], .08, .12, seg=5, **w)
        k.box((0, -.28, 0), (.86, .66, .3), .08, 3, **w)
        k.box((0, -.38, .12), (.26, .46, .14), .05, 2, color="8d84a6")
    elif name == "gear":
        tube(k, arc(0, 0, .38, 0, 360, 32), .17, **w)
        for i in range(8):
            a = math.tau * i / 8
            tube(k, [(math.cos(a) * .42, math.sin(a) * .42), (math.cos(a) * .66, math.sin(a) * .66)], .13, **w)
    elif name == "music":
        for x, y in ((-.38, -.42), (.34, -.3)):
            k.ball((x, y, 0), (.22, .17, .16), 16, 10, **w)
            tube(k, [(x + .16, y), (x + .16, y + .88)], .065, **w)
        tube(k, [(-.22, .46), (.5, .58)], .11, **w)
    elif name == "speaker":
        k.puffy([(-.62, -.16), (-.38, -.16), (-.06, -.44), (-.06, .44), (-.38, .16), (-.62, .16)], .06, .09, seg=4, **w)
        for r_ in (.3, .58):
            tube(k, arc(.04, 0, r_, -45, 45, 10), .075, **w)
    elif name == "buzz":
        k.box((0, 0, 0), (.52, .98, .2), .09, 3, **w)
        k.box((0, .04, .08), (.36, .66, .08), .03, 1, color="8d84a6")
        for s in (-1, 1):
            tube(k, [(.46 * s, -.28), (.46 * s, .28)], .06, **w)
            tube(k, [(.68 * s, -.15), (.68 * s, .15)], .06, **w)
    elif name == "infinity":
        for s in (-1, 1):
            tube(k, arc(.36 * s, 0, .29, 0, 360, 24), .12, **w)
    elif name == "arrow":
        k.puffy([(-.42, -.3), (.42, -.3), (0, .36)], .06, .14, seg=5, **w)
    return k


def coin(k, m=None, c=GOLD, c2="fff0b0", star=True):
    m = (m or Matrix()) @ rot(x=90)
    k.lathe([(.86, -.12), (.97, -.08), (1, 0), (.97, .09), (.88, .13), (.79, .12), (.75, .05), (.001, .05)], 40, m=m, color=c)
    if star:
        k.symbol(2, .02, .06, m @ rot(x=-90) @ move(0, 0, .07) @ size(.56), seg=3, color=c2)
    return k


def flat_coin(k, x, y, z, s=.5, turn=0, lean=0):
    return coin(k, move(x, y, z) @ rot(z=lean) @ rot(y=turn) @ rot(x=-90) @ size(s))


def chest(k, m=None, full=True):
    m = m or Matrix()
    slab(k, 1.9, 1.2, 0, .85, .14, .07, m=m, color="2f5f94")
    lid = m @ move(0, .85, -.55) @ rot(x=-68)
    slab(k, 1.96, 1.24, 0, .42, .16, .1, m=lid @ move(0, 0, .58), color="3d78b5")
    for x in (-.62, .62):
        k.box((x, .43, .0), (.2, .9, 1.26), .04, 2, m=m, color=GOLD)
        k.box((x, .22, .58), (.2, .5, 1.28), .04, 2, m=lid, color=GOLD)
    k.box((0, .82, .6), (.42, .42, .14), .06, 2, m=m, color=GOLD)
    k.ball((0, .8, .69), (.07, .09, .04), 10, 6, m=m, color=INK)
    if full:
        q = random.Random(3)
        for i in range(26):
            a, r_ = i * 2.4, .13 * math.sqrt(i)
            coin(k, m @ move(math.cos(a) * r_ * 1.25, 1.18 - r_ * .5, math.sin(a) * r_ * .7) @ rot(x=q.uniform(-75, 5), y=q.uniform(-40, 40)) @ size(.25), star=False)
    return k


def mic(k, m=None):
    m = m or Matrix()
    k.capsule((0, -.85, 0), (0, .12, 0), .15, .24, sides=18, m=m, color="262d3d")
    k.lathe([(.27, .1), (.34, .16), (.34, .27), (.29, .32)], 22, m=m, color=GOLD)
    k.ball((0, .56, 0), .4, 22, 14, m=m, color="dfe3f5")
    k.lathe([(.405, .5), (.42, .56), (.405, .62)], 24, m=m, color="aab0d0")
    k.ball((0, -.3, .19), (.06, .1, .05), 9, 6, m=m, color="e0453a")
    return k


def clock(k, sad=False):
    m = rot(x=90)
    k.lathe([(.7, -.2), (.96, -.16), (1.0, 0), (.96, .16), (.84, .22), (.78, .13), (.001, .12)], 40, m=m, color="e0453a" if sad else GOLD)
    k.lathe([(.78, .12), (.78, .14), (.001, .15)], 36, m=m, color=CREAM)
    if not sad:
        k.capsule((0, 1.0, 0), (0, 1.16, 0), .14, sides=12, cuts=1, color=GOLD)
        for s in (-1, 1):
            tube(k, [(.22 * s, -.3, .2), (.22 * s, .3, .2)], .13, color="2b8ef0")
        return k
    for s in (-1, 1):
        k.ball((.62 * s, .98, 0), (.34, .28, .28), 16, 10, m=rot(z=0), color=GOLD)
        k.capsule((.6 * s, -.78, 0), (.8 * s, -1.1, .05), .12, sides=10, cuts=1, color=GOLD)
        k.ball((.27 * s, .1, .2), (.1, .14, .06), 12, 8, color=INK)
        k.ball((.24 * s, .15, .26), .035, 8, 5, color=WHITE)
        tube(k, [(.42 * s, .32, .2), (.2 * s, .42, .2)], .04, color=INK)
        k.ball((.46 * s, -.12, .17), (.11, .07, .04), 10, 6, color="f0a08a")
    tube(k, [(x, y, .2) for x, y in arc(0, -.5, .24, 35, 145, 10)], .05, color=INK)
    k.ball((.34, -.12, .24), (.06, .1, .05), 10, 6, color="5ab4ff")
    k.capsule((0, 1.0, 0), (0, 1.2, 0), .08, sides=10, cuts=1, color=GOLD)
    return k


def happy_star(k):
    k.symbol(2, .1, .26, size(1.15), seg=10, color=GOLD)
    for s in (-1, 1):
        k.ball((.24 * s, .06, .36), (.12, .175, .07), 18, 10, color=INK)
        k.ball((.205 * s, .13, .425), .05, 10, 6, color=WHITE)
        k.ball((.5 * s, -.13, .31), (.13, .085, .05), 12, 8, color="ff9a5a")
    tube(k, [(x, y, .38) for x, y in arc(0, -.02, .23, 205, 335, 12)], .052, color="8a3a1c")
    return k


def gift(k, m=None):
    m = m or Matrix()
    k.box((0, .5, 0), (1.5, 1.0, 1.2), .08, 3, m=m, color="e0453a")
    k.box((0, 1.14, 0), (1.7, .36, 1.4), .08, 3, m=m, color="f0685a")
    k.box((0, .52, 0), (.3, 1.04, 1.24), .03, 1, m=m, color=GOLD)
    k.box((0, 1.15, 0), (.32, .4, 1.44), .04, 1, m=m, color=GOLD)
    for s in (-1, 1):
        tube(k, [(.3 * s + x * .3, 1.62 + y * .24, 0) for x, y in ((math.cos(math.tau * i / 14), math.sin(math.tau * i / 14)) for i in range(15))], .1, m=m, color=GOLD)
    k.ball((0, 1.46, .05), .16, 14, 9, m=m, color=GOLD)
    return k


def royal_crown(k, m=None):
    m = m or Matrix()
    k.lathe([(.9, 0), (.97, .05), (.97, .4), (.88, .45)], 32, m=m, color=GOLD)
    for i in range(7):
        a = math.tau * (i + .5) / 7
        k.capsule((math.sin(a) * .86, .3, math.cos(a) * .86), (math.sin(a) * 1.1, 1.2, math.cos(a) * 1.1), .27, .08, sides=12, cuts=2, m=m, color=GOLD)
        k.ball((math.sin(a) * 1.13, 1.38, math.cos(a) * 1.13), .16, 12, 8, m=m, color=("e0323c", "2b8ef0")[i % 2])
        k.ball((math.sin(a) * .98, .22, math.cos(a) * .98), .1, 10, 6, m=m, color=("2b8ef0", "e0323c")[i % 2])
    return k


def colored(name):
    k = Model()
    if name == "coin":
        return coin(k, rot(y=-22, x=8))
    if name == "heart":
        k.symbol(0, .2, .22, Matrix(), seg=8, color="e0323c")
        return k
    if name == "gift":
        return gift(k, rot(x=16) @ rot(y=-24))
    if name == "star":
        k.symbol(2, .06, .2, Matrix(), seg=6, color=GOLD)
        return k
    if name == "lock":
        tube(k, [(-.36, .1), (-.36, .45)] + arc(0, .45, .36, 180, 0, 14) + [(.36, .1)], .12, color="cfd3ea")
        k.box((0, -.24, 0), (1.2, .95, .5), .14, 4, color=GOLD)
        k.ball((0, -.16, .24), (.12, .12, .06), 12, 8, color=INK)
        k.capsule((0, -.2, .24), (0, -.4, .24), .055, sides=8, cuts=1, color=INK)
        return k
    if name in ("film", "noads"):
        # Filmklapper, half open.
        navy = "2f4470"
        k.box((0, -.28, 0), (1.6, 1.0, .26), .1, 4, color=CREAM)

        def stick(m):
            k.box((0, 0, 0), (1.6, .28, .28), .06, 3, m=m, color=navy)
            for i in range(4):
                x = -.56 + i * .4
                k.puffy([(x - .16, -.11), (x + .02, -.11), (x + .16, .11), (x - .02, .11)], .02, .03, m=m @ move(0, 0, .14), seg=2, color=WHITE)
        stick(move(0, .36, 0))
        stick(move(-.8, .54, 0) @ rot(z=20) @ move(.8, .14, 0))
        k.puffy([(-.2, -.29), (.32, 0), (-.2, .29)], .05, .08, m=move(0, -.3, .15), seg=4, color="ff8a2b")
        if name == "noads":
            tube(k, [(-.72, -.62, .36), (.72, .62, .36)], .17, color=WHITE)
            tube(k, [(-.72, -.62, .46), (.72, .62, .46)], .11, color="d8202f")
        return k
    if name == "slash":
        return tube(tube(k, [(-.6, -.6, 0), (.6, .6, 0)], .17, color=WHITE), [(-.6, -.6, .1), (.6, .6, .1)], .11, color="e02a35")
    if name == "clock":
        return clock(k)
    if name == "surf":
        merge(k, paint(cheer(person(0), 1.9), "ffc933", "ffd9b8", "6b4030"), rot(z=-18))
        return k
    if name == "mic":
        return mic(k, rot(z=-38))
    if name == "shop":
        return merge(k, stall("e0453a", CREAM, lambda q, m: coin(q, m @ move(0, .42, 0) @ size(.5))), rot(x=8) @ rot(y=-14))
    if name == "trophy":
        k.lathe([(.12, -.45), (.3, -.25), (.6, .1), (.68, .7), (.74, .78), (.66, .8), (.58, .6), (.001, .5)], 32, color=GOLD)
        k.lathe([(.46, -1.0), (.46, -.82), (.16, -.72), (.12, -.4)], 28, color=GOLD)
        k.box((0, -1.1, 0), (1.15, .3, 1.0), .07, 3, color="2f4470")
        for s in (-1, 1):
            tube(k, [(s * x, y) for x, y in arc(.68, .34, .3, -100, 100, 14)], .09, color=GOLD)
        k.symbol(2, .02, .07, move(0, .3, .62) @ rot(x=14) @ size(.32), seg=4, color="e0453a")
        return k
    if name == "stage":
        return merge(merge(k, main_stage()), dj(), move(0, .78, -.2) @ size(1.3))
    if name == "cards":
        for i, c in ((-1, "2b8ef0"), (1, "ff9d2e"), (0, "e0453a")):
            m = move(.42 * i, -.08 * abs(i), -.14 * abs(i)) @ rot(z=-14 * i)
            k.box((0, 0, 0), (1.05, 1.5, .12), .05, 3, m=m, color=WHITE)
            k.box((0, 0, .05), (.86, 1.3, .08), .03, 2, m=m, color=c)
        k.symbol(2, .02, .08, move(0, 0, .12) @ size(.34), seg=4, color=GOLD)
        return k
    if name == "wheel":
        return whole_wheel()
    if name.startswith("coins"):
        n = {"coins1": 1, "coins2": 2, "coins3": 3}[name]
        if n == 3:
            return chest(k, rot(x=14) @ rot(y=-20))
        t = Model()
        q = random.Random(5)
        spots = [(0, 0, 4)] if n == 1 else [(-.62, -.1, 5), (.55, -.3, 7), (.05, .62, 3)]
        for x, z, h in spots:
            for i in range(h):
                flat_coin(t, x + q.uniform(-.05, .05), i * .15, z + q.uniform(-.05, .05), .6, q.uniform(0, 90))
        coin(t, move(.72 if n == 1 else -.1, .42, .62 if n == 1 else .82) @ rot(z=-10, x=-14, y=12) @ size(.52))
        return merge(k, t, rot(x=24))
    if name == "hourglass":
        t = Model()
        for y in (-1.0, 1.0):
            t.lathe([(.001, y - .13), (.72, y - .13), (.78, y), (.72, y + .13), (.001, y + .13)], 32, color=GOLD)
        for i in range(3):
            a = math.tau * i / 3 + .5
            t.capsule((math.sin(a) * .62, -.95, math.cos(a) * .62), (math.sin(a) * .62, .95, math.cos(a) * .62), .07, sides=10, cuts=1, color="8a5a3a")
        t.lathe([(.5, -.86), (.55, -.6), (.4, -.25), (.12, -.02), (.12, .02), (.4, .25), (.55, .6), (.5, .86)], 32, color="d5ecf5")
        t.lathe([(.57, .3), (.575, .58), (.001, .6)], 28, color="ff8a2b")
        t.lathe([(.55, -.87), (.6, -.62), (.45, -.45), (.001, -.4)], 28, color="ff8a2b")
        return merge(k, t, rot(z=-14) @ rot(x=14))
    if name == "rocket":
        t = Model()
        t.lathe([(.3, -.75), (.46, -.45), (.5, 0), (.42, .5), (.24, .92), (.001, 1.2)], 32, color="f3ecdd")
        t.lathe([(.435, .5), (.25, .93), (.1, 1.14), (.001, 1.24)], 32, color="e0323c")
        t.lathe([(.32, -.9), (.34, -.74), (.2, -.7)], 24, color="2f4470")
        t.lathe([(.001, -1.5), (.12, -1.25), (.22, -.95), (.001, -.85)], 20, color="ffc933")
        for a in (90, 210, 330):
            t.puffy([(.36, -.2), (.92, -.7), (.9, -1.05), (.34, -.68)], .05, .06, m=rot(y=a), seg=4, color="e0323c")
        t.ball((0, .22, .43), (.2, .2, .1), 18, 10, color=GOLD)
        t.ball((0, .22, .48), (.13, .13, .09), 18, 10, color="2b8ef0")
        return merge(k, t, rot(z=-32) @ rot(x=10))
    if name == "double":
        coin(k, move(-.4, .28, -.25) @ rot(y=-20, x=8) @ size(.82))
        return coin(k, move(.4, -.24, .3) @ rot(y=-20, x=8) @ size(.82))
    if name.startswith("medal"):
        c, c2 = {"1": (GOLD, "fff0b0"), "2": ("c3cbe2", "eef1fb"), "3": ("d98a52", "f3c094")}[name[-1]]
        for s in (-1, 1):
            k.box((.3 * s, .95, -.1), (.42, 1.1, .08), .03, 1, m=move(0, 0, 0) @ rot(z=-14 * s), color="2f4470" if s < 0 else "e0453a")
        return coin(k, None, c, c2, star=False)
    return k


def bundle(name):
    k = Model()
    look_ = rot(x=14)
    if name == "winstar":
        return happy_star(k)
    if name == "sadclock":
        return clock(k, True)
    if name == "bigheart":
        k.symbol(0, .2, .22, Matrix(), seg=8, color="e0323c")
        for s in (-1, 1):
            k.ball((.24 * s, .12, .44), (.08, .11, .05), 12, 8, color="4a1416")
            k.ball((.22 * s, .165, .485), .03, 8, 5, color=WHITE)
            k.ball((.44 * s, -.03, .4), (.09, .055, .04), 10, 6, color="f07a6a")
        return tube(k, [(x, y, .47) for x, y in arc(0, .03, .14, 205, 335, 10)], .032, color="4a1416")
    t = Model()
    if name == "starter":
        gift(t, move(-.35, 0, 0) @ rot(y=-18))
        coin(t, move(.78, .4, .75) @ rot(y=-16, x=-8) @ size(.48))
        for i in range(3):
            flat_coin(t, -1.0, i * .12, .95, .42, i * 20)
        mic(t, move(1.0, 1.25, -.1) @ rot(z=-22) @ size(.8))
    elif name == "friends":
        for i, (x, z, c, up) in enumerate(((-.85, -.1, 1, 1.6), (.85, -.1, 3, 1.6), (0, .35, 5, 1.8))):
            merge(t, paint(cheer(person(c), up), KINDS[c], SKINS[(i * 2 + 1) % 6], HAIRS[i * 2 % 6]), move(x, 0, z) @ rot(y=-14 * x) @ size(1.35))
        for x in (-1.1, 1.1):
            for i in range(3):
                flat_coin(t, x, i * .11, .95, .38, i * 25)
        coin(t, move(-.55, .3, 1.15) @ rot(x=-12, y=10) @ size(.34))
    elif name == "festival":
        merge(merge(t, main_stage(), move(0, 0, -1.2) @ size(.42)), dj(), move(0, .33, -1.28) @ size(.55))
        chest(t, move(0, -.1, .75) @ rot(y=-10) @ size(.72))
        for i in range(4):
            flat_coin(t, 1.25, -.1 + i * .11, .8, .38, i * 25)
            if i < 3:
                flat_coin(t, -1.25, -.1 + i * .11, .8, .38, i * 25)
    elif name == "vip":
        chest(t, rot(y=0))
        royal_crown(t, move(0, 1.75, -.1) @ rot(x=6) @ size(.72))
        for x, h in ((-1.25, 6), (1.25, 5)):
            for i in range(h):
                flat_coin(t, x, i * .12, .45, .42, i * 25)
        coin(t, move(.62, .32, 1.05) @ rot(x=-10, y=-12) @ size(.36))
    return merge(k, t, look_)


def avatar(n):
    """0-18: spelers met muts; daarna de 24 kaarten: koptelefoon, zonnebril, hanenkam, kroon."""
    skins, hairs = ["ffd9b8", "f2bd92", "d79a6b", "a86d45", "7a4a2e"], ["3b2a3a", "6b4030", "a8623a", "e3b04f", "54365e"]
    card = n - 19
    i, extra = (card * 11 + 2, card // 6) if card >= 0 else (n, -1)
    k = head(Model(), rot(x=4), i, extra < 2)
    c = KINDS[i % 6]
    paint(k, c, skins[(i * 7 + 3) % 5], hairs[i * 3 % 5])
    if extra == 0:
        tube(k, [(x, y, .05) for x, y in arc(0, .02, .43, 5, 175, 16)], .04, color=INK)
        for s in (-1, 1):
            k.ball((.38 * s, -.02, .05), (.1, .15, .14), 12, 8, color="e0453a" if i % 2 else GOLD)
    elif extra == 1:
        for s in (-1, 1):
            k.ball((.125 * s, .0, .28), (.115, .095, .05), 14, 8, color="14161f")
            k.ball((.09 * s, .035, .325), (.03, .02, .01), 6, 4, color=WHITE)
            tube(k, [(.22 * s, .02, .25), (.32 * s, .02, .05)], .018, color="14161f")
        tube(k, [(-.05, .02, .31), (.05, .02, .31)], .018, color="14161f")
    elif extra == 2:
        for j in range(6):
            a = math.radians(38 + 24 * j)
            k.capsule((0, math.sin(a) * .28, math.cos(a) * .26), (0, math.sin(a) * .56, math.cos(a) * .4), .11, .06, sides=12, cuts=2, color=c)
    elif extra == 3:
        merge(k, royal_crown(Model()), move(0, .2, .02) @ rot(x=8) @ size(.25))
    return k


GLYPHS = ["next", "retry", "close", "check", "plus", "home", "gear", "music", "speaker", "buzz", "infinity", "arrow"]
COLORED = ["coin", "heart", "gift", "star", "lock", "film", "noads", "slash", "clock", "surf", "mic", "shop", "trophy", "stage", "cards", "wheel",
           "coins1", "coins2", "coins3", "medal1", "medal2", "medal3", "hourglass", "rocket", "double"]
BIG = ["winstar", "sadclock", "bigheart", "starter", "friends", "festival", "vip"]


def sheet(models, cols, rows, px, name, fill=.86, same=0):
    """Alle modellen in een rooster, in één plaatje. same: vaste schaal in plaats van passend maken."""
    s = reset()
    for i, k in enumerate(models):
        ob = k.build("o%d" % i, ao=0)
        ob.data.materials.append(shiny("m", .28))
        lo = Vector(min(v.co[j] for v in ob.data.vertices) for j in range(3))
        hi = Vector(max(v.co[j] for v in ob.data.vertices) for j in range(3))
        f = same or fill / max(hi.x - lo.x, hi.y - lo.y)
        mid = Vector((0, .1, 0)) if same else (lo + hi) / 2
        ob.matrix_world = move(i % cols + .5, rows - .5 - i // cols, 0) @ size(f) @ Matrix.Translation(-mid)
    light_world(top=(1, .98, .95), side=(.7, .68, .86), low=(.55, .42, .62), power=.62)
    sun(Vector((-.35, .62, .75)).normalized(), 2.5, 14)
    look((cols / 2, rows / 2, 20), (cols / 2, rows / 2, 0), 50, cols * px, rows * px)
    cam = s.camera.data
    cam.type = "ORTHO"
    cam.sensor_fit = "HORIZONTAL"
    cam.ortho_scale = cols
    s.render.film_transparent = True
    s.render.image_settings.color_mode = "RGBA"
    s.cycles.samples = 64
    s.render.filepath = os.path.join(OUT, name + ".png")
    bpy.ops.render.render(write_still=True)


def ui():
    global DETAIL, ROUND
    ROUND = True
    DETAIL = 1.3
    sheet([glyph(n) for n in GLYPHS] + [colored(n) for n in COLORED], 7, 6, 160, "ui_icons")


def ui_big():
    global DETAIL, ROUND
    ROUND = True
    DETAIL = 1.5
    sheet([bundle(n) for n in BIG], 4, 2, 320, "ui_big", .92)


def ui_faces():
    global DETAIL, ROUND
    ROUND = True
    DETAIL = 1.6
    sheet([avatar(n) for n in range(43)], 7, 7, 128, "ui_faces", same=.94)


def ui_shapes():
    """Knop, kaart en schaduw om op te rekken: hoeken blijven, het midden rekt mee.
    Rij boven: licht (wordt vermenigvuldigd met de kleur), rij onder: glans."""
    import numpy as np
    px, pad, rad = 192, 8, 80
    side = px - 2 * pad
    out = np.zeros((px * 2, px * 3, 4), "float32")
    for n, bevel in enumerate((.17, .045)):
        for part in (0, 1):
            s = reset()
            k = Model()
            w = 1 - 2 * bevel
            k.puffy(rrect(w, w, rad / side - bevel, 24), .02, bevel, seg=14)
            ob = k.build("o", ao=0)
            for poly in ob.data.polygons:
                poly.use_smooth = True
            if part == 0:
                ob.data.materials.append(material("w", (.8, .8, .8), 1, 0))
                light_world(top=(1, 1, 1), side=(.72, .72, .78), low=(.3, .26, .42))
            else:
                ob.data.materials.append(material("b", (0, 0, 0), .16, .5))
                light_world(top=(3, 3, 3), side=(0, 0, 0), low=(0, 0, 0), power=2)
            look((0, 0, 5), (0, 0, 0), 50, px, px)
            s.camera.data.type = "ORTHO"
            s.camera.data.ortho_scale = px / side
            s.render.film_transparent = True
            s.render.image_settings.file_format = "OPEN_EXR"
            s.render.image_settings.color_mode = "RGBA"
            s.cycles.samples = 256
            s.render.filepath = "/tmp/fj_shape.exr"
            bpy.ops.render.render(write_still=True)
            im = bpy.data.images.load(s.render.filepath)
            a = np.array(im.pixels[:]).reshape(px, px, 4)
            bpy.data.images.remove(im)
            alpha = np.clip(a[..., 3], 0, 1)
            v = a[..., :3].mean(-1) / np.maximum(alpha, .01)
            mid = v[px // 2, px // 2]
            if part == 0:
                v = np.clip(v / mid, .3, 1.3)
                v = np.minimum(v, 1)
                if n == 0:
                    v = v * np.linspace(.94, 1.1, px)[:, None]
                v = np.clip(v, 0, 1)
                cell = np.dstack([v, v, v, alpha])
            else:
                g = np.clip((v - mid) / max(v.max() - mid, 1e-5), 0, 1) ** .8 * (.75 if n == 0 else .5)
                cell = np.dstack([np.ones_like(g)] * 3 + [g * alpha])
            y = 1 - part
            out[y * px:(y + 1) * px, n * px:(n + 1) * px] = cell
    yy, xx = np.mgrid[0:px, 0:px]
    q = lambda c: np.maximum(np.abs(c - px / 2 + .5) - (side / 2 - rad - 14), 0)
    d = np.sqrt(q(xx) ** 2 + q(yy) ** 2)
    t = np.clip((rad + 14 - d) / 44, 0, 1)
    out[px:, 2 * px:] = np.dstack([np.zeros((px, px))] * 3 + [t * t * (3 - 2 * t)])
    # Zonnestralen voor het winscherm, in de cel eronder.
    dx, dy = (xx + .5 - px / 2) / (px / 2), (yy + .5 - px / 2) / (px / 2)
    rr, an = np.sqrt(dx * dx + dy * dy), np.arctan2(dy, dx)
    ray = np.clip(np.sin(an * 12) * 3 * np.maximum(rr, .15) + .5, 0, 1)
    out[:px, 2 * px:] = np.dstack([np.ones((px, px))] * 3 + [ray * np.clip(1 - rr, 0, 1) ** .7])
    im = bpy.data.images.new("shapes", px * 3, px * 2, alpha=True)
    im.pixels = out.ravel()
    im.filepath_raw = os.path.join(OUT, "ui_shapes.png")
    im.file_format = "PNG"
    im.save()


STEPS = {"light": light, "people": people, "stage": stages, "decor": decor, "ground": ground, "shadows": shadows, "poster": poster, "banner": lambda: poster(True), "logo": logo, "app_icon": app_icon, "runner": runner, "fest": fest, "fest_icons": fest_icons,
         "ui": ui, "ui_big": ui_big, "ui_faces": ui_faces, "ui_shapes": ui_shapes}
args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else list(STEPS)
for a in args:
    STEPS[a]()
