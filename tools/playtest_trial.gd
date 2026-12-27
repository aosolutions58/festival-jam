extends SceneTree
## Speelt de drie proefpuzzels via echte aanrakingen op het bord:
##   godot --headless --fixed-fps 60 --path . -s tools/playtest_trial.gd

var board: TrialBoard
var result := -1
var errors := 0
var clock := 0.0
var worst := 0.0
var last := {}


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1080, 2000)
	board = TrialBoard.new()
	root.add_child(board)
	board.finished.connect(func(won: bool) -> void: result = int(won))
	await _begin(1)
	var way: Array = JSON.parse_string(FileAccess.get_file_as_string("res://proto/levels/t1.json")).solution
	for i: float in way:
		while board.mode._at_gate.find(null) < 0 and clock < 200.0:
			await _frames(1)
		board.tap(_screen(board.mode._home(int(i)).origin))
		await _frames(150)
	await _end("1 oplossing", true)
	await _begin(2)
	for step: Array in board.mode.rules.solve():
		await _slide(step[0], step[1])
	await _end("2 oplossing", true)
	await _begin(3)
	while not board.mode.rules.movable().is_empty():
		_tap_group(board.mode.rules.movable()[0])
		await _frames(12)
	await _end("3 oplossing", true)
	# Fout spelen moet netjes verliezen.
	await _begin(1)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	while result < 0 and clock < 100.0:
		board.tap(_screen(Vector3(rng.randf_range(-5, 5), .3, rng.randf_range(2, 10))))
		await _frames(6)
	await _end("1 wild", false)
	await _begin(2)
	while result < 0 and clock < 130.0:
		board.tap(_screen(Vector3(rng.randf_range(-5, 5), .4, rng.randf_range(-7, 5))))
		for n in 5:
			board.drag(_screen(Vector3(rng.randf_range(-6, 6), .4, rng.randf_range(-8, 6))))
			await _frames(5)
		board.lift()
		_check_blocks()
		await _frames(3)
	await _end("2 wild", board.mode.done == board.mode.total)
	await _begin(3)
	for i in board.mode.total:
		if board.mode.rules.room(i, board.mode.rules.grid()) >= 0:
			_tap_group(i)
			await _frames(30)
	await _end("3 fout", false)
	print("speltest proef klaar, %d fouten" % errors)
	quit(1 if errors > 0 else 0)


func _screen(at: Vector3) -> Vector2:
	return board.camera.unproject_position(at)


func _tap_group(i: int) -> void:
	board.tap(_screen(board.mode._world(board.mode.rules.cells[i][0]) + Vector3(0, .3, 0)))


func _slide(i: int, to: Vector2i) -> void:
	var mode: BlockMode = board.mode
	var from := mode.rules.reach(i)
	var path: Array = [to]
	while from[path[0]] != null:
		path.push_front(from[path[0]])
	var hold: Vector2i = mode.rules.shapes[i][0]
	board.tap(_screen(mode._world(Vector2(path[0] + hold)) + Vector3(0, .3, 0)))
	if mode._held != i:
		_fail("groep %d niet gepakt" % i)
	for p: Vector2i in path:
		board.drag(_screen(mode._world(Vector2(p + hold)) + Vector3(0, .3, 0)))
		await _frames(7)
	board.lift()
	await _frames(15)


func _check_blocks() -> void:
	var count := 0
	for i in board.mode.total:
		if board.mode.rules.at[i] != null:
			count += board.mode.rules.shapes[i].size()
	if board.mode.rules.grid(-1).size() != count:
		_fail("groepen staan over elkaar")


func _begin(id: int) -> void:
	result = -1
	clock = 0.0
	worst = 0.0
	last.clear()
	board.load_level(id)
	await _frames(70)


func _end(what: String, want: bool) -> void:
	while result < 0 and clock < 300.0:
		await _frames(1)
	print("proef %s: %s in %.1f s, topsnelheid %.0f" % [what, ["VAST", "verloren", "gewonnen"][result + 1], clock, worst])
	if result != int(want):
		_fail(what)
	# Een groep volgt de vinger: hooguit 32 vakken per seconde, in twee richtingen.
	if worst > (75.0 if what.begins_with("2") else 55.0):
		_fail(what + ": iemand verspringt")


func _frames(n: int) -> void:
	for i in n:
		await process_frame
		clock += 1.0 / 60.0
		for p in board.crowd.people:
			# Wie buiten beeld in de rij staat, mag opschuiven.
			if p.mode == Person.Mode.QUEUE and p.pos.x > board.crowd.max_x:
				last.erase(p.index)
				continue
			if last.has(p.index):
				worst = maxf(worst, p.pos.distance_to(last[p.index]) * 60.0)
			last[p.index] = p.pos


func _fail(message: String) -> void:
	errors += 1
	printerr("FOUT " + message)
