class_name PeopleMat
extends Node3D
## Gekleurde mat met een groep mensen erop, gebruikt in proef 2 en 3.

var kind := 0
var people: Array[Person] = []
var _offsets: Array[Vector3] = []
var _paint: ShaderMaterial
var _tween: Tween
var _last := Vector3.ZERO


## cells: middelpunten van de vakken ten opzichte van de mat; side: maat van een vak.
func setup(board: TrialBoard, what: int, cells: Array, side: float, skip_first: bool, size: float, at: Vector3) -> void:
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
		if i == 0 and skip_first:
			continue
		_offsets.append(cells[i] + Vector3(0, .31, .04))
		people.append(board.add_person(kind, at + _offsets.back(), size))


func add_arrow(dir: Vector3) -> void:
	var p := PackedVector2Array([Vector2(-.12, -.36), Vector2(.12, -.36), Vector2(.12, .02), Vector2(.34, .02), Vector2(0, .4), Vector2(-.34, .02), Vector2(-.12, .02)])
	var m := MeshInstance3D.new()
	m.mesh = MeshKit.new().use(MeshKit.Mat.FIXED, Color.WHITE).prism(p, .05, .015, MeshKit.flat()).build()
	m.material_override = Art.toy()
	m.position.y = .3
	m.rotation.y = atan2(-dir.x, -dir.z)
	add_child(m)


func flash() -> void:
	create_tween().tween_method(func(v: float) -> void: _paint.set_shader_parameter("flash", v), .22, 0.0, .22)


## Iedereen op de mat beweegt mee.
func carry(moving := false) -> void:
	var step := (position - _last).length()
	_last = position
	for i in people.size():
		people[i].pos = position + _offsets[i]
		if moving or step > .004:
			people[i].walk = 1.0


func face(yaw: float) -> void:
	for p in people:
		p.want_yaw = yaw


func fresh() -> Tween:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	return _tween


## Mensen rennen weg, de lege mat verdwijnt.
func leave(board: TrialBoard, by: Vector3) -> void:
	for i in people.size():
		var p := people[i]
		board.after(.05 * i, func() -> void:
			p.pos.y = Art.GROUND_Y
			board.to_show(p, by + Vector3((i % 2 - .5) * .7, 0, 0)))
	var tw := create_tween()
	tw.tween_interval(.05 * people.size())
	tw.tween_property(self, "scale", Vector3.ONE * .001, .2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(hide)
	people = []
