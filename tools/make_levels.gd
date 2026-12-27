extends SceneTree
## Maakt levels volgens een moeilijkheidscurve en schrijft ze naar levels/.
##   godot --headless --path . -s tools/make_levels.gd [-- 4 7]
## Zelfde seed = zelfde levels. Pas PLAN aan voor meer of andere levels.

# id: [kolommen, vakken, kleuren, langste groepje, doel-winkans bij willekeurig tikken]
const PLAN := {
	1: [2, 4, 2, 4, 1.0],
	2: [3, 7, 3, 4, 0.7],
	3: [3, 10, 3, 4, 0.4],
	4: [3, 13, 4, 3, 0.15],
	5: [3, 15, 4, 3, 0.06],
	6: [4, 14, 4, 3, 0.1],
	7: [3, 17, 5, 3, 0.02],
	8: [3, 18, 5, 3, 0.012],
	9: [3, 17, 5, 3, 0.03],
	10: [4, 20, 5, 3, 0.003],
}
const SPOTS := 3


func _init() -> void:
	var only := OS.get_cmdline_user_args()  # bijv.  -- 7  maakt alleen level 7
	for id: int in PLAN:
		if not only.is_empty() and not str(id) in only:
			continue
		var level := _find(id, PLAN[id])
		if level == null:
			printerr("geen level gevonden voor %d" % id)
			quit(1)
			return
		var f := FileAccess.open(LevelData.path_for(id), FileAccess.WRITE)
		f.store_string(JSON.stringify(level.to_dict(), "  ", false) + "\n")
		print("level %d gemaakt" % id)
	quit()


## Begint met een rij die precies bij een oplossing past en verwisselt dan steeds
## bezoekers, zolang het level oplosbaar blijft en dichter bij het doel komt.
func _find(id: int, p: Array) -> LevelData:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7000 + id
	var best: LevelData = null
	var best_score := 1.0      # slechter dan dit is geen bruikbaar level
	var deadline := Time.get_ticks_msec() + 75000
	for attempt in 1000:
		if Time.get_ticks_msec() > deadline:
			break
		var level: LevelData = null
		while level == null:
			level = _start_level(id, p, rng)
		var score := _score(level, p)
		for step in 250:
			if Time.get_ticks_msec() > deadline:
				break
			var a := rng.randi_range(0, level.queue.size() - 1)
			var b := clampi(a + rng.randi_range(-14, 14), 0, level.queue.size() - 1)
			if level.queue[a] == level.queue[b]:
				continue
			_swap(level, a, b)
			var next := _score(level, p)
			if next <= score:
				score = next
			else:
				_swap(level, a, b)
			if score < 0.15:
				return level
		if score < best_score:
			best_score = score
			best = level
	return best


func _swap(level: LevelData, a: int, b: int) -> void:
	var k := level.queue[a]
	level.queue[a] = level.queue[b]
	level.queue[b] = k


func _score(level: LevelData, p: Array) -> float:
	var too_long := 0
	var singles := 0
	var run := 1
	for i in range(1, level.queue.size() + 1):
		if i < level.queue.size() and level.queue[i] == level.queue[i - 1]:
			run += 1
			continue
		too_long += maxi(0, run - p[3])
		singles += int(run == 1)
		run = 1
	var solver := Solver.new(level)
	var root := solver.analyse()
	if not root.ok:
		return INF
	var out := absf(log(root.chance) - log(p[4])) + too_long * 0.5
	# Te veel losse eenlingen oogt als ruis; groepjes lopen lekkerder.
	out += maxf(0.0, float(singles) / level.queue.size() - 0.25) * 4.0
	if p[4] < 0.1 and solver.simple_wins():
		out += 0.5  # vanaf hier moet je echt vooruitkijken
	return out


func _start_level(id: int, p: Array, rng: RandomNumberGenerator) -> LevelData:
	var level := LevelData.new()
	level.id = id
	level.spots = SPOTS
	for c in p[0]:
		level.columns.append([])
	for i in p[1]:
		var kind: int = i if i < p[2] else rng.randi_range(0, p[2] - 1)
		var size: int = [3, 4, 4, 6][rng.randi_range(0, 3)] if id > 1 else 4
		var col: Array = level.columns[i % p[0]]
		col.insert(rng.randi_range(0, col.size()), Vector2i(kind, size))
	for col: Array in level.columns:
		for i in range(1, col.size()):
			if col[i].x == col[i - 1].x:
				return null
	var tops := PackedInt32Array()
	tops.resize(p[0])
	for i in p[1]:
		var c := rng.randi_range(0, p[0] - 1)
		while tops[c] >= level.columns[c].size():
			c = (c + 1) % p[0]
		var z: Vector2i = level.columns[c][tops[c]]
		tops[c] += 1
		for n in z.y:
			level.queue.append(z.x)
	return level
