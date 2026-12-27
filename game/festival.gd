class_name Festival
extends Node3D
## Attracties die de speler met munten koopt. Ze staan rond het podium: op het beginscherm en na elke winst.

# prijs, plek (het podium staat op z = -35)
const ITEMS := [
	{"price": 100, "at": Vector3(0, 0, -35)},        # lampjes
	{"price": 250, "at": Vector3(-4.95, .06, -29.3)},  # ijskraam
	{"price": 400, "at": Vector3(4.95, .06, -29.3)},   # popcorn
	{"price": 650, "at": Vector3(0, .06, -32.3)},    # ballonnen, aan twee kanten
	{"price": 1000, "at": Vector3(-3.7, .06, -21.6)}, # vuurwerk
	{"price": 1500, "at": Vector3(-2.9, 3.3, -41)},   # luchtballon
	{"price": 2500, "at": Vector3(3.0, 1.3, -42.5)},   # reuzenrad
	{"price": 4000, "at": Vector3(0, 0, -35)},       # gouden podium
]
const PER_WIN := 1                       # extra munten per attractie bij elk nieuw level
const BURSTS := 3

var built := {}
var lively := false                      # in beeld: vuurwerk mag
var board: Board
var _nodes := {}
var _paint := Art.toy()
var _ring: Node3D
var _cabins: Array[Node3D] = []
var _clock := 0.0
var _next_shot := 1.0
var _shots: Array[CPUParticles3D] = []
var _shot := 0


static func icon(i: int) -> AtlasTexture:
	var t := AtlasTexture.new()
	t.atlas = preload("res://game/art/fest_icons.png")
	t.region = Rect2(i % 4 * 224, i / 4 * 224, 224, 224)
	return t


## De goedkoopste die er nog niet staat, of -1.
func next() -> int:
	for i in ITEMS.size():
		if not built.has(i):
			return i
	return -1


func show_all() -> void:
	for i: int in built:
		if not _nodes.has(i):
			_place(i)


## Net gekocht: valt uit de lucht en veert na.
func build(i: int) -> void:
	built[i] = true
	_place(i)
	var n: Node3D = _nodes[i]
	var at := n.position
	n.position = at + Vector3(0, 9, 0)
	n.scale = Vector3(.8, 1.25, .8)
	board.stay_busy(4.0)
	var tw := n.create_tween()
	tw.tween_interval(.35)
	tw.tween_property(n, "position", at, .45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		Sound.play("win")
		Sound.buzz(45)
		for x: float in [-1.2, 0.0, 1.2]:
			board.confetti.burst(at + Vector3(x, 1.0, 1.0)))
	tw.tween_property(n, "scale", Vector3(1.2, .75, 1.2), .08)
	tw.tween_property(n, "scale", Vector3.ONE, .5).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _part(on: Node3D, mesh: String, at := Vector3.ZERO, paint := _paint) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = Art.mesh(mesh)
	m.material_override = paint
	m.position = at
	on.add_child(m)
	return m


func _place(i: int) -> void:
	var n := Node3D.new()
	n.position = ITEMS[i].at
	add_child(n)
	_nodes[i] = n
	match i:
		0:
			_part(n, "fest_lights")
		1:
			_part(n, "fest_ice").rotation.y = .3
		2:
			_part(n, "fest_popcorn").rotation.y = -.3
		3:
			for x: float in [-4.75, 4.75]:
				_part(n, "fest_balloons", Vector3(x, 0, 0))
		4:
			_part(n, "fest_rockets").rotation.y = .3
			_make_shots()
		5:
			_part(n, "fest_balloon")
		6:
			_part(n, "fest_legs")
			_ring = _part(n, "fest_ring", Vector3(0, 3, 0))
			for c in 8:
				_cabins.append(_part(n, "fest_cabin", Vector3.ZERO, Art.toy(Palette.KINDS[c % 6])))
		7:
			_part(n, "fest_gold")


func _make_shots() -> void:
	var spark := SphereMesh.new()
	spark.radius = .12
	spark.height = .24
	spark.radial_segments = 6
	spark.rings = 3
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED      # zelfde soort als de confetti: al klaargezet, dus geen hapering
	spark.material = m
	var fade := Curve.new()
	fade.add_point(Vector2(0, 1))
	fade.add_point(Vector2(.5, .8))
	fade.add_point(Vector2(1, 0))
	for i in BURSTS:
		var p := CPUParticles3D.new()
		p.mesh = spark
		p.emitting = false
		p.one_shot = true
		p.explosiveness = 1.0
		p.amount = 36
		p.lifetime = 1.3
		p.spread = 180.0
		p.initial_velocity_min = 2.6
		p.initial_velocity_max = 3.4
		p.damping_min = 1.6
		p.damping_max = 2.0
		p.gravity = Vector3(0, -1.6, 0)
		p.scale_amount_curve = fade
		add_child(p)
		_shots.append(p)


func _process(delta: float) -> void:
	if not lively:
		return
	delta = minf(delta, .05)
	_clock += delta
	_paint.set_shader_parameter("glow", .7 + .3 * absf(sin(_clock * Person.BEAT * .5)))
	if _nodes.has(3):
		for c: Node3D in _nodes[3].get_children():
			c.rotation.z = sin(_clock * 1.3 + c.position.x) * .07
	if _nodes.has(5):
		var b: Node3D = _nodes[5].get_child(0)
		b.position = Vector3(sin(_clock * .35) * .5, sin(_clock * .8) * .22, 0)
		b.rotation.z = sin(_clock * .35 + 1.0) * .05
	if _ring:
		_ring.rotation.z = -_clock * .35
		for i in _cabins.size():
			var a := TAU * i / 8.0 - _clock * .35
			_cabins[i].position = Vector3(cos(a) * 2.35, 3.0 + sin(a) * 2.35, 0)
			_cabins[i].rotation.z = sin(_clock * 1.6 + i) * .08
	if _shots.is_empty():
		return
	_next_shot -= delta
	if _next_shot <= 0.0:
		_next_shot = randf_range(.9, 2.0)
		var p := _shots[_shot]
		_shot = (_shot + 1) % BURSTS
		p.position = Vector3(randf_range(-4.2, 4.2), randf_range(4.8, 6.6), -40)
		p.color = [Color("ffd23a"), Color("ff5fa8"), Color("fff8ea"), Color("ff5a4a"), Color("8a4bff")].pick_random()
		p.restart()
