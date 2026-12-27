extends SceneTree
## Maakt en controleert de levels van het polonaise-rondje.
##   godot --headless --path . -s tools/make_polonaise.gd            controleren
##   godot --headless --path . -s tools/make_polonaise.gd -- 2       level 2 opnieuw maken

# plaatje, kolommen, kleinste en grootste groep, gewenste winkans bij willekeurig spelen
const PLAN := {
	1: [[".RR.RR.", "RRRRRRR", "RRYYYRR", ".RRYRR.", "..RRR..", "...R..."], 2, 4, 9, .9],
	2: [[".YYYYY.", "YYYYYYY", "YYBYBYY", "YYYYYYY", "YRYYYRY", "YYRRRYY", ".YYYYY."], 3, 2, 7, .5],
	3: [["..KKK..", ".KBBBK.", "KBYYYBK", "KBYRYBK", "KBYYYBK", ".KBBBK.", "..KKK..", "...G...", "...G..."], 3, 1, 6, .2],
}


func _init() -> void:
	var ask := OS.get_cmdline_user_args()
	if not ask.is_empty():
		_make(int(ask[0]))
	else:
		_check()


func _check() -> void:
	var errors := 0
	var rng := RandomNumberGenerator.new()
	for id: int in PLAN:
		var r := LoopRules.load_level(id)
		var why := r.validate()
		var solver := LoopSolver.new(r)
		var path := solver.solve()
		if why == "" and path == [null]:
			why = "niet oplosbaar"
		if why == "" and not _good_start(solver):
			why = "geen enkele beer kan beginnen"
		if why != "":
			errors += 1
		print("polonaise %d: %d mensen, %d beren, winkans willekeurig %.0f%%  %s" % [id, r.cells.size() - r.cells.count(-1),
			r.columns.reduce(func(n: int, c: Array) -> int: return n + c.size(), 0), solver.chance(rng, 300) * 100.0, why if why != "" else "goed"])
	print("%d fouten" % errors)
	quit(1 if errors > 0 else 0)


func _make(id: int) -> void:
	var plan: Array = PLAN[id]
	var rng := RandomNumberGenerator.new()
	rng.seed = 100 + id
	var best := {}
	var score := INF
	var until := Time.get_ticks_msec() + 35000
	while Time.get_ticks_msec() < until and score > .02:
		var data := {"id": id, "picture": plan[0], "columns": []}
		var bears: Array = []
		for k in 6:
			var n := 0
			for row: String in plan[0]:
				n += row.count("RBYGPK"[k])
			while n > 0:
				var take := rng.randi_range(plan[2], plan[3])
				if n - take < plan[2] or n <= plan[2]:
					take = n if n <= plan[3] else n - plan[2]
				bears.append("%s%d" % ["RBYGPK"[k], take])
				n -= take
		for i in range(bears.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var t: String = bears[i]
			bears[i] = bears[j]
			bears[j] = t
		for c in plan[1]:
			data.columns.append([])
		for i in bears.size():
			data.columns[i % int(plan[1])].append(bears[i])
		var solver := LoopSolver.new(LoopRules.from_dict(data))
		if not _good_start(solver):
			continue
		var off := absf(solver.chance(rng, 40) - plan[4])
		if off < score and solver.solve() != [null]:
			score = off
			best = data
	if best.is_empty():
		printerr("geen level gevonden voor ", id)
		quit(1)
		return
	var f := FileAccess.open("res://proto/levels/p%d.json" % id, FileAccess.WRITE)
	f.store_string(JSON.stringify(best, "  "))
	print("polonaise %d gemaakt, afwijking %.2f" % [id, score])
	quit()


## Vooraan staat minstens één beer die meteen iemand kan halen.
func _good_start(solver: LoopSolver) -> bool:
	return solver.rules.columns.any(func(col: Array) -> bool:
		return not solver.rules.plan(solver.rules.cells, col[0], solver.order).is_empty())
