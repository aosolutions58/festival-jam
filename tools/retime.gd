extends SceneTree
## Rekent de tijd van elk level opnieuw uit: godot --headless --path . -s tools/retime.gd
## Uitgangspunt: hoe lang schuift iemand die de oplossing al kent? Een goede speler (gemeten in level 50-60)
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
		var room := lerpf(2.2, 1.8, id / 10.0) if id < 10 else lerpf(1.8, 1.55, minf(1.0, (id - 10) / 20.0))
		# Minstens 14 seconden over: wie moet nadenken, moet het ook kunnen halen.
		var now := ceili(maxf(fast * room * (.88 if r.cols > 6 else [1.0, .94, .94][Wallet.hard(id)]), fast + 14.0) / 5.0 - .3) * 5
		var text := FileAccess.get_file_as_string(Rules.path(id))
		var was := int(r.time)
		print("%d: %d -> %d s (snel: %.0f)" % [id, was, now, fast])
		FileAccess.open(Rules.path(id), FileAccess.WRITE).store_string(text.replace('"time":%d' % was, '"time":%d' % now))
	quit()
