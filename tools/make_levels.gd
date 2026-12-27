extends SceneTree
## Maakt een level: godot --headless --path . -s tools/make_levels.gd -- 7

const SHAPES := [[[0, 0], [1, 0], [0, 1], [1, 1]], [[0, 0], [1, 0], [0, 1]], [[0, 0], [1, 0], [1, 1]], [[0, 0], [0, 1], [1, 1]], [[1, 0], [0, 1], [1, 1]],
	[[0, 0], [1, 0], [2, 0]], [[0, 0], [0, 1], [0, 2]], [[0, 0], [1, 0]], [[0, 0], [0, 1]], [[0, 0], [1, 0]], [[0, 0], [0, 1]], [[0, 0]]]
# groepen, poorten, hooguit meteen los, keer opzij, plantenbakken, groepen op slot
# Na elk zwaar level een lichter; 11 leert de plantenbakken, 16 het slot.
const PLAN := [[4, 3, 4, 0, 0, 0], [6, 4, 4, 0, 0, 0], [8, 4, 3, 1, 0, 0], [9, 5, 3, 1, 0, 0], [9, 5, 2, 2, 0, 0],
	[11, 6, 3, 1, 0, 0], [11, 6, 2, 2, 0, 0], [12, 6, 2, 2, 0, 0], [13, 6, 3, 2, 0, 0], [13, 6, 2, 3, 0, 0],
	[8, 5, 3, 1, 3, 0], [10, 6, 2, 1, 3, 0], [11, 6, 2, 2, 3, 0], [10, 6, 3, 1, 5, 0], [12, 6, 2, 2, 4, 0],
	[8, 5, 3, 1, 0, 1], [10, 6, 3, 1, 0, 2], [11, 6, 2, 2, 0, 2], [11, 6, 3, 1, 0, 3], [12, 6, 2, 3, 0, 3],
	[10, 6, 3, 1, 3, 2], [11, 6, 2, 2, 3, 2], [12, 6, 2, 2, 3, 2], [11, 5, 3, 1, 4, 2], [12, 6, 2, 3, 3, 3],
	[10, 6, 3, 1, 4, 3], [12, 6, 2, 2, 4, 3], [12, 6, 2, 3, 3, 3], [11, 6, 3, 2, 5, 3], [12, 6, 3, 3, 3, 4]]

var rng := RandomNumberGenerator.new()


func _init() -> void:
	for ask in OS.get_cmdline_user_args():
		var id := int(ask)
		rng.seed = 40 + id
		var data := _make(PLAN[id - 1])
		if data.is_empty():
			printerr("level %d niet gelukt" % id)
			quit(1)
			return
		FileAccess.open(Rules.path(id), FileAccess.WRITE).store_string(JSON.stringify(data))
		print("level %d gemaakt" % id)
	quit()


func _gates(n: int) -> Array:
	# Eerst om de beurt een andere kant, zodat je ze overal leert zoeken.
	var out: Array = []
	var sides := [2, 0, 1, 3, 2, 0]
	var colors := Array(Rules.LETTERS.split(""))
	for i in n:
		var side: int = sides[i]
		for tries in 30:
			var from := rng.randi_range(0, 4) if side % 2 == 0 else rng.randi_range(1, 5)
			if out.all(func(g: Array) -> bool: return g[0] != side or absi(g[1] - from) >= 3):
				out.append([side, from, colors.pop_at(rng.randi_range(0, colors.size() - 1))])
				break
	return out


func _make(plan: Array) -> Dictionary:
	var best := {}
	var most := -INF
	var until := Time.get_ticks_msec() + 24000
	while Time.get_ticks_msec() < until:
		var data := {"time": 0, "gates": _gates(plan[1]), "blocks": []}
		if data.gates.size() < plan[1]:
			continue
		var taken := {}
		if plan[4] > 0:
			data.walls = []
			while data.walls.size() < plan[4]:
				var w := Vector2i(rng.randi_range(0, Rules.W - 1), rng.randi_range(1, Rules.H - 2))
				if not taken.has(w):
					taken[w] = true
					data.walls.append([w.x, w.y])
		for n in 60:
			if data.blocks.size() >= plan[0]:
				break
			var shape: Array = SHAPES[rng.randi_range(0, SHAPES.size() - 1)]
			var x := rng.randi_range(0, Rules.W - 1)
			var y := rng.randi_range(0, Rules.H - 1)
			var gate: Array = data.gates[data.blocks.size() % plan[1]]
			if shape.any(func(c: Array) -> bool: return x + c[0] >= Rules.W or y + c[1] >= Rules.H or taken.has(Vector2i(x + c[0], y + c[1])) \
				or c[1 if gate[0] % 2 else 0] > 1):
				continue
			for c: Array in shape:
				taken[Vector2i(x + c[0], y + c[1])] = true
			data.blocks.append([gate[2], shape, x, y])
		if data.blocks.size() < plan[0]:
			continue
		for n: int in plan[5]:
			var b: Array = data.blocks[n * 3 + rng.randi_range(0, 1)]
			b.append(rng.randi_range(2, 3 + n * 2))
		var r := Rules.new(data)
		var all := r.grid()
		var loose := 0
		for i in r.shapes.size():
			if r.way_out(i, r.at[i], all) >= 0:
				loose = 99
				break
			if r.locked(i):
				continue
			var others := r.grid(i)
			loose += int(r.reach(i).keys().any(func(p: Vector2i) -> bool: return r.way_out(i, p, others) >= 0))
		if loose < 1 or loose > plan[2]:
			continue
		var steps := r.solve(40)
		var aside := steps.filter(func(s: Array) -> bool: return s.size() == 3).size()
		if steps.is_empty() or aside < mini(plan[3], 2) or aside > plan[3]:
			continue
		var worth := steps.size() * 3.0 + aside * 4.0 + taken.size() * .5 - loose
		data.time = ceili((30 + 6 * steps.size() + 8 * aside) / 10.0) * 10
		if worth > most:
			most = worth
			best = data
	return best
