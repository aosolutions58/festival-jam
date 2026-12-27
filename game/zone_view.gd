class_name ZoneView
extends Node3D
## Eén keuzekaart: eerst in de stapel onderaan, daarna als bord op een poortje.
## De stippen tellen af: wit = nog plaats.

signal left

static var _cache := {}

var kind := 0
var size := 0
var gate: Gate
var gate_x := 0.0
var passed := 0
var ready_for_people := false

var _mat: ShaderMaterial
var _tween: Tween
var _fade := 0.0
var _home := Transform3D.IDENTITY
var _home_scale := 1.0


static func cached(key: String, make: Callable) -> Mesh:
	if not _cache.has(key):
		_cache[key] = make.call()
	return _cache[key]


func setup(zone: Vector2i) -> void:
	kind = zone.x
	size = zone.y
	_mat = Art.toy(Palette.KINDS[kind])
	_add("card_%d" % size)


func _add(mesh_name: String) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = Art.mesh(mesh_name)
	m.material_override = _mat
	add_child(m)
	return m


func _fresh_tween() -> Tween:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	return _tween


func _set_fade(v: float) -> void:
	_fade = v
	_mat.set_shader_parameter("fade", v)


## In de stapel; depth 0 = vooraan en te kiezen. where = plek plus stand, zonder schaal.
func queue_at(where: Transform3D, size_now: float, depth: int, delay := 0.0, from_nothing := false) -> void:
	_home = where
	_home_scale = size_now
	rotation = where.basis.get_euler()
	if from_nothing:
		position = where.origin
		scale = Vector3.ONE * .001
	var tw := _fresh_tween().set_parallel()
	tw.tween_property(self, "position", where.origin, .3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(delay)
	tw.tween_property(self, "scale", Vector3.ONE * size_now, .3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(delay)
	tw.tween_method(_set_fade, _fade, 0.0 if depth == 0 else (.3 if depth < 9 else .5), .2).set_delay(delay)


## Ligt er iets op? Dan is de kaart donker.
func shade(on: bool) -> void:
	create_tween().tween_method(func(v: float) -> void: _mat.set_shader_parameter("shade", v), float(not on), float(on), .2)


## Directe reactie op de vinger, ook als het poortje nog even bezet is.
func press() -> void:
	_set_fade(0.0)
	# Meteen los van de stapel, zodat de volgende kaart eronder kan schuiven.
	position += (_home.basis.z * 1.2 + _home.basis.y * .5) * _home_scale
	var tw := _fresh_tween()
	tw.tween_property(self, "scale", Vector3.ONE * _home_scale * .88, .045).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "scale", Vector3.ONE * _home_scale * 1.06, .1).set_trans(Tween.TRANS_SINE)
	var flash := create_tween()
	flash.tween_method(func(v: float) -> void: _mat.set_shader_parameter("flash", v), .25, 0.0, .2)


## Springt van de stapel naar het poortje.
func fly_to(target: Gate) -> void:
	gate = target
	gate_x = target.position.x
	var from := position
	var to := target.position + Gate.BOARD * target.base
	var lift := Vector3(0, 3.2, 1.0)
	var tilt := rotation.x
	var skew := rotation.z
	var size_from := _home_scale
	var tw := _fresh_tween()
	tw.tween_property(self, "scale", Vector3.ONE * _home_scale * .88, .045)
	tw.tween_method(func(t: float) -> void:
		position = from.bezier_interpolate(from.lerp(to, .3) + lift, to + lift * .6, to, t)
		rotation = Vector3(lerpf(tilt, deg_to_rad(Gate.BOARD_TILT), t), 0, skew * (1.0 - t) + sin(t * PI) * clampf(from.x - to.x, -1, 1) * .22)
		scale = Vector3.ONE * lerpf(size_from, Gate.BOARD_SIZE, t), 0.0, 1.0, .27) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func() -> void:
		ready_for_people = true
		gate.open(kind))
	tw.tween_property(self, "scale", Vector3(1.12, .84, 1.0) * Gate.BOARD_SIZE, .05)
	tw.tween_property(self, "scale", Vector3.ONE * Gate.BOARD_SIZE, .22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Kan nu niet: even nee schudden.
func refuse() -> void:
	var tw := create_tween()
	for angle: float in [.1, -.1, .06, 0.0]:
		tw.tween_property(self, "rotation:z", angle, .05).set_trans(Tween.TRANS_SINE)


## Er loopt iemand door het poortje: één stip minder.
func pass_one() -> void:
	passed += 1
	_mat.set_shader_parameter("gone", passed)
	gate.nudge()
	var tw := _fresh_tween()
	tw.tween_property(self, "scale", Vector3.ONE * Gate.BOARD_SIZE * 1.09, .04)
	tw.tween_property(self, "scale", Vector3.ONE * Gate.BOARD_SIZE, .16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func is_full() -> bool:
	return passed >= size


## Alles binnen: de kaart draait om en verdwijnt, het poortje is meteen weer vrij.
func finish() -> void:
	var tw := _fresh_tween()
	tw.tween_property(self, "scale", Vector3.ONE * Gate.BOARD_SIZE * 1.22, .1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		gate.close()
		left.emit())
	tw.tween_property(self, "scale", Vector3.ONE * .001, .16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(self, "rotation:z", 1.2, .16)
	tw.tween_callback(hide)
