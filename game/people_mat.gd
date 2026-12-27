class_name PeopleMat
extends Node3D
## Gekleurde mat met een groep mensen erop.

var kind := 0
var people: Array[Person] = []
var _offsets: Array[Vector3] = []
var _paint: ShaderMaterial
var _tween: Tween
var _last := Vector3.ZERO
var _badge: Badge
var _mark: Badge             # pijl of kleur
var _board: Board
var _size := 1.0
var _top: MeshInstance3D
var _below: ShaderMaterial   # mat eronder, als er nog een groep onder staat
var ready_at := 0.0          # pas pakken als de nieuwe groep er staat
const RAISE := .3
var _up := 0.0               # wacht tot je kiest: zweeft een beetje


## cells: middelpunten van de vakken ten opzichte van de mat; side: maat van een vak.
func setup(board: Board, what: int, cells: Array, side: float, size: float, at: Vector3, axis := 0, under := -1) -> void:
	kind = what
	_size = size
	_board = board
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
	_top = MeshInstance3D.new()
	_top.mesh = MeshKit.new().use(MeshKit.Mat.TINT).prism(shape, .3, .07, MeshKit.flat()).build()
	_top.material_override = _paint
	add_child(_top)
	var up := 0.0
	if under >= 0:
		up = RAISE
		_below = Art.toy(Palette.KINDS[under])
		var low := MeshInstance3D.new()
		low.mesh = _top.mesh
		low.material_override = _below
		add_child(low)
		_top.position.y = up
		_top.scale = Vector3(.94, 1, .94)
	# Teken onderaan de voorste rij, zodat je de gezichten blijft zien.
	var front: Vector3 = cells[0]
	for c: Vector3 in cells:
		if c.z > front.z + .1:
			front = c
	var row := cells.filter(func(c: Vector3) -> bool: return absf(c.z - front.z) < .1)
	var middle := Vector3((row[0].x + row[-1].x) / 2, up + .2, front.z + side * .2)
	if axis > 0:
		_mark = Badge.new(middle).as_arrow(axis)
	elif under >= 0:
		_mark = Badge.new(middle).as_colour(under)
	if _mark:
		add_child(_mark)
	for i in cells.size():
		_offsets.append(cells[i] + Vector3(0, .31 + up, .04))
		people.append(board.add_person(kind, at + _offsets.back(), size))


func flash() -> void:
	create_tween().tween_method(func(v: float) -> void: _paint.set_shader_parameter("flash", v), .22, 0.0, .22)


## Op slot tot er nog `left` groepen weg zijn. 0 = open.
func lock(left: int, middle := Vector3.ZERO) -> void:
	if _badge == null:
		if left <= 0:
			return
		_badge = Badge.new(middle + Vector3(0, .75, .35)).as_lock()
		add_child(_badge)
		_paint.set_shader_parameter("shade", .4)
		for p in people:
			p.dim = .4
	if left > 0:
		_badge.count(left)
		return
	var badge := _badge
	_badge = null
	_paint.set_shader_parameter("shade", 0.0)
	flash()
	for p in people:
		p.dim = 0.0
		p.bump(6.0)
	badge.vanish()


## Kan niet: op slot, of de verkeerde kant op.
func refuse() -> void:
	var b := _badge if _badge else _mark
	if b:
		b.refuse()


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


## De poort slokt de mat op: de voorkant blijft bij de poort, de rest schuift erin.
func suck(at: Vector3, out: Vector3, lead: float) -> void:
	people = []
	var tw := fresh()
	tw.tween_property(self, "position", at, .06)
	tw.parallel().tween_property(self, "scale", Vector3.ONE, .06)
	tw.tween_method(func(t: float) -> void:
		scale = Vector3.ONE - out.abs() * t * .99
		position = at + out * (lead + .15) * t, 0.0, 1.0, .24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(hide)


## De bovenste groep loopt weg; de groep eronder komt tevoorschijn op vak `to`.
func peel(to: Vector3, next_kind: int) -> void:
	people = []
	ready_at = _board.now + .75
	kind = next_kind
	_paint = _below
	_mark.vanish()
	_mark = null
	var top := _top
	var tw := create_tween()
	tw.tween_property(top, "scale", Vector3(.94, .05, .94), .16).set_ease(Tween.EASE_IN)
	tw.tween_property(top, "scale", Vector3.ONE * .001, .1)
	tw.tween_callback(top.queue_free)
	var here := fresh().set_parallel()
	here.tween_property(self, "position", to, .14)
	here.tween_property(self, "scale", Vector3.ONE, .2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_board.after(.4, func() -> void:
		if not is_inside_tree():
			return
		Sound.play("pop", 1.2)
		flash()
		for i in _offsets.size():
			_offsets[i].y -= RAISE
			var p := _board.add_person(kind, position + _offsets[i], _size)
			p.bump(5.0)
			people.append(p))
