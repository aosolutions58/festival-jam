class_name ArrowMode
extends Node3D
## Proef 3. Tik een groep aan; hij loopt weg in de richting van zijn pijl als de weg vrij is.

const C := 1.34
const MID := Vector3(0, .1, -1.3)
const HEARTS := 3

var board: TrialBoard
var rules: ArrowRules
var done := 0
var total := 0

var _mats: Array[PeopleMat] = []
var _hearts: Array[MeshInstance3D] = []
var _left := HEARTS
var _touched := false
var _busy := {}


func start(d: Dictionary) -> void:
	rules = ArrowRules.new(d)
	total = rules.cells.size()
	board.bed(self, Vector3(0, 0, MID.z), Vector2(ArrowRules.W * C + .8, ArrowRules.H * C + .8), Color("b9b5ea"))
	var arch := Gate.new()
	arch.position = Vector3(0, .05, -9.6)
	add_child(arch)
	arch.open(2)
	for i in total:
		var cells: Array = rules.cells[i]
		var m := PeopleMat.new()
		add_child(m)
		m.setup(board, rules.kinds[i], cells.map(func(c: Vector2i) -> Vector3: return Vector3(c.x - cells[0].x, 0, c.y - cells[0].y) * C), C, true, 1.0, _world(cells[0]))
		m.add_arrow(_dir(i))
		m.face(atan2(_dir(i).x, _dir(i).z) * (.75 if rules.dirs[i].y >= 0 else 1.0))
		_mats.append(m)
	board.bed(self, Vector3(0, 0, 8.6), Vector2(6.4, 2.6), Color("4b3a86"), Color("4b3a86"), 1.2)
	for i in HEARTS:
		var h := MeshInstance3D.new()
		h.mesh = ZoneView.cached("heart", func() -> Mesh: return MeshKit.new().use(MeshKit.Mat.TINT).prism(Palette.shape(0), .3, .12).build())
		h.material_override = Art.toy(Palette.DANGER)
		h.transform = Transform3D(Basis(Vector3.RIGHT, -deg_to_rad(TrialBoard.PITCH)).scaled_local(Vector3.ONE * .72), Vector3((i - 1) * 1.8, .5, 8.6))
		add_child(h)
		_hearts.append(h)


func _dir(i: int) -> Vector3:
	return Vector3(rules.dirs[i].x, 0, rules.dirs[i].y)


func _world(c: Vector2i) -> Vector3:
	return MID + Vector3(c.x - (ArrowRules.W - 1) / 2.0, 0, c.y - (ArrowRules.H - 1) / 2.0) * C


func press(screen: Vector2) -> void:
	for y: float in [.4, 1.1]:
		var p := (Vector3(board.ground_at(screen, y).x, 0, board.ground_at(screen, y).y) - MID) / C
		var who: int = rules.grid().get(Vector2i(roundi(p.x + (ArrowRules.W - 1) / 2.0), roundi(p.z + (ArrowRules.H - 1) / 2.0)), -1)
		if who >= 0:
			choose(who)
			return


func choose(i: int) -> void:
	if _busy.has(i) or rules.gone.has(i) or not board.accept_input:
		return
	_touched = true
	board.arrow.hide()
	var m := _mats[i]
	var dir := _dir(i)
	var home := _world(rules.cells[i][0])
	var room := rules.room(i, rules.grid())
	m.flash()
	if room >= 0:
		_bump(i, m, dir, home, room)
		return
	rules.gone[i] = true
	# Loopt door tot de hele groep van het veld is.
	var front: Vector2i = rules.cells[i][0]
	var steps := 0
	while front.x >= 0 and front.y >= 0 and front.x < ArrowRules.W and front.y < ArrowRules.H:
		front += rules.dirs[i]
		steps += 1
	var far := (steps + .6) * C
	var tw := m.fresh()
	tw.tween_property(m, "position", home + dir * far, .1 + far / 15.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		m.carry()
		var by := Vector3(0, 0, -11)
		if dir.x != 0.0:
			by = Vector3(dir.x * 9.0, 0, minf(m.position.z, -6.0))
		elif dir.z > 0.0:
			by = Vector3((1.0 if m.position.x > 0.0 else -1.0) * 15.0, 0, 6.0)
		m.leave(board, by)
		done += 1
		board.report()
		if done == total:
			board.win())


func _bump(i: int, m: PeopleMat, dir: Vector3, home: Vector3, room: int) -> void:
	_busy[i] = true
	_left -= 1
	var hit: int = rules.grid()[rules.cells[i][0] + rules.dirs[i] * (room + 1)]
	var far := (room + .14) * C
	var tw := m.fresh()
	tw.tween_property(m, "position", home + dir * far, .06 + far / 16.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		_mats[hit].flash()
		for p in m.people + _mats[hit].people:
			p.bump(-5.0)
		var heart := _hearts[_left]
		(heart.material_override as ShaderMaterial).set_shader_parameter("tint", Color("7a68b8"))
		var ht := create_tween()
		ht.tween_property(heart, "scale", Vector3.ONE * 1.05, .08)
		ht.tween_property(heart, "scale", Vector3.ONE * .55, .2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))
	tw.tween_property(m, "position", home, .1 + far / 18.0).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void: _busy.erase(i))
	if _left == 0:
		board.lose()


func move(_screen: Vector2) -> void:
	pass


func lift() -> void:
	pass


func tick(_delta: float) -> void:
	for m in _mats:
		m.carry()
	if not _touched and board.now > 1.0 and board.accept_input:
		board.point_at(_world(rules.cells[rules.movable()[0]][0]))
