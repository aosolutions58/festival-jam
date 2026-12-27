extends SceneTree
## Speelt alle levels via echte aanrakingen:
##   godot --headless --fixed-fps 60 --path . -s tools/playtest.gd
## Met `-- 1 3` alleen het eerste van drie delen, om ze naast elkaar te draaien.

var board := Board.new()
var result := -1
var errors := 0
var clock := 0.0
var worst := 0.0
var off_road := 0
var last := {}
var rng := RandomNumberGenerator.new()


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1080, 2000)
	root.add_child(board)
	board.finished.connect(func(won: bool) -> void: result = int(won))
	rng.seed = 4
	var count := Rules.count_levels()
	var part := OS.get_cmdline_user_args()
	var first := int(part[0]) if part.size() == 2 else 1
	for id in range(first, count + 1, int(part[1]) if part.size() == 2 else 1):
		await _begin(id)
		var waits := 0
		var plan: Array = []
		while board.puzzle.done < board.puzzle.total and clock < 200.0:
			if plan.is_empty():
				plan = board.puzzle.rules.solve()
			# Een groep die net tevoorschijn komt, is nog niet te pakken: even wachten en opnieuw kijken.
			if plan.is_empty() or not await _slide(plan[0][0], plan[0][1]):
				waits += 1
				if waits > 2:
					_fail("level %d zit vast" % id)
					break
				await _frames(60)
				continue
			plan.pop_front()
			waits = 0
			_check_groups()
		await _end("%d oplossing" % id, true)
	if first == 1:
		# Vasthouden tussen twee vakken in, recht voor de poort: ze wachten tot je loslaat, en gaan dan vanzelf.
		await _begin(1)
		var step := board.puzzle.rules.easy_step()
		var from := board.puzzle._world(Vector2(board.puzzle.rules.at[step[0]] + board.puzzle.rules.shapes[step[0]][0])) + Vector3(0, .3, 0)
		board.tap(_screen(from))
		var side: int = board.puzzle.rules.gates[board.puzzle.rules.way_out(step[0], step[1], board.puzzle.rules.grid())][0]
		var there := Vector2(step[1] - board.puzzle.rules.at[step[0]]) + Vector2(Rules.DIRS[side]) * .4
		board.drag(_screen(from + Vector3(there.x, 0, there.y) * board.puzzle.unit))
		await _frames(40)
		if board.puzzle.done != 0:
			_fail("poort zuigt terwijl de vinger er nog op zit")
		board.lift()
		await _frames(20)
		if board.puzzle.done != 1:
			_fail("losgelaten voor de poort, maar gaat niet")
	for id: int in [[2], [count], [20], [35]][(first - 1) % 4] if part.size() == 2 else [2, 20, count]:             # wild vegen: nooit door elkaar heen, altijd een einde
		await _begin(id)
		while result < 0 and clock < 170.0 and board.accept_input:
			board.tap(_screen(Vector3(rng.randf_range(-4, 4), .4, rng.randf_range(-5, 5))))
			for n in 5:
				board.drag(_screen(Vector3(rng.randf_range(-6, 6), .4, rng.randf_range(-8, 8))))
				await _frames(5)
			board.lift()
			_check_groups()
			await _frames(3)
		await _end("%d wild" % id, board.puzzle.done == board.puzzle.total)
	print("speltest klaar, %d fouten" % errors)
	quit(1 if errors > 0 else 0)


func _screen(at: Vector3) -> Vector2:
	return board.camera.unproject_position(at)


func _slide(i: int, to: Vector2i) -> bool:
	var p := board.puzzle
	var from := p.rules.reach(i)
	var path: Array = [to]
	while from[path[0]] != null:
		path.push_front(from[path[0]])
	var hold: Vector2i = p.rules.shapes[i][0]
	board.tap(_screen(p._world(Vector2(path[0] + hold)) + Vector3(0, .3, 0)))
	if p._held != i:
		board.lift()
		return false
	for c: Vector2i in path:
		board.drag(_screen(p._world(Vector2(c + hold)) + Vector3(0, .3, 0)))
		await _frames(7)
	board.lift()
	await _frames(80)
	return true


func _check_groups() -> void:
	var count := board.puzzle.rules.walls.size()
	for i in board.puzzle.rules.at.size():
		if board.puzzle.rules.at[i] != null:
			count += board.puzzle.rules.shapes[i].size()
	if board.puzzle.rules.grid().size() != count:
		_fail("groepen staan over elkaar")


func _begin(id: int) -> void:
	result = -1
	clock = 0.0
	worst = 0.0
	off_road = 0
	last.clear()
	board.load_level(id)
	await _frames(70)


func _end(what: String, want: bool) -> void:
	while result < 0 and clock < 300.0:
		await _frames(1)
	print("level %s: %s in %.1f s, topsnelheid %.0f" % [what, ["VAST", "verloren", "gewonnen"][result + 1], clock, worst])
	if result != int(want):
		_fail(what)
	# Een groep volgt de vinger: hooguit 32 vakken per seconde, in twee richtingen.
	if worst > 65.0:
		_fail(what + ": iemand verspringt")
	if off_road > 0:
		_fail("%s: %d keer iemand naast de weg" % [what, off_road])
	if result == 1:
		for p in board.crowd.people:
			if p.pos.z > -17.0:
				_fail("%s: iemand is niet aangekomen" % what)


func _frames(n: int) -> void:
	for i in n:
		await process_frame
		clock += 1.0 / 60.0
		for p in board.crowd.people:
			if last.has(p.index):
				worst = maxf(worst, p.pos.distance_to(last[p.index]) * 60.0)
			last[p.index] = p.pos
			var on_field := absf(p.pos.x) < Puzzle.RING.x + .7 and absf(p.pos.z) < Puzzle.RING.y + .7
			if not on_field and absf(p.pos.x) > 1.3 and p.pos.z > -18.0:
				off_road += 1


func _fail(message: String) -> void:
	errors += 1
	printerr("FOUT " + message)
