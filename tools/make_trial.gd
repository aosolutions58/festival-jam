extends SceneTree
## Levels voor de drie proefpuzzels.
##   godot --headless --path . -s tools/make_trial.gd            controleren
##   godot --headless --path . -s tools/make_trial.gd -- 2       level 2 opnieuw maken

const L := "RBYGPK"
var rng := RandomNumberGenerator.new()


static func read(id: int) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://proto/levels/t%d.json" % id))


func _init() -> void:
	var ask := OS.get_cmdline_user_args()
	rng.seed = 7
	if ask.is_empty():
		_check()
		return
	var data: Dictionary = [_pile, _blocks, _arrows][int(ask[0]) - 1].call()
	if data.is_empty():
		printerr("geen level gevonden")
		quit(1)
		return
	FileAccess.open("res://proto/levels/t%s.json" % ask[0], FileAccess.WRITE).store_string(JSON.stringify(data))
	print("proef %s gemaakt" % ask[0])
	quit()


func _check() -> void:
	var errors := 0
	var pile := PileRules.new(read(1))
	var way: Array = read(1).solution.map(func(v: float) -> int: return int(v))
	var left := pile.simulate(func(_f: Array, _k: int) -> int: return way.pop_front())
	errors += int(left > 0)
	print("proef 1: %d mensen, %d kaarten, zomaar tikken wint %.0f%%, kleur volgen %.0f%%, oplossing %s" % [pile.queue.size(), pile.cards.size(),
		_chance(pile, 300, false) * 100, _chance(pile, 300, true) * 100, "goed" if left == 0 else "FOUT"])
	var blocks := BlockRules.new(read(2))
	var steps := blocks.solve()
	errors += int(steps.is_empty())
	print("proef 2: %d groepen, oplossing in %d keer schuiven" % [blocks.shapes.size(), steps.size()])
	var arrows := ArrowRules.new(read(3))
	var first := arrows.movable().size()
	while not arrows.movable().is_empty():
		arrows.gone[arrows.movable()[0]] = true
	errors += int(arrows.gone.size() < arrows.cells.size())
	print("proef 3: %d groepen, %d kunnen er meteen uit, %s" % [arrows.cells.size(), first, "goed" if arrows.gone.size() == arrows.cells.size() else "FOUT"])
	print("%d fouten" % errors)
	quit(1 if errors > 0 else 0)


func _chance(p: PileRules, games: int, clever: bool) -> float:
	var won := 0
	for i in games:
		won += int(p.simulate(func(free: Array, want: int) -> int:
			if clever:
				var good := free.filter(func(c: int) -> bool: return p.cards[c].kind == want)
				if not good.is_empty():
					return good[0]
			return free[rng.randi_range(0, free.size() - 1)]) == 0)
	return won / float(games)


const PLACES := [[-3.35, 3.1, 0, 7], [.1, 2.9, 0, -5], [3.35, 3.2, 0, 8], [-3.4, 5.9, 0, -7], [3.4, 6.0, 0, -6], [-3.3, 8.7, 0, 5], [0, 9.1, 0, -3], [3.35, 8.8, 0, 7],
	[-1.75, 4.2, 1, -10], [1.8, 4.3, 1, 9], [-1.9, 7.2, 1, 9], [1.9, 7.3, 1, -9], [0, 5.7, 2, 5]]

func _pile() -> Dictionary:
	var best := {}
	var score := INF
	var until := Time.get_ticks_msec() + 25000
	while Time.get_ticks_msec() < until and score > .02:
		var cards: Array = PLACES.map(func(p: Array) -> Array: return [L[rng.randi_range(0, 4)], rng.randi_range(3, 5), p[0], p[1], p[2], p[3]])
		var rules := PileRules.new({"queue": "", "cards": cards})
		var gone := {}
		var gates: Array = []
		var queue := ""
		var way: Array = []
		while gone.size() < cards.size() or not gates.is_empty():
			var free := range(cards.size()).filter(func(i: int) -> bool: return rules.is_free(i, gone) \
				and gates.all(func(g: Array) -> bool: return g[0] != cards[i][0]))
			if not free.is_empty() and gates.size() < 3 and (gates.is_empty() or rng.randf() < .4):
				var c: int = free[rng.randi_range(0, free.size() - 1)]
				gone[c] = true
				way.append(c)
				gates.append([cards[c][0], cards[c][1]])
			if gates.is_empty():
				break
			var g: Array = gates[rng.randi_range(0, gates.size() - 1)]
			for n in mini(g[1], rng.randi_range(1, 3)):
				queue += g[0]
				g[1] -= 1
			if g[1] == 0:
				gates.erase(g)
		var data := {"queue": queue, "cards": cards, "solution": way}
		var p := PileRules.new(data)
		var list := way.duplicate()
		if p.simulate(func(_f: Array, _k: int) -> int: return list.pop_front()) > 0 or not p.is_free(12, {}):
			continue
		var off := absf(_chance(p, 60, false) - .15) + absf(_chance(p, 60, true) - .8)
		# De eerste keuze moet kloppen met wie er vooraan staat.
		if cards[12][0] != queue[0]:
			continue
		if off < score:
			score = off
			best = data
	return best


const SHAPES := [[[0, 0], [1, 0], [0, 1], [1, 1]], [[0, 0], [1, 0]], [[0, 0], [0, 1]], [[0, 0], [1, 0], [0, 1]], [[0, 0], [1, 0], [1, 1]], [[0, 0], [0, 1], [1, 1]],
	[[0, 0], [1, 0]], [[0, 0], [0, 1]], [[0, 0]]]

func _blocks() -> Dictionary:
	var best := {}
	var most := 0
	var until := Time.get_ticks_msec() + 40000
	while Time.get_ticks_msec() < until:
		var data := {"time": 90, "gates": [[0, 0, "R"], [0, 4, "B"], [2, 0, "Y"], [2, 4, "G"], [3, 3, "P"], [1, 3, "K"]], "blocks": []}
		var taken := {}
		for n in 40:
			if data.blocks.size() >= 11:
				break
			var shape: Array = SHAPES[rng.randi_range(0, SHAPES.size() - 1)]
			var x := rng.randi_range(0, 5)
			var y := rng.randi_range(0, 7)
			if shape.any(func(c: Array) -> bool: return x + c[0] > 5 or y + c[1] > 7 or taken.has(Vector2i(x + c[0], y + c[1]))):
				continue
			for c: Array in shape:
				taken[Vector2i(x + c[0], y + c[1])] = true
			data.blocks.append([L[data.blocks.size() % 6], shape, x, y])
		var r := BlockRules.new(data)
		var easy := 0
		var touching := false
		for i in r.shapes.size():
			touching = touching or r.exit_at(i, r.at[i]) >= 0
			easy += int(r.reach(i).keys().any(func(p: Vector2i) -> bool: return r.exit_at(i, p) >= 0))
		if touching or easy < 1 or easy > 3 or data.blocks.size() < 10:
			continue
		var steps := r.solve(60)
		if steps.is_empty():
			continue
		var worth := steps.size() * 10 + taken.size() - easy * 3
		if worth > most:
			most = worth
			best = data
	return best


func _arrows() -> Dictionary:
	var best := {}
	var most := -INF
	var until := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < until:
		var r := ArrowRules.new({"groups": []})
		var groups: Array = []
		for n in 500:
			var size: int = [2, 3, 3, 4][rng.randi_range(0, 3)] if n < 380 else 2
			var side := rng.randi_range(0, 3)
			var dir := BlockRules.DIRS[side]
			var front := Vector2i(rng.randi_range(0, 6), rng.randi_range(0, 9))
			var back := front - dir * (size - 1)
			if back.x < 0 or back.y < 0 or back.x > 6 or back.y > 9:
				continue
			var taken := r.grid()
			if range(size).any(func(k: int) -> bool: return taken.has(front - dir * k)):
				continue
			r.add(0, dir, front, size)
			if r.room(r.cells.size() - 1, taken) >= 0:
				r.kinds.pop_back()
				r.dirs.pop_back()
				r.cells.pop_back()
				continue
			# Buren krijgen een andere kleur.
			var near := {}
			for c: Vector2i in r.cells.back():
				for d in BlockRules.DIRS:
					if taken.has(c + d):
						near[r.kinds[taken[c + d]]] = true
			var pick := range(6).filter(func(k: int) -> bool: return not near.has(k))
			r.kinds[-1] = pick[rng.randi_range(0, pick.size() - 1)] if not pick.is_empty() else 0
			groups.append([L[r.kinds[-1]], side, front.x, front.y, size])
		var worth := r.grid().size() - r.movable().size() * 2.5
		if worth > most:
			most = worth
			best = {"groups": groups}
	return best
