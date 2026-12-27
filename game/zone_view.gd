class_name ZoneView
extends Node3D
## Eén festivalvak: eerst een bordje, vooraan een podium met boog, symbool en koord.

signal left

static var _cache := {}

var kind := 0
var seats: Array = []
var arrived := 0
var busy := false
var gone := false
var base := Vector3.ZERO

var _mat: ShaderMaterial
var _rope: MeshInstance3D
var _stage := Node3D.new()
var _sign := Node3D.new()
var _tween: Tween


static func _mesh(key: String, make: Callable) -> ArrayMesh:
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
	_rope = _add(_stage, "rope")
	_rope.position = Vector3(0, Art.DECK_Y - .06, Art.STAGE_D / 2 - .2)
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


## Naar een plek in de stapel. depth 0 = vooraan, als podium; daarachter als bordje.
func move_to(target: Vector3, depth: int, delay := 0.0, from_nothing := false) -> void:
	base = target
	var small := Vector3.ONE * .001
	var tw := _fresh_tween().set_parallel()
	if depth == 0:
		# Het bordje hupt naar voren en klapt open tot podium.
		position = target
		scale = Vector3.ONE
		_stage.show()
		_stage.scale = small
		if from_nothing:
			_sign.hide()
		else:
			_sign.position = Vector3(0, Board.SIGN_Y, Board._sign_z(1) - target.z)
			tw.tween_property(_sign, "position", Vector3(0, .6, .2), .24).set_trans(Tween.TRANS_SINE).set_delay(delay)
			tw.tween_property(_sign, "scale", small, .14).set_ease(Tween.EASE_IN).set_delay(delay + .16)
		var pop := delay if from_nothing else delay + .18
		tw.tween_property(_stage, "scale", Vector3.ONE, .5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(pop)
		return
	_stage.hide()
	var size := Vector3.ONE * (1.0 if depth == 1 else .86)
	if from_nothing:
		position = target
		scale = small
	tw.tween_property(self, "position", target, .45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(delay)
	tw.tween_property(self, "scale", size, .45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(delay)


## Directe reactie op de vinger.
func press() -> void:
	position = base
	_stage.scale = Vector3.ONE
	_sign.hide()
	var tw := _fresh_tween()
	tw.tween_property(self, "scale", Vector3(1.06, .8, 1.06), .06).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "scale", Vector3(.97, 1.12, .97), .1).set_trans(Tween.TRANS_SINE)
	tw.tween_property(self, "scale", Vector3.ONE, .35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var flash := create_tween()
	flash.tween_method(func(v: float) -> void: _mat.set_shader_parameter("flash", v), .22, 0.0, .25)


## Dit vak kan nu niet: even nee schudden.
func refuse() -> void:
	var tw := create_tween()
	var target := _stage if _stage.visible else _sign
	for i in 4:
		tw.tween_property(target, "position:x", [.09, -.09, .05, 0.0][i], .05).set_trans(Tween.TRANS_SINE)


func open() -> void:
	var tw := create_tween().set_parallel()
	tw.tween_property(_rope, "position:y", -.4, .22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_property(_rope, "scale", Vector3(1, .2, 1), .22).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(_rope.hide)
	tw.tween_method(set_glow, 0.0, 1.0, .25)


## Podium veert mee als iemand landt.
func land() -> void:
	arrived += 1
	var tw := _fresh_tween()
	tw.tween_property(self, "scale", Vector3(1.025, .93, 1.025), .05)
	tw.tween_property(self, "scale", Vector3.ONE, .25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func is_full() -> bool:
	return arrived >= seats.size()


## Na het feest: inzakken, dan omhoog wegvliegen.
func fly_away() -> void:
	var tw := _fresh_tween()
	tw.tween_property(self, "scale", Vector3(1.1, .72, 1.1), .16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_callback(left.emit)
	tw.tween_property(self, "scale", Vector3(.94, 1.12, .94), .12)
	tw.parallel().tween_property(self, "position:y", 19.0, .75).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(self, "rotation:z", (-.22 if position.x > 0 else .22), .75).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		gone = true
		hide())
