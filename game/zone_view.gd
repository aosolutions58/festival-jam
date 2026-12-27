class_name ZoneView
extends Node3D
## Eén festivalvak: een feestwagen. Klein in de stapel, groot op zijn plek op straat.

signal left

const SMALL := 0.66          # schaal in de stapel

static var _cache := {}

var kind := 0
var seats: Array = []
var arrived := 0
var ready_for_people := false
var gone := false
var base := Vector3.ZERO

var _mat: ShaderMaterial
var _tween: Tween
var _fade := 0.0


static func cached(key: String, make: Callable) -> Mesh:
	if not _cache.has(key):
		_cache[key] = make.call()
	return _cache[key]


func setup(zone: Vector2i) -> void:
	kind = zone.x
	seats = Art.seats(zone.y)
	_mat = Art.toy(Palette.KINDS[kind])
	_add("float_%d" % zone.y)
	_add("symbol_%d" % kind).transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-10)), Vector3(0, 0, -Art.FLOAT_D / 2 + .26)) \
		* Transform3D(Basis.from_scale(Vector3.ONE * .62), Vector3(0, 1.74, .42))
	var shade := Art.shadow(preload("res://game/art/shadow_float.png"), 6.0)
	shade.position.y = Art.GROUND_Y + .01
	add_child(shade)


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


## In de stapel; depth 0 = vooraan en te kiezen.
func queue_at(target: Vector3, depth: int, delay := 0.0, from_nothing := false) -> void:
	base = target
	var size := Vector3.ONE * (SMALL if depth == 0 else SMALL * .93)
	if from_nothing:
		position = target
		scale = Vector3.ONE * .001
	var tw := _fresh_tween().set_parallel()
	tw.tween_property(self, "position", target, .32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(delay)
	tw.tween_property(self, "scale", size, .32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(delay)
	tw.tween_method(_set_fade, _fade, 0.0 if depth == 0 else .26, .2).set_delay(delay)


## Directe reactie op de vinger.
func press() -> void:
	var tw := _fresh_tween()
	tw.tween_property(self, "scale", Vector3(1.1, .8, 1.1) * SMALL, .05).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "scale", Vector3(.97, 1.1, .97) * SMALL, .08).set_trans(Tween.TRANS_SINE)
	tw.tween_property(self, "scale", Vector3.ONE * SMALL, .12).set_trans(Tween.TRANS_SINE)
	var flash := create_tween()
	flash.tween_method(func(v: float) -> void: _mat.set_shader_parameter("flash", v), .2, 0.0, .2)


## Rijdt vanuit de stapel naar zijn plek en groeit onderweg.
func drive_in(target: Vector3) -> void:
	var from := position
	base = target
	_set_fade(0.0)
	var a := Vector3(from.x, 0, from.z + 1.5)
	var b := Vector3(target.x, 0, target.z - 1.7)
	var lean := clampf((target.x - from.x) * .22, -.6, .6)
	var tw := _fresh_tween()
	tw.tween_method(func(t: float) -> void:
		position = from.bezier_interpolate(a, b, target, t)
		rotation.y = sin(t * PI) * lean
		scale = Vector3.ONE * lerpf(SMALL, 1.0, smoothstep(0.0, .8, t)), 0.0, 1.0, .34) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func() -> void:
		position = target
		rotation = Vector3.ZERO
		ready_for_people = true
		_mat.set_shader_parameter("glow", 1.0))
	# Even op de rem: naar voren duiken en terugveren.
	tw.tween_property(self, "rotation:x", .09, .07).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "rotation:x", 0.0, .25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Kan nu niet: even nee schudden.
func refuse() -> void:
	var tw := create_tween()
	for angle: float in [.13, -.13, .07, 0.0]:
		tw.tween_property(self, "rotation:y", angle, .05).set_trans(Tween.TRANS_SINE)


## De wagen veert mee als iemand landt.
func land() -> void:
	arrived += 1
	var tw := _fresh_tween()
	rotation = Vector3.ZERO
	tw.tween_property(self, "scale", Vector3(1.025, .93, 1.025), .05)
	tw.tween_property(self, "scale", Vector3.ONE, .22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func is_full() -> bool:
	return arrived >= seats.size()


## Vol: gas geven, de straat op en dansend uit beeld. side: -1 = links, 1 = rechts.
func drive_off(side: float, street_z: float) -> void:
	var from := base
	var corner := Vector3(from.x + side * .5, 0, street_z)
	var out := Vector3(from.x + side * 3.5, 0, street_z)
	var end := Vector3(side * 10.5, 0, street_z)
	var told := [false]
	var tw := _fresh_tween()
	tw.tween_property(self, "scale", Vector3(1.05, .86, 1.05), .08).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(t: float) -> void:
		position = from.bezier_interpolate(corner, out, end, t)
		position.y = absf(sin(t * 16.0)) * .07
		rotation.y = side * PI * .5 * smoothstep(.0, .5, t)
		rotation.z = side * sin(minf(t * 2.0, 1.0) * PI) * .1
		scale = Vector3.ONE.lerp(Vector3(1.0, 1.04, 1.0), t)
		if t > .34 and not told[0]:
			told[0] = true
			left.emit(), 0.0, 1.0, .85).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		gone = true
		hide())
