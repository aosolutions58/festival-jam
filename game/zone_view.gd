class_name ZoneView
extends Node3D
## Eén festivalvak: podium, boog, symbool en hekje.

signal left

static var _cache := {}

var kind := 0
var seats: Array = []
var arrived := 0
var busy := false
var gone := false
var base := Vector3.ZERO

var _mat := ShaderMaterial.new()
var _fence: MeshInstance3D
var _body: MeshInstance3D
var _tween: Tween


static func _mesh(key: String, make: Callable) -> ArrayMesh:
	if not _cache.has(key):
		_cache[key] = make.call()
	return _cache[key]


func setup(zone: Vector2i) -> void:
	kind = zone.x
	seats = MeshKit.spots(zone.y)
	_mat.shader = preload("res://game/toy.gdshader")
	_mat.set_shader_parameter("tint", Palette.KINDS[kind])
	_body = _add(_mesh("z%d_%d" % [zone.x, zone.y], MeshKit.zone.bind(zone.x, zone.y)))
	_fence = _add(_mesh("fence", MeshKit.fence))
	_fence.position = Vector3(0, .27, MeshKit.ZONE_D / 2 - .1)
	var shadow := MeshInstance3D.new()
	var quad := PlaneMesh.new()
	quad.size = Vector2(MeshKit.ZONE_W + .7, MeshKit.ZONE_D + .8)
	shadow.mesh = quad
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://game/shadow.gdshader")
	sm.set_shader_parameter("softness", 0.4)
	shadow.material_override = sm
	shadow.position = Vector3(.1, .02, .12)
	add_child(shadow)


func _add(mesh: Mesh) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = _mat
	add_child(m)
	return m


func _fresh_tween() -> Tween:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	return _tween


func set_fade(v: float) -> void:
	_mat.set_shader_parameter("fade", v)


func set_glow(v: float) -> void:
	_mat.set_shader_parameter("glow", v)


## Naar een plek in de stapel. depth 0 = vooraan en te kiezen.
func move_to(target: Vector3, depth: int, delay := 0.0, from_nothing := false) -> void:
	base = target
	var size := 1.0 if depth == 0 else 0.84
	var fade := [0.0, 0.24, 0.42][mini(depth, 2)] as float
	if from_nothing:
		position = target
		scale = Vector3.ONE * 0.001
		set_fade(fade)
	var tw := _fresh_tween().set_parallel()
	tw.tween_property(self, "position", target, .5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(delay)
	tw.tween_property(self, "scale", Vector3.ONE * size, .5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(delay)
	if not from_nothing:
		var from: float = _mat.get_shader_parameter("fade") if _mat.get_shader_parameter("fade") != null else 0.0
		tw.tween_method(set_fade, from, fade, .3).set_delay(delay)


## Directe reactie op de vinger.
func press() -> void:
	position = base
	var tw := _fresh_tween()
	tw.tween_property(self, "scale", Vector3(1.06, .8, 1.06), .06).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "scale", Vector3(.97, 1.12, .97), .1).set_trans(Tween.TRANS_SINE)
	tw.tween_property(self, "scale", Vector3.ONE, .35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var flash := create_tween()
	flash.tween_method(func(v: float) -> void: _mat.set_shader_parameter("flash", v), .22, 0.0, .25)


## Dit vak kan nu niet: even nee schudden.
func refuse() -> void:
	var tw := create_tween()
	for i in 4:
		tw.tween_property(_body, "position:x", [.09, -.09, .05, 0.0][i], .05).set_trans(Tween.TRANS_SINE)


func open() -> void:
	var tw := create_tween().set_parallel()
	tw.tween_property(_fence, "position:y", -.5, .22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_property(_fence, "scale", Vector3(1, .2, 1), .22).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(_fence.hide)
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
