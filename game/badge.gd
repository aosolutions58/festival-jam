class_name Badge
extends Node3D
## Plaatje dat boven een groep of poort zweeft: slot met getal, pijl of de kleur eronder.

var _number: Label3D
var _small := 0.0             # ware grootte; op een kist iets kleiner


static func _plate(wide: float, high: float) -> MeshKit:
	return MeshKit.new().use(MeshKit.Mat.FIXED, Palette.INK).prism(Palette.round_rect(wide + .16, high + .16, (high + .14) / 2), .1, .04) \
		.use(MeshKit.Mat.FIXED, Palette.CREAM).prism(Palette.round_rect(wide, high, high / 2 - .01), .15, .04)


func _init(at: Vector3) -> void:
	basis = Basis(Vector3.RIGHT, -deg_to_rad(Board.PITCH))
	position = at + basis.z * 1.3


func _show(mesh: Mesh, at := Vector3.ZERO, tint := Color.WHITE) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = Art.toy(tint)
	m.position = at
	add_child(m)
	return m


func as_lock() -> Badge:
	_show(_plate(1.46, .82).build())
	_show(Art.mesh("padlock"), Vector3(-.32, -.12, .22)).scale = Vector3.ONE * .95
	_number = Label3D.new()
	_number.font = preload("res://game/baloo2.ttf")
	_number.font_size = 96
	_number.pixel_size = .0085
	_number.outline_size = 14
	_number.modulate = Palette.INK
	_number.outline_modulate = Palette.INK
	_number.position = Vector3(.3, -.02, .24)
	add_child(_number)
	return self


## Pijl naar twee kanten: 1 = links en rechts, 2 = op en neer.
func as_arrow(axis: int) -> Badge:
	var k := _plate(.98, .5)
	var p := PackedVector2Array([Vector2(-.36, 0), Vector2(-.15, -.15), Vector2(-.15, -.055), Vector2(.15, -.055), Vector2(.15, -.15),
		Vector2(.36, 0), Vector2(.15, .15), Vector2(.15, .055), Vector2(-.15, .055), Vector2(-.15, .15)])
	var m := _show(k.use(MeshKit.Mat.FIXED, Palette.INK).prism(p, .19, .015).build())
	if axis == 2:
		m.rotation.z = PI / 2
	return self


func as_colour(kind: int) -> Badge:
	_show(_plate(.5, .5).build())
	_show(MeshKit.new().use(MeshKit.Mat.TINT).prism(Palette.round_rect(.38, .38, .185), .2, .05).build(), Vector3.ZERO, Palette.KINDS[kind])
	return self


func count(left: int) -> void:
	if _number.text != str(left):
		_number.text = str(left)
		if _small == 0.0:
			_small = scale.x
		scale = Vector3.ONE * _small * 1.35
		create_tween().tween_property(self, "scale", Vector3.ONE * _small, .3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func refuse() -> void:
	var tw := create_tween()
	for x: float in [.14, -.12, .08, -.05, 0.0]:
		tw.tween_property(self, "rotation:z", x * 1.6, .05)


func vanish() -> void:
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE * 1.4, .1)
	tw.tween_property(self, "scale", Vector3.ONE * .001, .16)
	tw.tween_callback(queue_free)
