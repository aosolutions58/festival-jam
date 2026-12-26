extends SceneTree
## Controleert alle levels:  godot --headless --path . -s tools/check_levels.gd
## Faalt (exitcode 1) als er één niet klopt of niet oplosbaar is.


func _init() -> void:
	var total := LevelData.count_levels()
	var files := 0
	for f in DirAccess.get_files_at("res://levels"):
		if f.ends_with(".json"):
			files += 1
	var errors := 0
	if total == 0 or files != total:
		printerr("levels zijn niet doorlopend genummerd (%d van %d gevonden)" % [total, files])
		errors += 1
	print("level  vakken  mensen  kleuren  winkans willekeurig  hebzuchtig wint")
	for id in range(1, total + 1):
		var msg := _check(id)
		if msg != "":
			printerr("FOUT level %d: %s" % [id, msg])
			errors += 1
	print("%d levels, %d fouten" % [total, errors])
	quit(1 if errors > 0 else 0)


func _check(id: int) -> String:
	var level := LevelData.load_level(id)
	if level == null:
		return "geen geldige JSON"
	if level.id != id:
		return "id komt niet overeen met de bestandsnaam"
	var problem := level.validate()
	if problem != "":
		return problem
	var solver := Solver.new(level)
	var root := solver.analyse(solver.start())
	if not root.ok:
		return "niet oplosbaar"
	# Speel de oplossing na met de echte spelregels.
	var game := GameState.new(level)
	for col: int in solver.solution():
		game.play(col)
	if not game.is_won():
		return "oplosser en spelregels zijn het oneens"
	# En vergelijk ze ook op willekeurige potjes.
	var rng := RandomNumberGenerator.new()
	rng.seed = id
	for n in 200:
		game = GameState.new(level)
		while not game.lost and not game.is_won():
			var c := rng.randi_range(0, game.tops.size() - 1)
			if not game.can_play(c):
				continue
			var after := game.tops.duplicate()
			after[c] += 1
			var expected := solver.fits(after)
			game.play(c)
			if expected == game.lost or (expected and game.waiting_count() != solver.waiting_after(after)):
				return "oplosser en spelregels verschillen bij %s" % after
	var zones := 0
	var kinds := {}
	for stack: Array in level.columns:
		zones += stack.size()
	for k in level.queue:
		kinds[k] = true
	print("%5d  %6d  %6d  %7d  %18.1f%%  %s" % [id, zones, level.queue.size(), kinds.size(),
		root.chance * 100.0, "ja" if solver.greedy_wins() else "nee"])
	return ""
