"""Maakt alle graphics van Festival Jam.   blender -b -P art/build_art.py [-- deel ...]
Delen: light people stage decor ground shadows poster   (zonder deel: alles)

Alles staat in Godot-richtingen: x = rechts, y = omhoog, z = naar de camera.
Hoekpuntkleur: rgb = vaste kleur, a = ingerekende schaduw (AO).
UV.x = lichaamsdeel + buiging, UV.y = materiaal.
"""
import bpy, math, os, random, sys
from mathutils import Matrix, Vector, noise

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "game", "art")
os.makedirs(OUT, exist_ok=True)
FIXED, TINT, SKIN, LAMP, PALE, HAIR, DEEP, DOT, BAR = range(9)
INK, CREAM, WHITE = "33264d", "fff3dc", "ffffff"
GOLD, WOOD, LEAF = "ffc94a", "c98a55", "5fbf6a"
KINDS = ["ee3b3b", "2478f0", "ffc21c", "12a06e", "8d4be6", "ff86c3"]
rnd = random.Random(4)
DETAIL = 1.0      # minder dan 1 = minder driehoeken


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
    # Groot hoofd, achterover zodat het gezicht naar de speler kijkt.
    h = move(0, .98, .01) @ rot(x=-30)
    k.ball((0, 0, 0), (.315, .285, .295), 14, 9, m=h, mat=SKIN)
    for s in (-1, 1):
        k.ball((.31 * s, -.03, 0), (.05, .07, .05), 7, 5, m=h, mat=SKIN)
        k.ball((.112 * s, .0, .272), (.042, .058, .03), 9, 6, m=h, color="2b1f3d")
        k.ball((.1 * s, .022, .3), (.017, .02, .01), 5, 3, m=h, color=WHITE)
        k.ball((.185 * s, -.075, .222), (.05, .032, .025), 8, 4, m=h, color="ff8f86")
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
GATE_Z, GATE_X = -2.7, 3.2
STAGE_Z = -10.7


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


def ticket(count):
    """Keuzekaart: een festivalkaartje met een stip per persoon. Ligt in het xy-vlak."""
    k = Model()
    w, h, c, notch = 1.16, .78, .2, .17
    pts = []

    def bite(side):         # halfronde hap uit de zijkant
        for i in range(7):
            a = math.radians(-90 + 30 * i) * side
            pts.append((side * (w - math.cos(a) * notch), math.sin(a) * notch + .12))
    for sx, sy, a0 in ((1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)):
        for i in range(5):
            a = math.radians(a0 + 90 * i / 4)
            pts.append((sx * (w - c) + math.cos(a) * c, sy * (h - c) + math.sin(a) * c))
        if a0 in (90, 270):
            bite(-1 if a0 == 90 else 1)
    k.puffy(pts, .04, .08, seg=3, mat=TINT)
    for i in range(count):
        # Eén rij van drie, of twee rijen.
        top = count if count == 3 else (count + 1) // 2
        row, col, n = (0, i, top) if i < top else (1, i - top, count - top)
        y = 0 if count == 3 else .3 - .6 * row
        k.lathe([(.225, 0), (.225, .03), (.19, .06)], 18, m=move((col - (n - 1) / 2) * .6, y, .11) @ rot(x=90),
                mat=DOT, limb=i + 1, clean=True)
    return k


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


def flap():
    """Klaphekje, scharnier op x = 0."""
    k = Model()
    k.puffy([(x + .45, y + .74) for x, y in rrect(.72, .5, .16, 4)], .02, .05, seg=2, mat=TINT)
    k.puffy([(x + .45, y + .74) for x, y in rrect(.4, .2, .08, 3)], .05, .03, seg=1, mat=PALE)
    return k


def dj():
    """Beer met koptelefoon, voeten op y = 0."""
    k = Model()
    fur, light_fur = "c98352", "f6d3a6"
    k.ball((0, .55, 0), (.42, .5, .36), 14, 9, color="ff86c3")
    for s in (-1, 1):
        k.capsule((.34 * s, .78, .05), (.56 * s, .56, .38), .12, .11, color="ff86c3")
        k.ball((.58 * s, .54, .43), .13, 9, 6, color=fur)
    h = move(0, 1.32, .02) @ rot(x=-24)
    k.ball((0, 0, 0), (.5, .44, .43), 16, 11, m=h, color=fur)
    k.ball((0, -.12, .34), (.22, .17, .15), 11, 7, m=h, color=light_fur)
    k.ball((0, -.05, .48), (.075, .055, .05), 8, 5, m=h, color=INK)
    for s in (-1, 1):
        k.ball((.33 * s, .38, -.02), (.17, .17, .1), 10, 7, m=h, color=fur)
        k.ball((.33 * s, .38, .06), (.1, .1, .06), 9, 6, m=h, color=light_fur)
        k.ball((.19 * s, .05, .39), (.06, .08, .04), 9, 6, m=h, color="2b1f3d")
        k.ball((.175 * s, .085, .43), .022, 5, 3, m=h, color=WHITE)
        k.ball((.5 * s, .0, .0), (.11, .19, .19), 10, 7, m=h, color="ffc21c")
    arc = [(.53 * math.cos(a), .53 * math.sin(a) * .98, 0) for a in (math.pi * i / 8 for i in range(9))]
    for p, q in zip(arc, arc[1:]):
        k.capsule(p, q, .05, sides=7, cuts=1, m=h, color=CREAM)
    return k


def main_stage():
    """Het grote podium, midden op de oorsprong; de vloer ligt op y = .75."""
    k = Model()
    slab(k, 8.8, 2.3, 0, .75, .45, .1, n=4, color="7c4be0")
    slab(k, 8.4, 2.0, .72, .8, .35, .03, n=4, color="c3a6f5")
    k.box((0, .56, 1.12), (8.0, .1, .09), .03, 1, color=CREAM)
    for i in range(16):
        k.ball(((i - 7.5) * .5, .32, 1.13), (.11, .11, .07), 9, 6, color=GOLD, mat=LAMP)
    back = move(0, 0, -.85) @ rot(x=-6)
    # Achterwand met stralen, daaromheen een boog met lampen.
    def arch(rx, ry, n, y=.7):
        return [(math.cos(math.pi * i / n) * rx, y + math.sin(math.pi * i / n) * ry) for i in range(n + 1)]
    k.puffy(arch(3.75, 3.1, 24), .06, .04, m=back, seg=1, color="5a35b8")
    fan = arch(3.7, 3.05, 18)
    for i in range(0, 18, 2):
        k.puffy([(0, .85), fan[i], fan[i + 1]], .012, .006, m=back @ move(0, 0, .115), seg=0, color="7548d8")
    ring = arch(3.85, 3.25, 22)
    for p, q in zip(ring, ring[1:]):
        k.capsule((*p, .1), (*q, .1), .2, sides=9, cuts=1, m=back, color="ff86c3")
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
    slab(k, 2.0, .7, .78, 1.42, .2, .06, m=move(0, 0, .35), n=3, color="ffc21c")
    k.symbol(4, .02, .05, move(0, 1.1, .74) @ size(.26), seg=1, color=CREAM)
    for s in (-1, 1):
        k.lathe([(.25, 1.42), (.25, 1.47), (.001, 1.48)], 14, m=move(.55 * s, 0, .32), color=INK)
        k.lathe([(.09, 1.48), (.001, 1.5)], 9, m=move(.55 * s, 0, .32), color="ff86c3")
        # Torens met luidsprekers.
        for y, w in ((.0, 1.15), (1.1, 1.05), (2.1, .9)):
            m = move(s * 4.75, y, .1) @ rot(y=-12 * s)
            k.box((0, .52, 0), (w, 1.0, .85), .1, 2, m=m, color="4a3a78")
            k.lathe([(w * .34, 0), (w * .34, .05), (w * .25, .06), (.08, .0), (.001, .03)], 16, m=m @ move(0, .5, .42) @ rot(x=90), color="b9a9ee")
            k.ball((0, .5, .44), (w * .12, w * .12, .07), 9, 6, m=m, color=GOLD)
    return k


def stages():
    global DETAIL
    reset()
    DETAIL = .9
    obs = []
    make = [("card_%d" % n, lambda n=n: ticket(n), 0) for n in (3, 4, 5, 6)]
    make += [("gate", gate_frame, .5), ("flap", flap, 0), ("dj", dj, .5), ("mainstage", main_stage, .6)]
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
    c = ["58b867", "6cc76d", "49a865"]
    k.capsule((x, 0, z), (x, .9 * s, z), .15 * s, .11 * s, sides=8, cuts=1, color="a5714a")
    lumpy(k, (x, 1.45 * s, z), (.85 * s, .8 * s, .85 * s), c[seed % 3], seed)
    lumpy(k, (x + .38 * s, 1.95 * s, z + .1 * s), (.6 * s, .55 * s, .6 * s), c[(seed + 1) % 3], seed + 5)
    lumpy(k, (x - .4 * s, 1.8 * s, z + .2 * s), (.5 * s, .46 * s, .5 * s), c[(seed + 1) % 3], seed + 9)


def bush(k, x, z, s, seed):
    lumpy(k, (x, .3 * s, z), (.62 * s, .46 * s, .5 * s), "58b867", seed, 10, 6)
    lumpy(k, (x + .45 * s, .22 * s, z + .1), (.42 * s, .34 * s, .38 * s), "74cf73", seed + 3, 10, 6)
    for i in range(5):
        a = rnd.random() * math.tau
        k.ball((x + math.cos(a) * .42 * s, .5 * s + .1 * rnd.random(), z + .2 + math.sin(a) * .22 * s), .07 * s, 6, 4,
               color=["ff9ec7", "ffe27a", "ffffff"][i % 3])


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
    cs = ["ee3b3b", "ffc21c", "2478f0", "ff86c3", "12a06e", "8d4be6"]
    for i, (p, q) in enumerate(zip(pts, pts[1:])):
        k.capsule(p, q, .022, sides=5, cuts=1, color=CREAM)
        u, d = p.lerp(q, .14), p.lerp(q, .86)
        tip = p.lerp(q, .5) - Vector((0, .42, -.05))
        k.add([u, d, tip], [(0, 1, 2)], color=cs[(i + seed) % 6])
        k.ball(p + Vector((0, .03, .02)), .055, 6, 4, color=GOLD, mat=LAMP)


def pole(k, x, z, h):
    k.capsule((x, 0, z), (x, h, z), .07, .055, sides=8, cuts=1, color=CREAM)
    k.ball((x, h + .08, z), .13, 8, 6, color=GOLD)


def stall(k, x, z, a, turn=0):
    m = move(x, 0, z) @ rot(y=turn)
    k.box((0, .42, 0), (1.7, .84, 1.0), .08, 2, m=m, color=CREAM)
    k.box((0, .88, .1), (1.9, .1, 1.2), .04, 1, m=m, color=WOOD)
    for s in (-1, 1):
        k.capsule((.8 * s, .8, .45), (.8 * s, 1.75, .45), .045, sides=6, cuts=1, m=m, color=CREAM)
    for i in range(7):
        c = a if i % 2 == 0 else CREAM
        k.box(((i - 3) * .29, 1.83, .1), (.285, .09, 1.35), .035, 1, m=m @ move(0, 0, 0) @ rot(x=14), color=c)
        k.ball(((i - 3) * .29, 1.62, .79), (.143, .13, .06), 8, 5, m=m, color=c)


def barrier(k, x0, x1, z):
    """Laag dranghek met afgeronde bovenbuis."""
    for y in (.2, .86):
        k.capsule((x0, y, z), (x1, y, z), .055, sides=7, cuts=1, color=CREAM)
    n = max(1, round((x1 - x0) / .3))
    for i in range(n + 1):
        x = x0 + (x1 - x0) * i / n
        k.capsule((x, .05, z), (x, .86, z), .045 if i in (0, n) else .028, sides=5, cuts=1, color=CREAM)


def rope(k, x0, x1, z):
    n = max(1, round((x1 - x0) / 1.7))
    for i in range(n + 1):
        x = x0 + (x1 - x0) * i / n
        k.lathe([(.15, 0), (.13, .06), (.045, .09), (.04, .56), (.001, .57)], 9, m=move(x, 0, z), color=GOLD)
        k.ball((x, .62, z), .085, 8, 5, color=GOLD)
        if i < n:
            x2, last = x + (x1 - x0) / n, Vector((x, .52, z))
            for j in range(1, 6):
                t = j / 5
                q = Vector((x + (x2 - x) * t, .52 - .16 * 4 * t * (1 - t), z))
                k.capsule(last, q, .035, sides=5, cuts=1, color="ff6f91")
                last = q


def scenery():
    k = Model()
    tent(k, -4.4, -16.4, 1.15, "ee4f4f", CREAM)
    tent(k, 4.5, -16.6, 1.2, "5a8df5", CREAM)
    for i, (x, z, s) in enumerate(((-6.6, -13.4, 1.3), (6.7, -13.2, 1.3), (-1.6, -16.4, 1.2), (1.7, -16.8, 1.3), (-7.4, -16.4, 1.5),
                                   (7.4, -16.8, 1.5), (-6.7, -8.4, 1.1), (6.8, -7.9, 1.15), (-7.0, -4.6, 1.1), (7.1, -4.9, 1.1),
                                   (-7.2, 1.2, 1.2), (7.3, .6, 1.2), (-7.4, 5.6, 1.2))):
        tree(k, x, z, s, i)
    for i, (x, z, s) in enumerate(((-5.9, -10.2, .8), (5.9, -10.1, .8), (-5.95, -6.3, .75), (6.0, -6.4, .75), (-6.0, -.9, .8), (6.1, -1.2, .8),
                                   (-6.1, 3.2, .8))):
        bush(k, x, z, s, i)
    for s in (-1, 1):
        pole(k, s * 5.45, -4.3, 2.7)
        pole(k, s * 5.45, -8.7, 2.9)
        bunting(k, (s * 5.45, 2.9, -8.7), (s * 5.45, 2.7, -4.3), .5, 8, 2 + s)
    # Hekken tussen en naast de poortjes, en koorden tussen de rijen.
    for a, b in ((-7.2, -4.75), (-1.85, -1.35), (1.35, 1.85), (4.75, 7.2)):
        barrier(k, a, b, GATE_Z)
    rope(k, 1.25, 5.0, .22)
    rope(k, -5.0, 3.4, 1.75)
    rope(k, -3.4, 5.0, 3.25)
    return k


def decor():
    global DETAIL
    reset()
    DETAIL = .8
    save([scenery().build("decor", ao=.6, ao_dist=1.2, floor=0)], "decor")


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
    ob = model.build(name, ao=0)
    m = material(name, (0, 0, 0), .32, .5)
    at = m.node_tree.nodes.new("ShaderNodeVertexColor")
    at.layer_name = "Col"
    g = m.node_tree.nodes.new("ShaderNodeGamma")
    g.inputs[1].default_value = 2.2
    m.node_tree.links.new(at.outputs[0], g.inputs[0])
    b = m.node_tree.nodes["Principled BSDF"]
    m.node_tree.links.new(g.outputs[0], b.inputs["Base Color"])
    b.inputs["Coat Weight"].default_value = .35
    b.inputs["Coat Roughness"].default_value = .18
    ob.data.materials.append(m)
    return ob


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


def poster():
    """Laadscherm: het feest in avondlicht. Bovenaan ruimte voor de titel, onderaan voor de balk."""
    global DETAIL
    s = reset()
    DETAIL = 1.6
    s.view_settings.exposure = .1
    bpy.ops.mesh.primitive_circle_add(vertices=96, radius=22, fill_type="NGON", rotation=(-math.pi / 2, 0, 0))
    bpy.context.object.data.materials.append(node_ground())
    # Avondlucht van perzik naar diep paars.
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
    e[0].position, e[0].color = .13, (*lin("ffb27d"), 1)
    e[1].position, e[1].color = .62, (*lin("2c1a70"), 1)
    for at, c in ((.21, "ff7fa8"), (.33, "b050d8"), (.46, "5a2fb8")):
        ramp.color_ramp.elements.new(at).color = (*lin(c), 1)
    sky.data.materials.append(m)
    sky.visible_diffuse = sky.visible_glossy = False
    back = move(0, .2, -4.2) @ size(1.0)
    glowing(painted(main_stage(), "podium", "8d4be6"), 1.6).matrix_world = back
    painted(dj(), "dj", "ffffff").matrix_world = back @ move(0, .78, -.2) @ size(1.3)
    #     x     y    z     draai armen kleur
    spots = [(-1.12, .5, 2.6, 14, 1.75, 0), (1.12, .4, 2.6, -14, 1.7, 2), (.0, .1, 4.0, 4, 1.8, 4),
             (-1.62, .0, 4.6, 18, 1.75, 3), (1.62, .1, 4.6, -18, 1.75, 5), (.0, .75, 1.2, 0, 1.6, 1),
             (-2.15, .3, .7, 14, 1.7, 5), (2.15, .1, .7, -14, 1.7, 3), (-1.1, .1, -.3, 6, 1.5, 2), (1.1, .35, -.3, -8, 1.7, 0)]
    for i, (x, y, z, t, up, kind) in enumerate(spots):
        painted(cheer(person(kind), up), "p%d" % i, KINDS[kind], SKINS[(i * 5 + 1) % 6], HAIRS[(i * 5 + 1) % 6]) \
            .matrix_world = move(x, y, z) @ rot(y=t) @ size(1.12)
    k = Model()
    tent(k, -5.0, -8.4, 1.3, "ee4f4f", CREAM)
    tent(k, 5.2, -9.0, 1.4, "5a8df5", CREAM)
    for i, (x, z, q) in enumerate(((-4.6, -3.0, 1.1), (4.7, -3.2, 1.15), (-7.2, -6, 1.5), (7.4, -6.6, 1.5), (-1.8, -11, 1.3), (1.9, -11.6, 1.4), (-3.9, 2.4, .8), (4.0, 2.2, .8))):
        tree(k, x, z, q, i)
    bush(k, -3.5, 1.0, .9, 2)
    bush(k, 3.6, .9, .9, 5)
    bunting(k, (-5.2, 6.2, -1.6), (0, 6.9, -3.4), .7, 11)
    bunting(k, (0, 6.9, -3.4), (5.2, 6.2, -1.6), .7, 11, 3)
    glowing(painted(k, "decor", "ffffff"), 4)
    light_world(top=(.42, .3, .95), side=(.95, .5, .75), low=(.45, .3, .6), power=.55)
    sun((-.4, .62, .68), 2.3, 10, (1, .86, .74))
    lamp((-5, 5, -3), (0, .8, 3), "ff5fb0", 420, 2)
    lamp((5, 5, -3), (0, .8, 3), "5f9cff", 420, 2)
    lamp((0, 6.5, 1), (0, 1.5, -4), "ffd9a0", 260, 3)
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
    s.render.filepath = os.path.join(os.path.dirname(OUT), "..", "web", "poster.jpg")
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
            light_world(top=(.75, .74, .8), side=(.5, .47, .78), low=(.42, .26, .5))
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
    r.color_ramp.elements[0].position = .42
    r.color_ramp.elements[1].position = .56
    r.color_ramp.elements[0].color = (*lin("74cf78"), 1)
    r.color_ramp.elements[1].color = (*lin("86d983"), 1)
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


GW, GH, GZ = 16.0, 32.0, -1.0       # maat en midden van de grondtextuur


def ground():
    s = reset()
    bpy.ops.mesh.primitive_plane_add(size=120, rotation=(-math.pi / 2, 0, 0))
    bpy.context.object.data.materials.append(node_ground())
    curb = material("stoeprand", lin("fff6ea"), .8, .2)
    path = material("pad", lin("c9c6f2"), .85, .15)
    tile = material("tegel", lin("d3d0f7"), .85, .15)
    floor_a = material("dansvloer", lin("f3b7dc"), .8, .2)
    floor_b = material("straal", lin("fbcbe6"), .8, .2)
    mark = material("merk", lin("ffffff"), .7, .2)

    def bed(x0, x1, z0, z1, rad, m, y, grow=0):
        plate(None, x1 - x0 + grow, z1 - z0 + grow, (x0 + x1) / 2, (z0 + z1) / 2, rad + grow / 2, y, m)
    # Nooit twee platen op dezelfde hoogte: dat geeft zwarte vlekken.
    # Festivalveld, wachtplein, en de strook waar de rij het beeld in komt.
    for i, (area, m) in enumerate((((-5.1, 5.1, -11.9, -2.3, 1.2), floor_a), ((-5.35, 5.35, -2.75, 4.85, 1.0), path), ((0, 20, 3.2, 4.85, .5), path))):
        bed(*area, curb, .045 + .001 * i, .36)
        bed(*area, m, .06 + .002 * i)
    # Stralen vanaf het podium, precies tot de rand van het veld.
    cx, cz = 0, -11.4
    rays = Model()
    n = 15
    for i in range(0, n, 2):
        pts = [(cx, cz)]
        for j in range(7):
            a = math.pi * (i + j / 6) / n
            dx, dz = math.cos(a), max(math.sin(a), 1e-4)
            t = min(4.95 / max(abs(dx), 1e-6), (-2.95 - cz) / dz)
            pts.append((cx + dx * t, cz + dz * t))
        rays.add([(x, .0632, z) for x, z in pts], [tuple(range(len(pts)))])
    rays.build("stralen", ao=0).data.materials.append(floor_b)
    tiles = Model()
    for i in range(8):
        for j in range(5):
            if rnd.random() < .5:
                slab(tiles, 1.2, 1.36, -.1, .0665, .16, .003, n=3, m=move((i - 3.5) * 1.28, 0, -1.7 + j * 1.44 + (0 if i % 2 else .3)))
    tiles.build("tegels", ao=0).data.materials.append(tile)
    # Pijlen naar de poortjes.
    arrows = Model()
    for x in (-GATE_X, 0, GATE_X):
        for j in range(2):
            z = GATE_Z + 1.0 + j * .42
            arrows.add([(x + dx, .071, z + dz) for dx, dz in ((0, -.2), (.42, .12), (.42, .3), (0, -.02), (-.42, .3), (-.42, .12))],
                       [(0, 1, 2, 3), (0, 3, 4, 5)])
    arrows.build("pijlen", ao=0).data.materials.append(mark)
    # Bloemen en graspolletjes.
    pol = Model()
    for i in range(520):
        x, z = rnd.uniform(-10, 10), rnd.uniform(-20, 18)
        if (abs(x) < 5.7 and -12.3 < z < 5.2) or (x > 0 and 2.9 < z < 5.2):
            continue
        c = rnd.choice(["ffffff", "ffe27a", "ff9ec7"])
        if i % 3 == 0:
            for j in range(4):
                a = math.tau * j / 4
                pol.ball((x + math.cos(a) * .07, .05, z + math.sin(a) * .07), (.055, .03, .055), 6, 4, color=c)
        else:
            for j in (-1, 0, 1):
                pol.capsule((x + j * .06, 0, z), (x + j * .13, .2, z), .025, .008, sides=5, cuts=1, color="6cc265")
    decor_ob = scenery().build("decor", ao=0)
    extra = [main_stage().build("podium", ao=0)]
    extra[0].matrix_world = move(0, 0, STAGE_Z)
    for x in (-GATE_X, 0, GATE_X):
        extra.append(gate_frame().build("poort", ao=0))
        extra[-1].matrix_world = move(x, 0, GATE_Z)
    for ob in (decor_ob, *extra):
        ob.visible_camera = False
    for ob in (pol.build("pol", ao=0), decor_ob, *extra):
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
    cam_top(GW, GH, (0, GZ))
    s.render.resolution_x, s.render.resolution_y = 1536, 3072
    s.cycles.samples = 14
    s.cycles.use_denoising = True
    s.render.filepath = os.path.join(OUT, "ground.png")
    bpy.ops.render.render(write_still=True)
    # Als WebP: veel kleiner dan PNG.
    s.render.image_settings.file_format = "PNG"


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


# --- proef: drie puzzels ------------------------------------------------------------------
# Maten gelijk aan TrialBoard in proto/trial_board.gd.
SHOW_Z = -35.0
LW, LH, LZ = 14.0, 54.0, -14.0


def trial_scenery():
    k = Model()
    for i, (x, z, s) in enumerate(((-6.3, -13.6, 1.0), (6.4, -13.2, 1.05), (-3.6, -14.6, .8), (3.7, -14.8, .85), (-6.6, -7.5, 1.0), (6.7, -6.8, 1.0),
                                   (-6.5, -.5, .95), (6.6, .2, .95), (-6.7, 5.0, 1.0), (6.7, 5.6, 1.0),
                                   (-6.4, -18.5, 1.1), (6.5, -18.9, 1.1), (-6.7, -23.5, 1.1), (6.7, -24, 1.15), (-6.6, -29, 1.1), (6.7, -29.5, 1.1),
                                   (-6.6, -36.6, 1.3), (6.7, -36.2, 1.3), (-1.8, -39.5, 1.2), (1.9, -39.8, 1.2))):
        tree(k, x, z, s, i)
    for i, (x, z, s) in enumerate(((-5.7, -10.6, .65), (5.7, -10.0, .7), (-5.6, -3.6, .6), (5.7, -3.2, .6), (-2.4, -13.0, .6), (2.5, -12.9, .6),
                                   (-5.8, -21, .7), (5.8, -26.5, .7))):
        bush(k, x, z, s, i)
    tent(k, -4.5, -39.6, 1.15, "ee4f4f", CREAM)
    tent(k, 4.6, -39.8, 1.2, "5a8df5", CREAM)
    for s in (-1, 1):
        pole(k, s * 1.75, -12.3, 2.0)
        pole(k, s * 5.5, -20.0, 2.7)
        pole(k, s * 5.5, -26.0, 2.7)
        bunting(k, (s * 5.5, 2.7, -20.0), (s * 5.5, 2.7, -26.0), .5, 10, 2 + s)
    bunting(k, (-1.75, 2.0, -12.3), (1.75, 2.0, -12.3), .3, 6)
    return k


def trial():
    global DETAIL
    reset()
    DETAIL = .8
    save([trial_scenery().build("trial_decor", ao=.6, ao_dist=1.2, floor=0)], "../../proto/trial")


def trial_ground():
    s = reset()
    bpy.ops.mesh.primitive_plane_add(size=160, rotation=(-math.pi / 2, 0, 0))
    bpy.context.object.data.materials.append(node_ground())
    curb = material("stoeprand", lin("fff6ea"), .8, .2)
    path = material("pad", lin("c3bff0"), .85, .15)
    floor_a = material("dansvloer", lin("f3b7dc"), .8, .2)
    floor_b = material("straal", lin("fbcbe6"), .8, .2)

    def bed(x, z, bw, bd, rad, m, y):
        plate(None, bw, bd, x, z, rad, y, m)
    # Weg naar het podium en het veld daar.
    bed(0, -13.7, 2.9, 12.0, .3, curb, .044)
    bed(0, -13.7, 2.56, 12.0, .2, path, .058)
    bed(0, -27.0, 10.4, 18.6, 1.2, curb, .046)
    bed(0, -27.0, 10.06, 18.26, 1.05, floor_a, .062)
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
        if (abs(x) < 5.3 and -11 < z < 11) or (abs(x) < 1.8 and -20 < z < -11) or (abs(x) < 5.5 and -37 < z < -17.4):
            continue
        c = rnd.choice(["ffffff", "ffe27a", "ff9ec7"])
        if i % 3 == 0:
            for j in range(4):
                a = math.tau * j / 4
                pol.ball((x + math.cos(a) * .07, .05, z + math.sin(a) * .07), (.055, .03, .055), 6, 4, color=c)
        else:
            for j in (-1, 0, 1):
                pol.capsule((x + j * .06, 0, z), (x + j * .13, .2, z), .025, .008, sides=5, cuts=1, color="6cc265")
    stage_ob = main_stage().build("podium", ao=0)
    stage_ob.matrix_world = move(0, 0, SHOW_Z)
    ground_shot(pol, [trial_scenery().build("decor", ao=0), stage_ob], LW, LH, LZ, (1062, 4096), "../../proto/trial_ground")


STEPS = {"light": light, "people": people, "stage": stages, "decor": decor, "ground": ground, "shadows": shadows, "poster": poster, "runner": runner, "trial": trial, "trialground": trial_ground}
args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else list(STEPS)
for a in args:
    STEPS[a]()
