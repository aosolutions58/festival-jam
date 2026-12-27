extends SceneTree
## Doet expres raar met het hele spel: menu's tijdens slepen, steeds wisselen, scherm draaien, tijd op.
## Elke scriptfout telt; er mag ook niets achterblijven in het geheugen.
##   godot --headless --fixed-fps 60 --path . -s tools/stresstest.gd -- 1
func _init() -> void: _go.call_deferred()
var m
var rng := RandomNumberGenerator.new()
func touch(p: Vector2, on: bool) -> void:
	var e := InputEventScreenTouch.new(); e.position = p; e.pressed = on; root.push_input(e, true)
func _go() -> void:
	rng.seed = int((OS.get_cmdline_user_args() + PackedStringArray(["1"]))[0])
	root.size = Vector2i(1080, 2000)
	m = load("res://game/main.tscn").instantiate()
	m.direct = true
	m._save = "user://stresstest.cfg"
	root.add_child(m)
	for i in 30: await process_frame
	var nodes0 := 0
	var wins := [0]
	m._board.finished.connect(func(w: bool) -> void: wins[0] += int(w))
	for n in 260:
		var b = m._board
		match rng.randi_range(0, 15):
			0: m._hud.retry.emit()
			1: m._start(rng.randi_range(1, 30))
			2: m._hud.show_settings()
			3: m._hud.pages.show_build(b.festival)
			4: m._hud.hide_overlay()
			5: root.size = [Vector2i(1080, 2000), Vector2i(800, 900), Vector2i(1500, 1000), Vector2i(1080, 2340)][rng.randi_range(0, 3)]
			6:
				if b.puzzle:
					b.puzzle._left = minf(b.puzzle._left, 1.0); b.puzzle._started = true
			7, 8: m._hud.boost.emit(rng.randi_range(0, 2))
			9: m._wallet.coins = rng.randi_range(0, 200)
			_:
				var p := Vector2(rng.randf_range(0, root.size.x), rng.randf_range(0, root.size.y))
				touch(p, true)
				for k in 8:
					var e := InputEventScreenDrag.new(); e.position = p + Vector2(rng.randf_range(-300, 300), rng.randf_range(-300, 300)); root.push_input(e, true)
					await process_frame
				if rng.randf() < .8: touch(p, false)
		if n % 9 == 0 and b.accept_input:
			for i in b.puzzle.total:      # snel oplossen
				if b.puzzle.done == b.puzzle.total: break
				var s: Array = b.puzzle.rules.solve(60)
				if s.is_empty(): break
				if b.puzzle._held >= 0: b.lift()
				if b.puzzle.rules.at[s[0][0]] == null: break
				b.puzzle.rules.at[s[0][0]] = s[0][1]; b.puzzle._look = true
				for k in 20: await process_frame
			if rng.randf() < .7:
				for k in 330: await process_frame
		for k in rng.randi_range(1, 25): await process_frame
		if n == 60: nodes0 = get_node_count()
	m._start(1)
	for k in 30: await process_frame
	print("stress klaar, gewonnen ", wins[0], ", nodes ", nodes0, " -> ", get_node_count(), ", geheugen ", int(Performance.get_monitor(Performance.MEMORY_STATIC) / 1e6), " MB, losse ", Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	# Eén level telt hooguit zo'n 150 onderdelen.
	quit(0 if wins[0] > 2 and get_node_count() < 200 else 1)
