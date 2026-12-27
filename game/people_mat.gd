class_name PeopleMat
extends Node3D
## Gekleurde mat met een groep mensen erop.

var kind := 0
var people: Array[Person] = []
var _offsets: Array[Vector3] = []
var _paint: ShaderMaterial
var _tween: Tween
var _last := Vector3.ZERO
var _badge: Node3D
var _up := 0.0               # wacht tot je kiest: zweeft een beetje
var _number: Label3D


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


## Op slot tot er nog `left` groepen weg zijn. 0 = open.
func lock(left: int, middle := Vector3.ZERO) -> void:
	if _badge == null:
		if left <= 0:
			return
		_badge = Node3D.new()
		_badge.basis = Basis(Vector3.RIGHT, -deg_to_rad(Board.PITCH))
		_badge.position = middle + Vector3(0, .75, .35) + _badge.basis.z * 2.0
		add_child(_badge)
		var plate := MeshInstance3D.new()
		plate.mesh = MeshKit.new().use(MeshKit.Mat.FIXED, Palette.INK).prism(Palette.round_rect(1.62, .98, .48), .1, .04) \
			.use(MeshKit.Mat.FIXED, Palette.CREAM).prism(Palette.round_rect(1.46, .82, .4), .15, .04).build()
		plate.material_override = Art.toy()
		_badge.add_child(plate)
		var padlock := MeshInstance3D.new()
		padlock.mesh = Art.mesh("padlock")
		padlock.material_override = Art.toy()
		padlock.position = Vector3(-.32, -.12, .22)
		padlock.scale = Vector3.ONE * .95
		_badge.add_child(padlock)
		_number = Label3D.new()
		_number.font = preload("res://game/baloo2.ttf")
		_number.font_size = 96
		_number.pixel_size = .0085
		_number.outline_size = 14
		_number.modulate = Palette.INK
		_number.outline_modulate = Palette.INK
		_number.position = Vector3(.3, -.02, .24)
		_badge.add_child(_number)
		_paint.set_shader_parameter("shade", .4)
		for p in people:
			p.dim = .4
	if left > 0:
		if _number.text != str(left):
			_number.text = str(left)
			_badge.scale = Vector3.ONE * 1.35
			create_tween().tween_property(_badge, "scale", Vector3.ONE, .3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		return
	var badge := _badge
	_badge = null
	_paint.set_shader_parameter("shade", 0.0)
	flash()
	for p in people:
		p.dim = 0.0
		p.bump(6.0)
	var tw := create_tween()
	tw.tween_property(badge, "scale", Vector3.ONE * 1.4, .1)
	tw.tween_property(badge, "scale", Vector3.ONE * .001, .16)
	tw.tween_callback(badge.queue_free)


## Nog op slot: nee schudden.
func refuse() -> void:
	var tw := create_tween()
	for x: float in [.14, -.12, .08, -.05, 0.0]:
		tw.tween_property(_badge, "rotation:z", x * 1.6, .05)


func float_up(want: float, delta: float, now: float) -> void:
	if _up == 0.0 and want == 0.0:
		return
	_up = move_toward(_up, want, delta * 6.0)
	position.y = .1 + _up * (.22 + .1 * sin(now * 7.0))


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
