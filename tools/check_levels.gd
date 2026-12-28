extends SceneTree
## Controleert of elk level kloppend en oplosbaar is.

func _init() -> void:
	var errors := 0
	var count := Rules.count_levels()
	for id in range(1, count + 1):
		var r := Rules.new(Rules.read(id))
		var all := r.grid()
		var people := 0
		for i in r.shapes.size():
			people += r.shapes[i].size()
			if not r.fits(i, r.at[i], all) or r.way_out(i, r.at[i], all) >= 0:
				errors += 1
				printerr("FOUT level %d: groep %d staat verkeerd" % [id, i])
		if all.size() != people + r.walls.size():
			errors += 1
			printerr("FOUT level %d: groepen over elkaar" % id)
		var steps := r.solve()
		errors += int(steps.is_empty())
		print("level %2d: %2d groepen, %2d mensen, %d poorten, %d bakken, %d op slot, %d pijlen, %d dubbel, %d poort dicht, %d kisten, %d smal, %s, %d keer opzij, %d s" % [id, r.shapes.size(), people, r.gates.size(), r.walls.size(), r.waits.filter(func(w: int) -> bool: return w > 0).size(),
			r.axes.filter(func(a: int) -> bool: return a > 0).size(), r.layers, r.gate_waits.filter(func(w: int) -> bool: return w > 0).size(),
			r.wall_waits.filter(func(w: int) -> bool: return w > 0).size(), r.gate_wide.count(1),
			"ONOPLOSBAAR" if steps.is_empty() else "%2d keer schuiven" % steps.size(),
			steps.filter(func(s: Array) -> bool: return s.size() == 3).size(), r.time])
	print("%d levels, %d fouten" % [count, errors])
	quit(1 if errors > 0 or count == 0 else 0)
