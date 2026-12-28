extends SceneTree
## Schermfoto's voor de winkel, per taal (daarna tools/store_shots.py):
##   godot --path . --rendering-method gl_compatibility --fixed-fps 60 -s tools/store_shots.gd -- nl /pad/naar/map

var m: Node
var n := 0
var arg := OS.get_cmdline_user_args()


func _init() -> void:
	_go.call_deferred()


func snap(w: int) -> void:
	RenderingServer.render_loop_enabled = false
	for i in w:
		await process_frame
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	n += 1
	root.get_texture().get_image().save_png("%s/%s_%d.png" % [arg[1], arg[0], n])


func _go() -> void:
	TranslationServer.set_locale(arg[0])
	root.size = Vector2i(900, 1720)
	m = load("res://game/main.tscn").instantiate()
	m._save = "user://shots_%s.cfg" % arg[0]
	root.add_child(m)
	for i in range(1, 38):
		m._done[i] = true
		m._cards.draw()
	m._wallet.learned.fill(true)
	m._wallet.gifts = 9
	m._wallet.coins = 2650
	m._cards.paid = 9
	for i in 12:
		m._board.festival.built[i] = true
	m._start(24)
	await snap(110)
	m._start(75)
	await snap(110)
	m._start(85)
	await snap(110)
	m._level_id = 38
	m._go_home()
	await snap(90)
	m._board.festival.built.erase(11)
	m._board.festival.built.erase(10)
	m._on_tab(Home.Tab.FESTIVAL)
	await snap(50)
	m._on_tab(Home.Tab.CARDS)
	await snap(50)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(m._save))
	quit()
