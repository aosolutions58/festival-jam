class_name MeshKit
extends RefCounted
## Eenvoudige hulpvormen in code (wachtplek, uitlegpijl). De rest komt uit Blender.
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
