extends SceneTree
## Speelt de proeflevels met het echte bord:
##   godot --headless --fixed-fps 60 --path . -s tools/playtest_polonaise.gd

var board: LoopBoard
var result := -1
var errors := 0
var clock := 0.0
var worst := 0.0
var last := {}


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	board = LoopBoard.new()
	root.add_child(board)
	board.finished.connect(func(won: bool) -> void: result = int(won))
	for id in [1, 2, 3]:
		await _solve(id)
	for n in 9:
		await _wild(1 + n % 3, n)
	print("speltest polonaise klaar, %d fouten" % errors)
	quit(1 if errors > 0 else 0)


func _begin(id: int) -> void:
	result = -1
	clock = 0.0
	worst = 0.0
	last.clear()
	board.load_level(LoopRules.load_level(id))
	await _frames(40)


## De oplossing, beer voor beer.
func _solve(id: int) -> void:
	await _begin(id)
	var solver := LoopSolver.new(board.rules)
	var state := solver.start()
	for move: int in solver.solve():
		if move >= 0:
			board.choose(move)
		else:
			var want: Vector2i = state[2][-move - 1]
			for i in board.waiting.size():
				var b: Bear = board.waiting[i]
				if b != null and b.kind == want.x and b.left == want.y:
					board.choose_waiting(i)
					break
		state = solver.play(state, move)
		while board.on_track() > 0:
			await _frames(1)
		await _frames(30)
	while result < 0 and clock < 300.0:
		await _frames(1)
	print("level %d  %s  %.1f s  topsnelheid %.1f" % [id, "gewonnen" if result == 1 else "NIET gewonnen", clock, worst])
	if result != 1:
		_fail("level %d niet gewonnen" % id)
	if worst > 45.0:
		_fail("level %d: iemand verspringt" % id)


## Wild tikken mag nooit vastlopen of mensen kwijtraken.
func _wild(id: int, seed_value: int) -> void:
	await _begin(id)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	if seed_value % 2 == 0:
		board.open_extra()
	while result < 0 and clock < 200.0:
		if rng.randf() < .5:
			board.choose(rng.randi_range(0, board._stacks.size() - 1))
		else:
			board.choose_waiting(rng.randi_range(0, 4))
		await _frames(rng.randi_range(1, 40))
	var left := board.cells.size() - board.cells.count(-1)
	print("level %d  wild: %s na %.1f s, nog %d mensen" % [id, ["verloren", "gewonnen", "VAST"][result if result >= 0 else 2], clock, left])
	if result < 0 or left + board._picked != board._total or (result == 1) != (left == 0):
		_fail("wild tikken ging mis in level %d" % id)


func _frames(n: int) -> void:
	for i in n:
		await process_frame
		clock += 1.0 / 60.0
		for p in board.crowd.people:
			if last.has(p.index):
				worst = maxf(worst, p.pos.distance_to(last[p.index]) * 60.0)
			last[p.index] = p.pos


func _fail(message: String) -> void:
	errors += 1
	printerr("FOUT " + message)
