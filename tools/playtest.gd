extends SceneTree
## Speelt alle levels met het echte spelbord, zonder beeld, op vaste 60 fps:
##   godot --headless --fixed-fps 60 --path . -s tools/playtest.gd
## Controleert dat de oplossing wint, dat dom spelen netjes verliest, en dat
## niemand verspringt.

const MAX_SPEED := 38.0  # eenheden per seconde; daarboven oogt het als een sprong

var board: Board
var result := -1
var clock := 0.0
var last := {}
var worst := 0.0
var frames := 0
var errors := 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	board = Board.new()
	root.add_child(board)
	board.finished.connect(func(won: bool) -> void: result = int(won))
	var started := Time.get_ticks_msec()
	print("level  uitkomst   duur(s)  topsnelheid")
	for id in range(1, LevelData.count_levels() + 1):
		var solver := Solver.new(LevelData.load_level(id))
		await _play(id, solver.solution(), true)
	for id: int in [4, 7, 10]:
		# Zoek een verliezende reeks: steeds een zet die niet meer op te lossen is.
		var solver := Solver.new(LevelData.load_level(id))
		await _play(id, _losing(id, solver), false)
	await _mash(8)
	await _no_overtaking()
	print("rekentijd: %.2f ms per beeld op deze machine (%d beelden)" % [(Time.get_ticks_msec() - started) / float(frames), frames])
	board.free()
	print("speltest klaar, %d fouten" % errors)
	quit(1 if errors > 0 else 0)


func _losing(id: int, solver: Solver) -> Array:
	var game := GameState.new(LevelData.load_level(id))
	var out: Array = []
	while not game.lost and not game.is_won():
		var pick := -1
		for c in game.tops.size():
			if game.can_play(c) and (pick < 0 or not c in solver.good_moves(game)):
				pick = c
		out.append(pick)
		game.play(pick)
	return out


func _begin(id: int) -> void:
	result = -1
	clock = 0.0
	worst = 0.0
	last.clear()
	board.load_level(LevelData.load_level(id))


func _play(id: int, moves: Array, expect_win: bool) -> void:
	_begin(id)
	await _frames(70)
	for col: int in moves:
		board.choose(col)
		await _frames(40)
	await _until_done()
	if result != int(expect_win):
		_fail("level %d: uitkomst %d, verwacht %s" % [id, result, expect_win])
	if expect_win and board._seated != board.level.queue.size():
		_fail("level %d: niet iedereen zit" % id)
	_report(id, "gewonnen" if result == 1 else "verloren")


## Wild tikken mag nooit iets laten vastlopen.
func _mash(id: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for n in 6:
		_begin(id)
		while result < 0 and clock < 200.0:
			board.choose(rng.randi_range(0, 2))
			await _frames(rng.randi_range(1, 9))
		if result < 0:
			_fail("wild tikken liep vast")
	_report(id, "wild 6x")


## Rij geel-geel-rood-rood-geel-geel met alleen een gele wagen: er mogen er maar twee mee.
func _no_overtaking() -> void:
	result = -1
	board.load_level(LevelData.from_dict({"id": 99, "spots": 3, "queue": "YYRRYYRR", "columns": [["Y4"], ["R4"]]}))
	board.choose(0)
	await _frames(150)
	if board._seated != 2 or board.crowd.head != 2:
		_fail("iemand haalt de rij in: %d ingestapt" % board._seated)
	board.choose(1)
	await _until_done()
	if result != 1:
		_fail("inhaaltest: rij liep niet leeg")


func _until_done() -> void:
	var limit := clock + 30.0
	while result < 0 and clock < limit:
		await _frames(1)


func _frames(n: int) -> void:
	for i in n:
		await process_frame
		clock += 1.0 / 60.0
		frames += 1
		for p in board.crowd.people:
			if p.zone != null and p.mode == Person.Mode.STAND:
				last.erase(p.index)   # beweegt mee met het vak
				continue
			if last.has(p.index) and p.s < Crowd.VISIBLE_S:
				var speed: float = p.pos.distance_to(last[p.index]) * 60.0
				if speed > worst:
					worst = speed
			last[p.index] = p.pos


func _report(id: int, what: String) -> void:
	print("%5d  %-9s  %7.1f  %11.1f" % [id, what, clock, worst])
	if worst > MAX_SPEED:
		_fail("level %d: iemand verspringt (%.1f/s)" % [id, worst])


func _fail(message: String) -> void:
	errors += 1
	printerr("FOUT " + message)
