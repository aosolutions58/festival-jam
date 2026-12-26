class_name MeshKit
extends RefCounted
## Bouwt alle 3D-vormen in code. Eén MeshKit = één mesh = één tekenopdracht.
## COLOR = vaste kleur. UV.x = lichaamsdeel, UV.y = materiaal.

enum Mat { FIXED, TINT, SKIN, LIGHT, PALE }

var st := SurfaceTool.new()
var color := Color.WHITE
var mat := Mat.FIXED
var limb := 0


func _init() -> void:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)


func use(m: Mat, c := Color.WHITE, l := 0) -> MeshKit:
	mat = m
	color = c
	limb = l
	return self


func build() -> ArrayMesh:
	st.index()
	return st.commit()


func _tri(v: Array, n: Array) -> void:
	# Godot tekent de kant waar de hoekpunten met de klok mee gaan.
	var facing: Vector3 = (v[1] - v[0]).cross(v[2] - v[0])
	var order := [0, 2, 1] if facing.dot(n[0] + n[1] + n[2]) > 0.0 else [0, 1, 2]
	for i: int in order:
		st.set_color(color)
		st.set_uv(Vector2(limb, mat))
		st.set_normal(n[i])
		st.add_vertex(v[i])


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, na: Vector3, nb: Vector3, nc: Vector3, nd: Vector3) -> void:
	_tri([a, b, c], [na, nb, nc])
	_tri([a, c, d], [na, nc, nd])


## Omwentelingslichaam: profile = [(straal, hoogte), ...] van onder naar boven.
func lathe(profile: Array, x := Transform3D.IDENTITY, sides := 14) -> MeshKit:
	var normals: Array = []
	for i in profile.size():
		var d: Vector2 = profile[mini(i + 1, profile.size() - 1)] - profile[maxi(i - 1, 0)]
		normals.append(Vector2(d.y, -d.x).normalized())
	var nb := x.basis.inverse().transposed()
	for i in profile.size() - 1:
		for s in sides:
			var out: Array = []
			var ns: Array = []
			for k: Array in [[i, s], [i, s + 1], [i + 1, s + 1], [i + 1, s]]:
				var a: float = TAU * k[1] / sides
				var dir := Vector3(sin(a), 0, cos(a))
				var p: Vector2 = profile[k[0]]
				var n: Vector2 = normals[k[0]]
				out.append(x * (dir * p.x + Vector3.UP * p.y))
				ns.append((nb * (dir * n.x + Vector3.UP * n.y)).normalized())
			_quad(out[0], out[1], out[2], out[3], ns[0], ns[1], ns[2], ns[3])
	return self


func ball(centre: Vector3, r: Vector3, rings := 8, sides := 14) -> MeshKit:
	var prof: Array = []
	for i in rings + 1:
		var a := PI * i / rings - PI / 2
		prof.append(Vector2(maxf(cos(a), 0.001), sin(a)))
	return lathe(prof, Transform3D(Basis.from_scale(r), centre), sides)


func capsule(a: Vector3, b: Vector3, r: float) -> MeshKit:
	var up := (b - a).normalized()
	var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD).normalized()
	var len := (b - a).length()
	return lathe([Vector2(.001, -r), Vector2(r * .7, -r * .7), Vector2(r, 0), Vector2(r, len),
		Vector2(r * .7, len + r * .7), Vector2(.001, len + r)],
		Transform3D(Basis(side, up, side.cross(up)), a), 8)


## Vlakke vorm met dikte `h` en afgeronde bovenrand. Vorm ligt in XY, dikte langs Z.
func prism(poly: PackedVector2Array, h: float, bevel: float, x := Transform3D.IDENTITY, both := false) -> MeshKit:
	var n := poly.size()
	if Geometry2D.is_polygon_clockwise(poly):
		poly.reverse()
	var outs := PackedVector2Array()
	for i in n:
		var d := (poly[(i + 1) % n] - poly[i - 1]).normalized()
		outs.append(Vector2(d.y, -d.x))
	var rings: Array = []  # [inzet, z, normaal-z]
	if both:
		rings = [[bevel, 0.0, -1.0], [0.0, bevel, 0.0], [0.0, h - bevel, 0.0], [bevel, h, 1.0]]
	else:
		rings = [[0.0, 0.0, 0.0]]
	if not both:
		for i in 4:
			var a := PI / 2 * i / 3.0
			rings.append([bevel * (1 - cos(a)), h - bevel + bevel * sin(a), sin(a)])
	for r in rings.size() - 1:
		for i in n:
			var v: Array = []
			var ns: Array = []
			for k: Array in [[r, i], [r, (i + 1) % n], [r + 1, (i + 1) % n], [r + 1, i]]:
				var ring: Array = rings[k[0]]
				var p: Vector2 = poly[k[1]] - outs[k[1]] * ring[0]
				var o: Vector2 = outs[k[1]] * sqrt(1.0 - ring[2] * ring[2])
				v.append(x * Vector3(p.x, p.y, ring[1]))
				ns.append((x.basis * Vector3(o.x, o.y, ring[2])).normalized())
			_quad(v[0], v[1], v[2], v[3], ns[0], ns[1], ns[2], ns[3])
	_cap(poly, outs, bevel, h, 1.0, x)
	if both:
		_cap(poly, outs, bevel, 0.0, -1.0, x)
	return self


func _cap(poly: PackedVector2Array, outs: PackedVector2Array, inset: float, z: float, nz: float, x: Transform3D) -> void:
	var p := PackedVector2Array()
	for i in poly.size():
		p.append(poly[i] - outs[i] * inset)
	# Driehoeken uit de oorspronkelijke omtrek: de ingezette kan zichzelf snijden (hart).
	var idx := Geometry2D.triangulate_polygon(poly)
	var normal := (x.basis * Vector3(0, 0, nz)).normalized()
	for i in range(0, idx.size(), 3):
		var v: Array = []
		for k in 3:
			v.append(x * Vector3(p[idx[i + k]].x, p[idx[i + k]].y, z))
		_tri(v, [normal, normal, normal])


## Legt een XY-vorm plat op de grond (dikte omhoog).
static func flat(at := Vector3.ZERO) -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP), at)


static func tilted(at: Vector3, degrees: float, size := 1.0) -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, -deg_to_rad(degrees)).scaled(Vector3.ONE * size), at)


static func person(kind: int) -> ArrayMesh:
	var k := MeshKit.new()
	var ink := Palette.INK
	for side in [-1, 1]:
		var l := 3 if side < 0 else 4
		k.use(Mat.FIXED, ink, l).capsule(Vector3(.1 * side, .09, .02), Vector3(.1 * side, .24, 0), .085)
		var a := 1 if side < 0 else 2
		k.use(Mat.TINT, ink, a).capsule(Vector3(.23 * side, .6, 0), Vector3(.32 * side, .4, .03), .07)
		k.use(Mat.SKIN, ink, a).ball(Vector3(.34 * side, .34, .04), Vector3.ONE * .078, 5, 8)
	k.use(Mat.TINT).lathe([Vector2(.001, .16), Vector2(.2, .17), Vector2(.275, .26), Vector2(.28, .38),
		Vector2(.23, .56), Vector2(.15, .7), Vector2(.001, .74)])
	k.use(Mat.SKIN).ball(Vector3(0, .9, 0), Vector3(.265, .25, .25), 9, 16)
	# Hoofd kijkt omhoog naar de speler, anders zie je van boven alleen mutsen.
	var h := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-34)), Vector3(0, .9, 0))
	for side in [-1, 1]:
		k.use(Mat.FIXED, ink).ball(h * Vector3(.095 * side, 0, .235), Vector3(.04, .05, .04), 5, 8)
	k.use(Mat.TINT).lathe([Vector2(.272, .06), Vector2(.262, .13), Vector2(.215, .2), Vector2(.12, .25),
		Vector2(.001, .27)], h, 16)
	# Het symbool op de muts, schuin naar de camera zodat het altijd leesbaar is.
	var s := Palette.shape(kind)
	k.use(Mat.FIXED, Palette.CREAM).prism(Palette.grow(s, .3), .3, .08, tilted(Vector3(0, 1.29, -.12), 46, .2), true)
	k.use(Mat.TINT).prism(s, .52, .08, tilted(Vector3(0, 1.273, -.142), 46, .2), true)
	return k.build()


const ZONE_W := 2.86
const ZONE_D := 2.05
const FLOOR_Y := 0.3

static func spots(count: int) -> Array:
	var back := count / 2
	var front := count - back
	if count == 3:
		return _row(3, 0.12)
	return _row(back, -0.3) + _row(front, 0.5)


static func _row(n: int, z: float) -> Array:
	var out: Array = []
	for i in n:
		out.append(Vector3((i - (n - 1) / 2.0) * .84, FLOOR_Y, z))
	return out


static func zone(kind: int, count: int) -> ArrayMesh:
	var k := MeshKit.new()
	k.use(Mat.TINT).prism(Palette.round_rect(ZONE_W, ZONE_D, .34), .27, .08, flat())
	k.use(Mat.PALE).prism(Palette.round_rect(ZONE_W - .22, ZONE_D - .22, .26), .05, .02, flat(Vector3(0, .25, 0)))
	for p: Vector3 in spots(count):
		k.use(Mat.TINT).prism(Palette.round_rect(.6, .52, .25), .02, .005, flat(Vector3(p.x, .29, p.z)))
	# Achterwand met boog, lampjes en het grote symbool.
	var wall := PackedVector2Array([Vector2(-1.3, 0), Vector2(1.3, 0), Vector2(1.3, .75)])
	for i in range(1, 12):
		var a := PI * i / 12.0
		wall.append(Vector2(cos(a) * 1.3, .75 + sin(a) * .85))
	wall.append(Vector2(-1.3, .75))
	var at := Vector3(0, .2, -ZONE_D / 2 + .1)
	k.use(Mat.TINT).prism(wall, .2, .06, Transform3D(Basis(Vector3.RIGHT, -.12), at))
	for i in 9:
		var a := PI * (i + .5) / 9.0
		k.use(Mat.LIGHT).ball(at + Vector3(cos(a) * 1.16, .72 + sin(a) * .74, .12), Vector3.ONE * .075, 5, 8)
	var s := Palette.shape(kind)
	k.use(Mat.FIXED, Palette.CREAM).prism(s, .3, .08, tilted(at + Vector3(0, .82, .2), 22, .6))
	return k.build()


static func fence() -> ArrayMesh:
	var k := MeshKit.new()
	for i in 5:
		k.use(Mat.FIXED, Palette.CREAM).capsule(Vector3((i - 2) * .64, 0, 0), Vector3((i - 2) * .64, .5, 0), .06)
	for y in [.2, .42]:
		k.use(Mat.TINT).capsule(Vector3(-1.32, y, .02), Vector3(1.32, y, .02), .055)
	return k.build()


static func disc(r: float) -> ArrayMesh:
	return MeshKit.new().use(Mat.TINT).prism(Palette.round_rect(r * 2, r * 1.8, r * .85), .05, .02, flat()).build()


## Pijl die naar beneden wijst, voor de uitleg zonder tekst.
static func arrow() -> ArrayMesh:
	var p := PackedVector2Array([Vector2(0, -.7), Vector2(.62, 0), Vector2(.26, 0), Vector2(.26, .7),
		Vector2(-.26, .7), Vector2(-.26, 0), Vector2(-.62, 0)])
	var k := MeshKit.new()
	k.use(Mat.FIXED, Palette.CREAM).prism(Palette.grow(p, .22), .16, .05, tilted(Vector3.ZERO, 38))
	k.use(Mat.FIXED, Palette.INK).prism(Palette.grow(p, .08), .22, .05, tilted(Vector3.ZERO, 38))
	return k.build()


static func ribbon(points: PackedVector3Array, width: float, length: float) -> ArrayMesh:
	var k := MeshKit.new()
	k.use(Mat.FIXED, Palette.PATH)
	for i in range(0, mini(points.size() - 3, int(length / Crowd.PATH_STEP)), 2):
		var a := points[i]
		var b := points[i + 2]
		var da := _side(points, i) * width / 2
		var db := _side(points, i + 2) * width / 2
		k._quad(a - da, a + da, b + db, b - db, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP)
	return k.build()


static func _side(points: PackedVector3Array, i: int) -> Vector3:
	var d := points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]
	return d.cross(Vector3.UP).normalized()
