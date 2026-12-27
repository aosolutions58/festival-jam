class_name ZoneView
extends Node3D
## Eén festivalvak: eerst een bordje, vooraan een podium met boog, symbool en koord.

signal left

static var _cache := {}

var kind := 0
var seats: Array = []
var arrived := 0
var ready_for_people := false
var gone := false
var base := Vector3.ZERO

var _mat: ShaderMaterial
var _stage := Node3D.new()
var _sign := Node3D.new()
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
	add_child(_stage)
	add_child(_sign)
	_add(_stage, "stage")
	_add(_stage, "seats_%d" % zone.y)
	_add(_stage, "symbol_%d" % kind).transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-8)), Vector3(0, 0, -Art.STAGE_D / 2 + .32)) \
		* Transform3D(Basis.from_scale(Vector3.ONE * .6), Vector3(0, 1.95, .26))
	_shade(_stage, preload("res://game/art/shadow_stage.png"), 6.0)
	_add(_sign, "sign")
	_add(_sign, "dots_%d" % zone.y)
	_add(_sign, "symbol_%d" % kind).transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-24)), Vector3(0, .82, 0)) \
		* Transform3D(Basis.from_scale(Vector3.ONE * .42), Vector3(0, .15, .2))
	_shade(_sign, preload("res://game/art/shadow_sign.png"), 3.4, -Board.SIGN_Y)


func _add(to: Node3D, mesh_name: String) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = Art.mesh(mesh_name)
	m.material_override = _mat
	to.add_child(m)
	return m


func _shade(to: Node3D, texture: Texture2D, size: float, floor_y := 0.0) -> void:
	var s := Art.shadow(texture, size)
	s.position.y = Art.GROUND_Y + .01 + floor_y
	to.add_child(s)


func _fresh_tween() -> Tween:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	return _tween


func set_glow(v: float) -> void:
	_mat.set_shader_parameter("glow", v)


## Als bordje in de stapel; depth 0 = vooraan en te kiezen.
func queue_at(target: Vector3, depth: int, delay := 0.0, from_nothing := false) -> void:
	base = target
	_stage.hide()
	var size := Vector3.ONE * (1.16 if depth == 0 else .92)
	if from_nothing:
		position = target
		scale = Vector3.ONE * .001
	var tw := _fresh_tween().set_parallel()
	tw.tween_property(self, "position", target, .3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(delay)
	tw.tween_property(self, "scale", size, .3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(delay)
	tw.tween_method(func(v: float) -> void: _mat.set_shader_parameter("fade", v),
		_fade, 0.0 if depth == 0 else .28, .2).set_delay(delay)
	_fade = 0.0 if depth == 0 else .28


## Directe reactie op de vinger.
func press() -> void:
	var tw := _fresh_tween()
	tw.tween_property(self, "scale", Vector3(1.24, .96, 1.24), .05).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "scale", Vector3(1.1, 1.28, 1.1), .07).set_trans(Tween.TRANS_SINE)
	tw.tween_property(self, "scale", Vector3.ONE * 1.16, .15).set_trans(Tween.TRANS_SINE)
	var flash := create_tween()
	flash.tween_method(func(v: float) -> void: _mat.set_shader_parameter("flash", v), .22, 0.0, .2)


## Het bordje springt naar zijn plek en klapt open tot podium.
func unfold(target: Vector3) -> void:
	var from := position
	base = target
	var tw := _fresh_tween()
	tw.tween_method(func(t: float) -> void:
		position = from.lerp(target + Vector3(0, .3, .3), t) + Vector3(0, sin(t * PI) * 1.5, 0)
		scale = Vector3.ONE * lerpf(1.16, .8, t), 0.0, 1.0, .2).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		_sign.hide()
		_mat.set_shader_parameter("flash", 0.0)
		position = target
		scale = Vector3(1.15, .1, 1.15)
		_stage.show()
		ready_for_people = true
		set_glow(1.0))
	tw.tween_property(self, "scale", Vector3.ONE, .28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Dit vak kan nu niet: even nee schudden.
func refuse() -> void:
	var tw := create_tween()
	var target := _stage if _stage.visible else _sign
	for i in 4:
		tw.tween_property(target, "position:x", [.12, -.12, .07, 0.0][i], .05).set_trans(Tween.TRANS_SINE)


## Podium veert mee als iemand landt.
func land() -> void:
	arrived += 1
	var tw := _fresh_tween()
	tw.tween_property(self, "scale", Vector3(1.025, .93, 1.025), .05)
	tw.tween_property(self, "scale", Vector3.ONE, .25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func is_full() -> bool:
	return arrived >= seats.size()


## Na het feest: kort inzakken en dansend wegvliegen.
func fly_away() -> void:
	var tw := _fresh_tween()
	tw.tween_property(self, "scale", Vector3(1.08, .78, 1.08), .09).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "scale", Vector3(.95, 1.1, .95), .08)
	tw.parallel().tween_property(self, "position:y", 20.0, .55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(self, "rotation:z", (-.2 if position.x > 0 else .2), .5).set_ease(Tween.EASE_IN)
	tw.parallel().tween_callback(left.emit).set_delay(.16)
	tw.tween_callback(func() -> void:
		gone = true
		hide())
