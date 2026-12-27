class_name PeopleMat
extends Node3D
## Gekleurde mat met een groep mensen erop.

var kind := 0
var people: Array[Person] = []
var _offsets: Array[Vector3] = []
var _paint: ShaderMaterial
var _tween: Tween
var _last := Vector3.ZERO


## cells: middelpunten van de vakken ten opzichte van de mat; side: maat van een vak.
func setup(board: Board, what: int, cells: Array, side: float, size: float, at: Vector3) -> void:
	kind = what
	position = at
	_last = at
	_paint = Art.toy(Palette.KINDS[kind])
	var shape := PackedVector2Array()
	for c: Vector3 in cells:
		var h := side / 2.0 + .01
		var box := PackedVector2Array([Vector2(c.x - h, -c.z - h), Vector2(c.x + h, -c.z - h), Vector2(c.x + h, -c.z + h), Vector2(c.x - h, -c.z + h)])
		shape = box if shape.is_empty() else Geometry2D.merge_polygons(shape, box)[0]
	var round_by := side * .24
	# Vergroot afronden: op ware grootte maakt Godot er schuine hoeken van.
	var big := Transform2D().scaled(Vector2.ONE * 60.0)
	shape = big.affine_inverse() * Palette.grow(Geometry2D.offset_polygon(big * shape, -(round_by + .07) * 60.0)[0], round_by * 60.0)
	var body := MeshInstance3D.new()
	body.mesh = MeshKit.new().use(MeshKit.Mat.TINT).prism(shape, .3, .07, MeshKit.flat()).build()
	body.material_override = _paint
	add_child(body)
	for i in cells.size():
		_offsets.append(cells[i] + Vector3(0, .31, .04))
		people.append(board.add_person(kind, at + _offsets.back(), size))


func flash() -> void:
	create_tween().tween_method(func(v: float) -> void: _paint.set_shader_parameter("flash", v), .22, 0.0, .22)


## Iedereen op de mat beweegt mee.
func carry() -> void:
	var step := (position - _last).length()
	_last = position
	for i in people.size():
		people[i].pos = position + _offsets[i]
		if step > .004:
			people[i].walk = 1.0


func fresh() -> Tween:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	return _tween


## De mensen gaan zelf verder; de lege mat verdwijnt onder hen.
func leave() -> void:
	people = []
	var tw := fresh()
	tw.tween_property(self, "scale", Vector3(1.0, .05, 1.0), .16).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "scale", Vector3.ONE * .001, .12)
	tw.tween_callback(hide)
