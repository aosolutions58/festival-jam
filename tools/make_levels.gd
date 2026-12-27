extends SceneTree
## Maakt een level: godot --headless --path . -s tools/make_levels.gd -- 7   (of `-- tijd`: alleen de tijden, `-- voller 7 8`: een groep erbij)

const SHAPES := [[[0, 0], [1, 0], [0, 1], [1, 1]], [[0, 0], [1, 0], [0, 1]], [[0, 0], [1, 0], [1, 1]], [[0, 0], [0, 1], [1, 1]], [[1, 0], [0, 1], [1, 1]],
	[[0, 0], [1, 0], [2, 0]], [[0, 0], [0, 1], [0, 2]], [[0, 0], [1, 0]], [[0, 0], [0, 1]], [[0, 0], [1, 0]], [[0, 0], [0, 1]], [[0, 0]]]
# groepen, poorten, hooguit meteen los, keer opzij, plantenbakken, groepen op slot
# Na elk zwaar level een lichter; 11 leert de plantenbakken, 16 het slot.
const PLAN := [[4, 3, 4, 0, 0, 0], [6, 4, 4, 0, 0, 0], [8, 4, 3, 1, 0, 0], [9, 5, 3, 1, 0, 0], [9, 5, 2, 2, 0, 0],
	[11, 6, 3, 1, 0, 0], [11, 6, 2, 2, 0, 0], [12, 6, 2, 2, 0, 0], [13, 6, 3, 2, 0, 0], [13, 6, 2, 3, 0, 0],
	[8, 5, 3, 1, 3, 0], [10, 6, 2, 1, 3, 0], [11, 6, 2, 2, 3, 0], [10, 6, 3, 1, 5, 0], [12, 6, 2, 2, 4, 0],
	[8, 5, 3, 1, 0, 1], [10, 6, 3, 1, 0, 2], [11, 6, 2, 2, 0, 2], [11, 6, 3, 1, 0, 3], [12, 6, 2, 3, 0, 3]]

# Vanaf 21 volgens een vast ritme: elk tiental begint licht met iets nieuws en eindigt zwaar.
const GROUPS := [8, 10, 11, 10, 12, 10, 11, 12, 10, 12]
const ASIDE := [1, 1, 2, 1, 2, 1, 2, 2, 1, 3]
# per tiental: bakken, op slot, pijlen, dubbele groepen, dichte poorten
const EXTRA := [[0, 0, 3, 0, 0], [2, 0, 0, 2, 0], [2, 0, 0, 0, 2], [0, 2, 3, 0, 0],
	[3, 0, 0, 2, 1], [0, 2, 0, 2, 0], [2, 0, 3, 0, 2], [2, 1, 2, 2, 1]]

var rng := RandomNumberGenerator.new()


func _init() -> void:
	if "tijd" in OS.get_cmdline_user_args():
		_retime()
		quit()
		return
	if "voller" in OS.get_cmdline_user_args():
		for ask in OS.get_cmdline_user_args().slice(1):
			_fuller(int(ask))
		quit()
		return
	for ask in OS.get_cmdline_user_args():
		var id := int(ask)
		rng.seed = 40 + id
		var plan := _plan(id)
		var data := _make(plan)
		for again in 3:
			if not data.is_empty():
				break
			# Te vol: een groep minder, en één keer opzij is ook goed.
			plan[0] -= 1
			data = _make(plan, 1)
		if data.is_empty():
			printerr("level %d niet gelukt" % id)
			quit(1)
			return
		FileAccess.open(Rules.path(id), FileAccess.WRITE).store_string(JSON.stringify(data))
		print("level %d gemaakt" % id)
	quit()


func _plan(id: int) -> Array:
	if id <= PLAN.size():
		return PLAN[id - 1] + [0, 0, 0, id]
	var p := (id - 1) % 10
	var x: Array = EXTRA[(id - 21) / 10]
	# Het eerste level van een tiental laat alleen het nieuwe zien.
	var first := p == 0
	return [GROUPS[p] - x[3], 5 if p in [0, 3] else 6, 3, ASIDE[p], 0 if first else x[0], 0 if first and x[2] + x[3] + x[4] > 0 else x[1],
		x[2] + int(p > 5 and x[2] > 0), x[3] + int(p > 6 and x[3] > 0), mini(x[4], 1) if first else x[4], id]


## Seconden voor een level. De eerste vijf zijn ruim; daarna wordt het tot level 40 steeds krapper.
func _time(id: int, steps: int, aside: int) -> int:
	var part := clampf((id - 5) / 35.0, 0.0, 1.0)
	var t := lerpf(20, 16, part) + lerpf(5.0, 3.8, part) * steps + 6 * aside
	return ceili(t * [.9, .81, .77][Wallet.hard(id)] / 5.0) * 5


## Bestaand level iets moeilijker: een groep erbij die in de weg staat, en nooit meer tijd dan het was.
func _fuller(id: int) -> void:
	rng.seed = 900 + id
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Rules.path(id)))
	var old := Rules.new(data)
	var steps := old.solve()
	var before := steps.size()
	var aside := _aside(steps)
	var free := old.grid()
	var best := data
	var most := -INF
	var until := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < until:
		var shape: Array = SHAPES[rng.randi_range(0, SHAPES.size() - 1)]
		var gate: Array = data.gates[rng.randi_range(0, data.gates.size() - 1)]
		var at := Vector2i(rng.randi_range(0, Rules.W - 1), rng.randi_range(0, Rules.H - 1))
		if shape.any(func(c: Array) -> bool: return at.x + c[0] >= Rules.W or at.y + c[1] >= Rules.H or free.has(at + Vector2i(c[0], c[1])) \
			or c[1 if int(gate[0]) % 2 else 0] > 1):
			continue
		var more := data.duplicate(true)
		more.blocks.append([gate[2], shape, at.x, at.y])
		var r := Rules.new(more)
		var loose := _loose(r)
		if loose < 1 or loose > maxi(3, _loose(old)):
			continue
		var now := r.solve(40)
		if now.size() <= before or _aside(now) > aside + 1:
			continue
		var worth := now.size() * 3.0 + _aside(now) * 4.0 + shape.size() * .5 - loose * 2.0
		if worth > most:
			most = worth
			best = more
			steps = now
	var was := int(data.time)
	best.time = mini(was, _time(id, steps.size(), _aside(steps))) if id > 5 else ceili(was * .85 / 5.0) * 5
	print("%d: %d -> %d stappen, %d -> %d s%s" % [id, before, steps.size(), was, best.time, "" if most > -INF else "  (geen plek voor een groep)"])
	var whole := RegEx.create_from_string("(\\d)\\.0\\b")
	FileAccess.open(Rules.path(id), FileAccess.WRITE).store_string(whole.sub(JSON.stringify(best), "$1", true))


func _aside(steps: Array) -> int:
	return steps.filter(func(s: Array) -> bool: return s.size() == 3).size()


## Hoeveel groepen meteen weg kunnen; 99 als er een al voor zijn poort staat.
func _loose(r: Rules) -> int:
	var all := r.grid()
	var loose := 0
	for i in r.shapes.size():
		if r.way_out(i, r.at[i], all) >= 0:
			return 99
		if r.locked(i):
			continue
		var others := r.grid(i)
		loose += int(r.reach(i).keys().any(func(p: Vector2i) -> bool: return r.way_out(i, p, others) >= 0))
	return loose


## Alleen de tijd van bestaande levels opnieuw uitrekenen; de puzzel blijft gelijk. Nooit ruimer dan het was.
func _retime() -> void:
	for id in range(6, Rules.count_levels() + 1):
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Rules.path(id)))
		var steps := Rules.new(data).solve()
		var aside := steps.filter(func(s: Array) -> bool: return s.size() == 3).size()
		var was: int = data.time
		if steps.is_empty():
			printerr("level %d: geen oplossing gevonden" % id)
			quit(1)
			return
		var now := mini(was, _time(id, steps.size(), aside))
		print("%d: %d -> %d (%d stappen)" % [id, was, now, steps.size()])
		var text := FileAccess.get_file_as_string(Rules.path(id))
		FileAccess.open(Rules.path(id), FileAccess.WRITE).store_string(text.replace('"time":%d' % was, '"time":%d' % now))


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


## Hoeveel pijlen echt tellen: zonder pijl had de groep verder gekund.
func _useful(_data: Dictionary, r: Rules) -> int:
	var n := 0
	for i in r.at.size():
		if r.axes[i] > 0:
			var tied := r.reach(i).size()
			var axis := r.axes[i]
			r.axes[i] = 0
			n += int(r.reach(i).size() > tied)
			r.axes[i] = axis
	return n


func _make(plan: Array, least := 2) -> Dictionary:
	var best := {}
	var most := -INF
	var until := Time.get_ticks_msec() + 10000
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
			# Een pijlgroep staat meteen recht voor zijn poort; opzij kan hij niet.
			var tied: bool = data.blocks.size() < plan[6]
			if tied:
				var wide: int = shape.map(func(c: Array) -> int: return c[gate[0] % 2]).max() + 1
				var at: int = gate[1] + rng.randi_range(0, maxi(0, 2 - wide))
				if gate[0] % 2:
					y = at
				else:
					x = at
			if shape.any(func(c: Array) -> bool: return x + c[0] >= Rules.W or y + c[1] >= Rules.H or taken.has(Vector2i(x + c[0], y + c[1])) \
				or c[1 if gate[0] % 2 else 0] > 1):
				continue
			for c: Array in shape:
				taken[Vector2i(x + c[0], y + c[1])] = true
			data.blocks.append([gate[2], shape, x, y] + ([0, "-" if gate[0] % 2 else "|"] if tied else []))
		if data.blocks.size() < plan[0]:
			continue
		for n: int in plan[5]:
			var b: Array = data.blocks[mini(plan[6] + n * 3 + rng.randi_range(0, 1), data.blocks.size() - 1)]
			if b.size() > 4:
				continue
			b.append(rng.randi_range(2, 3 + n * 2))
		# Dubbele groepen op groepen zonder slot; dichte poorten als laatste.
		var free := range(data.blocks.size()).filter(func(i: int) -> bool: return data.blocks[i].size() == 4)
		if free.size() < plan[7]:
			continue
		for n: int in plan[7]:
			var b: Array = data.blocks[free.pop_at(rng.randi_range(0, free.size() - 1))]
			# De kleur eronder moet ook door zijn poort passen.
			var fits: Array = data.gates.filter(func(g: Array) -> bool: return g[2] != b[0] and b[1].all(func(c: Array) -> bool: return c[1 if g[0] % 2 else 0] <= 1))
			if fits.is_empty():
				break
			b.append_array([0, fits[rng.randi_range(0, fits.size() - 1)][2]])
		for n: int in plan[8]:
			data.gates[n * 2 + rng.randi_range(0, 1)].append(rng.randi_range(2, 4 + n * 2))
		var r := Rules.new(data)
		if r.layers < plan[7]:
			continue
		var loose := _loose(r)
		if loose < 1 or loose > plan[2]:
			continue
		var steps := r.solve(40)
		var aside := steps.filter(func(s: Array) -> bool: return s.size() == 3).size()
		if steps.is_empty() or aside < mini(plan[3], least) or aside > plan[3]:
			continue
		var worth := steps.size() * 3.0 + _useful(data, r) * 5.0 + aside * 4.0 + taken.size() * .5 - loose
		data.time = _time(int(plan[-1]), steps.size(), aside)
		if worth > most:
			most = worth
			best = data
	return best
