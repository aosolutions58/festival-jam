class_name Gate
extends Node3D
## Eén toegangspoortje. Krijgt de kleur van de kaart die erop landt en klapt dan open.

const NEUTRAL := Color("a9a4d6")
const BOARD := Vector3(0, 2.4, .42)     # hier landt de kaart
const BOARD_TILT := -46.0
const BOARD_SIZE := .84

var base := 1.0                         # vaste schaal van het poortje
var _mat := Art.toy(NEUTRAL)
var _flaps: Array[Node3D] = []
var _color := NEUTRAL
var _warn := 0.0
var _swing := 0.0
var _tween: Tween


func _ready() -> void:
	scale = Vector3.ONE * base
	_part("gate", self)
	for side: float in [-1.0, 1.0]:
		var hinge := Node3D.new()
		hinge.position.x = side * .98
		hinge.scale.x = -side
		add_child(hinge)
		_part("flap", hinge)
		_flaps.append(hinge)


func _part(mesh_name: String, parent: Node3D) -> void:
	var m := MeshInstance3D.new()
	m.mesh = Art.mesh(mesh_name)
	m.material_override = _mat
	parent.add_child(m)


func _fresh() -> Tween:
	if _tween:
		_tween.kill()
	_tween = create_tween().set_parallel()
	return _tween


func open(kind: int) -> void:
	var tw := _fresh()
	tw.tween_method(_paint, _color, Palette.KINDS[kind], .12)
	tw.tween_method(_set_swing, _swing, 1.0, .3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_mat.set_shader_parameter("glow", 1.0)
	_hop(.1)


func close() -> void:
	var tw := _fresh()
	tw.tween_method(_paint, _color, NEUTRAL, .25)
	tw.tween_method(_set_swing, _swing, 0.0, .3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_mat.set_shader_parameter("glow", 0.0)


## Veert mee als er iemand door loopt.
func nudge() -> void:
	_hop(.035)


func _hop(much: float) -> void:
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3(1.0 + much * .5, 1.0 - much, 1.0 + much * .5) * base, .05)
	tw.tween_property(self, "scale", Vector3.ONE * base, .2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Het laatste vrije poortje klopt rood.
func set_warn(v: float) -> void:
	if v != _warn:
		_warn = v
		_paint(_color)


func _paint(c: Color) -> void:
	_color = c
	_mat.set_shader_parameter("tint", c.lerp(Palette.DANGER, _warn))


func _set_swing(v: float) -> void:
	_swing = v
	_flaps[0].rotation.y = v * 1.45
	_flaps[1].rotation.y = -v * 1.45
