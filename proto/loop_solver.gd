class_name LoopSolver
extends RefCounted
## Zoekt een oplossing waarbij de beren één voor één lopen. Kan dat, dan kan het level zeker.

const LIMIT := 6000

var rules: LoopRules
var order: Array
var _seen := {}


func _init(r: LoopRules) -> void:
	rules = r
	order = r.lines()


func start() -> Array:
	var tops := PackedInt32Array()
	tops.resize(rules.columns.size())
	return [rules.cells.duplicate(), tops, []]          # veld, kolommen, wachtende beren


## Zet: 0.. = kolom, -1.. = wachtende beer. Geeft null als er geen plek meer is.
func play(state: Array, move: int) -> Variant:
	var cells: PackedInt32Array = state[0].duplicate()
	var tops: PackedInt32Array = state[1].duplicate()
	var wait: Array = state[2].duplicate()
	var bear: Vector2i
	if move >= 0:
		bear = rules.columns[move][tops[move]]
		tops[move] += 1
	else:
		bear = wait.pop_at(-move - 1)
	var left := rules.lap(cells, bear, order)
	if left > 0:
		wait.append(Vector2i(bear.x, left))
		wait.sort()
		if wait.size() > LoopRules.SPOTS:
			return null
	return [cells, tops, wait]


func moves(state: Array) -> Array:
	var out: Array = []
	for c in rules.columns.size():
		if state[1][c] < rules.columns[c].size():
			out.append(c)
	for w in state[2].size():
		out.append(-1 - w)
	return out


func _people(state: Array) -> int:
	return state[0].size() - state[0].count(-1)


func solve(state: Array = []) -> Array:
	_seen.clear()
	var path: Array = []
	return path if _search(state if not state.is_empty() else start(), path) else [null]


func _search(state: Array, path: Array) -> bool:
	if _people(state) == 0:
		return true
	var key := str(state)
	if _seen.has(key) or _seen.size() > LIMIT:
		return false
	_seen[key] = true
	var before := _people(state)
	var options: Array = []
	for m: int in moves(state):
		var next: Variant = play(state, m)
		if next == null or (m < 0 and _people(next) == before):
			continue
		# Eerst wat veel mensen meeneemt en weinig plekken kost.
		options.append([_people(next) + next[2].size() * 4, m, next])
	options.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for o: Array in options:
		path.append(o[1])
		if _search(o[2], path):
			return true
		path.pop_back()
	return false


## Kans dat iemand wint die zomaar op beren tikt. Net als in het spel worden tikken
## geweigerd die niets opleveren en geen plek hebben.
func chance(rng: RandomNumberGenerator, games: int) -> float:
	var won := 0
	for g in games:
		var state := start()
		while true:
			var people := _people(state)
			if people == 0:
				won += 1
				break
			var options: Array = []
			for m: int in moves(state):
				var bear: Vector2i = rules.columns[m][state[1][m]] if m >= 0 else state[2][-m - 1]
				var gain := not rules.plan(state[0], bear, order).is_empty()
				if gain or (m >= 0 and state[2].size() < LoopRules.SPOTS):
					options.append(m)
			if options.is_empty():
				break
			var next: Variant = play(state, options[rng.randi_range(0, options.size() - 1)])
			if next == null:
				break
			state = next
	return won / float(games)
