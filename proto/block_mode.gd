class_name BlockMode
extends Node3D
## Proef 2. Schuif elke groep met je vinger naar de poort van zijn kleur, voor de tijd om is.

const C := 1.5
const MID := Vector3(0, .1, -1.2)

var board: TrialBoard
var rules: BlockRules
var done := 0
var total := 0

var _mats: Array[PeopleMat] = []
var _gates: Array[Gate] = []
var _held := -1
var _grab := Vector2.ZERO
var _spot := Vector2.ZERO                # plek van de vastgepakte groep, in vakken
var _want := Vector2.ZERO
var _taken := {}
var _left := 0.0
var _started := false
var _clock := Label3D.new()
var _clock_pill := Art.toy(Color("4b3a86"))


func start(d: Dictionary) -> void:
	rules = BlockRules.new(d)
	total = rules.shapes.size()
	_left = rules.time
	board.bed(self, Vector3(0, 0, MID.z), Vector2(BlockRules.W * C + .7, BlockRules.H * C + .7), Color("a79bd8"), Color("6a55b4"), .6)
	var tiles := MeshKit.new()
	for x in BlockRules.W:
		for y in BlockRules.H:
			tiles.use(MeshKit.Mat.FIXED, Color("b9b0e0") if (x + y) % 2 else Color("c6bfe8")).prism(
				Palette.round_rect(C - .08, C - .08, .2), .02, .008, MeshKit.flat(_world(Vector2(x, y)) - Vector3(0, .02, 0)))
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = tiles.build()
	floor_mesh.material_override = Art.toy()
	add_child(floor_mesh)
	for g: Array in rules.gates:
		var gate := Gate.new()
		gate.position = _gate_pos(g)
		gate.rotation.y = 0.0 if g[0] % 2 == 0 else PI / 2
		add_child(gate)
		gate.scale = Vector3.ONE
		gate.open(g[2])
		_gates.append(gate)
	for i in total:
		var m := PeopleMat.new()
		add_child(m)
		m.setup(board, rules.kinds[i], rules.shapes[i].map(func(c: Vector2i) -> Vector3: return Vector3(c.x, 0, c.y) * C), C, false, 1.16, _world(Vector2(rules.at[i])))
		_mats.append(m)
	var pill := MeshInstance3D.new()
	pill.mesh = MeshKit.new().use(MeshKit.Mat.TINT).prism(Palette.round_rect(4.4, 1.7, .8), .2, .06).build()
	pill.material_override = _clock_pill
	pill.transform = Transform3D(Basis(Vector3.RIGHT, -deg_to_rad(TrialBoard.PITCH)), Vector3(0, .3, 8.6))
	add_child(pill)
	_clock.font = preload("res://game/baloo2.ttf")
	_clock.font_size = 128
	_clock.pixel_size = .0095
	_clock.outline_size = 0
	_clock.position.z = .24
	pill.add_child(_clock)
	_show_time()


func _world(p: Vector2) -> Vector3:
	return MID + Vector3(p.x - (BlockRules.W - 1) / 2.0, 0, p.y - (BlockRules.H - 1) / 2.0) * C


func _gate_pos(g: Array) -> Vector3:
	var along: float = g[1] + .5
	match g[0]:
		0: return _world(Vector2(along, -.75))
		1: return _world(Vector2(BlockRules.W - .3, along))
		2: return _world(Vector2(along, BlockRules.H + .05))
	return _world(Vector2(-.7, along))


func _cell_at(screen: Vector2, y: float) -> Vector2:
	var p := board.ground_at(screen, y)
	return Vector2((p.x - MID.x) / C + (BlockRules.W - 1) / 2.0, (p.y - MID.z) / C + (BlockRules.H - 1) / 2.0)


func press(screen: Vector2) -> void:
	# Op de mat zelf, of op iemand die erop staat.
	for y: float in [.4, 1.2]:
		var at := _cell_at(screen, y)
		var who: int = rules.grid(-1).get(Vector2i(at.round()), -1)
		if who >= 0:
			_held = who
			_spot = Vector2(rules.at[who])
			_want = _spot
			_grab = _cell_at(screen, .4) - _spot
			_taken = rules.grid(who)
			_started = true
			board.arrow.hide()
			_mats[who].fresh().tween_property(_mats[who], "scale", Vector3(1.0, 1.35, 1.0), .08)
			_mats[who].flash()
			return


func move(screen: Vector2) -> void:
	if _held >= 0:
		_want = _cell_at(screen, .4) - _grab


## Schuift in kleine stapjes, zodat een groep nooit door een andere heen kan.
func _follow(delta: float) -> void:
	var far := (_want - _spot).limit_length(32.0 * delta)
	var steps := ceili(maxf(absf(far.x), absf(far.y)) / .08)
	for n in steps:
		var step := (_want - _spot).limit_length(.08)
		for axis: int in ([0, 1] if absf(step.x) > absf(step.y) else [1, 0]):
			if absf(step[axis]) < .0005:
				continue
			var next := _spot
			next[axis] += step[axis]
			if _clear(next):
				_spot = next
				continue
			# Net naast een gang: help hem erin.
			var other := 1 - axis
			next[other] = roundf(next[other])
			if absf(next[other] - _spot[other]) < .42 and _clear(next):
				_spot[other] = move_toward(_spot[other], next[other], .08)
	var cell := Vector2i(_spot.round())
	var gate := rules.exit_at(_held, cell)
	if gate >= 0 and _spot.distance_to(Vector2(cell)) < .3 and rules.fits(_held, cell, _taken):
		var out := Vector2(BlockRules.DIRS[rules.gates[gate][0]])
		if (_want - Vector2(cell)).dot(out) > .2:
			_go(_held, cell, gate)


func _clear(p: Vector2) -> bool:
	for x: float in [floorf(p.x + .06), ceilf(p.x - .06)]:
		for y: float in [floorf(p.y + .06), ceilf(p.y - .06)]:
			if not rules.fits(_held, Vector2i(Vector2(x, y)), _taken):
				return false
	return true


func lift() -> void:
	if _held < 0:
		return
	var i := _held
	var cell := Vector2i(_spot.round())
	var gate := rules.exit_at(i, cell)
	if gate >= 0:
		_go(i, cell, gate)
		return
	_held = -1
	rules.at[i] = cell
	var tw := _mats[i].fresh().set_parallel()
	tw.tween_property(_mats[i], "position", _world(Vector2(cell)), .14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(_mats[i], "scale", Vector3.ONE, .14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _go(i: int, cell: Vector2i, gate: int) -> void:
	_held = -1
	rules.at[i] = null
	var out: Vector2i = BlockRules.DIRS[rules.gates[gate][0]]
	var dir := Vector3(out.x, 0, out.y)
	var m := _mats[i]
	m.face(atan2(dir.x, dir.z))
	var tw := m.fresh()
	tw.tween_property(m, "position", _world(Vector2(cell)), .05)
	tw.tween_property(m, "position", _world(Vector2(cell)) + dir * C * .8, .16).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(func() -> void:
		m.carry()
		_gates[gate].nudge()
		var g := _gate_pos(rules.gates[gate])
		var by := g + dir * 4.0
		if out.y == 1:
			by = Vector3(signf(g.x) * 16.0, 0, 6.0)
		m.leave(board, by)
		board.confetti.burst(g + Vector3(0, 1.5, 0))
		done += 1
		board.report()
		if done == total:
			board.win())


func _show_time() -> void:
	var s := ceili(_left)
	_clock.text = "%d:%02d" % [s / 60, s % 60]


func tick(delta: float) -> void:
	if _held >= 0 and board.accept_input:
		_follow(delta)
		if _held >= 0:
			_mats[_held].position = _world(_spot)
	for m in _mats:
		m.carry()
	if _started and board.accept_input and done < total:
		_left = maxf(0.0, _left - delta)
		_show_time()
		if _left < 10.0:
			_clock_pill.set_shader_parameter("tint", Color("4b3a86").lerp(Palette.DANGER, .5 + .5 * sin(board.now * 8.0)))
		if _left == 0.0:
			lift()
			board.lose()
	if not _started and board.now > 1.0 and board.accept_input:
		_hint()


## Wijst een groep aan die meteen naar zijn poort kan.
func _hint() -> void:
	if not has_meta("hint"):
		for i in total:
			for p: Vector2i in rules.reach(i):
				if rules.exit_at(i, p) >= 0 and not has_meta("hint"):
					set_meta("hint", [i, p])
		if not has_meta("hint"):
			set_meta("hint", [0, rules.at[0]])
	var h: Array = get_meta("hint")
	var from := _world(Vector2(rules.at[h[0]]))
	board.point_at(from, _world(Vector2(h[1])) - from)
