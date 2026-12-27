extends SceneTree
## Rekent de tijd van elk level opnieuw uit: godot --headless --path . -s tools/retime.gd
## Uitgangspunt: hoe lang schuift iemand die de oplossing al kent? Een goede speler (gemeten bij level 50-60)
## is ongeveer even snel. Daar komt een marge op; zware levels krijgen minder.

func _init() -> void:
	for id in range(2, Rules.count_levels() + 1):
		var r := Rules.new(Rules.read(id))
		var fast := 1.5
		for s: Array in r.solve():
			r.let_go()
			var way := r.route(s[0], r.at[s[0]], s[1], r.grid(s[0]))
			fast += (way.size() * 7 + 80) / 60.0
			r.at[s[0]] = s[1]
		var room := lerpf(2.0, 1.6, id / 10.0) if id < 10 else lerpf(1.6, 1.35, minf(1.0, (id - 10) / 20.0))
		var now := roundi(fast * room * [1.0, .92, .92][Wallet.hard(id)] / 5.0) * 5
		if now < fast * 1.18:
			now += 5                     # krap mag, onmogelijk niet
		var text := FileAccess.get_file_as_string(Rules.path(id))
		var was := int(r.time)
		now = mini(now, was)
		print("%d: %d -> %d s (snel: %.0f)" % [id, was, now, fast])
		FileAccess.open(Rules.path(id), FileAccess.WRITE).store_string(text.replace('"time":%d' % was, '"time":%d' % now))
	quit()
