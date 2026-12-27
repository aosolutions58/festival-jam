extends Node3D
## Verloop van het spel: level laden, winnen, verliezen, voortgang bewaren.

var _save := "user://progress.cfg"
var _trial := false          # de drie proefpuzzels: ...?spel=proef
var _board: Node3D
var _hud := Hud.new()
var _level_id := 1
var _count := 0
var _done := {}
var _warmup := 4.0
var _measured := 0.0
var _measured_frames := 0
var _before_lowering := 0.0
var _tuning_done := false


func _ready() -> void:
	_trial = OS.get_cmdline_user_args().has("proef")
	if OS.has_feature("web"):
		_trial = str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('spel') || ''")) == "proef"
	# Pas laden wat nodig is: elk spel heeft een eigen grondplaat.
	_board = load("res://proto/trial_board.gd" if _trial else "res://game/board.gd").new()
	if _trial:
		_save = "user://proef.cfg"
	_count = 3 if _trial else LevelData.count_levels()
	_read_progress()
	add_child(_board)
	add_child(_hud)
	_board.finished.connect(_on_finished)
	_board.progress.connect(_hud.set_progress)
	_hud.retry.connect(func() -> void: _start(_level_id))
	_hud.next.connect(func() -> void: _start(_level_id % _count + 1))
	_hud.pick.connect(func(id: int) -> void:
		if id == 0:
			_hud.show_picker(_count, _level_id, _done)
		else:
			_start(id))
	if OS.has_feature("web"):
		# Handig bij testen: ...?level=7
		var asked := str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('level') || ''")).to_int()
		if asked >= 1 and asked <= _count:
			_level_id = asked
	_start(_level_id)


func _start(id: int) -> void:
	_level_id = id
	_hud.hide_overlay()
	_hud.set_level(id)
	if _trial:
		_board.load_level(id)
	else:
		_board.load_level(LevelData.load_level(id))
	_write_progress()


func _on_finished(won: bool) -> void:
	if won:
		_done[_level_id] = true
		_write_progress()
	_hud.show_result(won)


func _unhandled_input(event: InputEvent) -> void:
	# Reageert op het neerzetten van de vinger, niet op het loslaten.
	if event is InputEventScreenTouch and event.pressed:
		_board.tap(event.position)
	elif _trial and event is InputEventScreenDrag:
		_board.drag(event.position)
	elif _trial and event is InputEventScreenTouch:
		_board.lift()


## Meet per 2 seconden. Onder 50 fps tekenen we op lagere resolutie; helpt dat niet
## (bijvoorbeeld een telefoon die zelf op 30 fps vastzet), dan zetten we het terug.
func _process(delta: float) -> void:
	_warmup -= delta
	if _warmup > 0.0 or _tuning_done:
		return
	_measured += delta
	_measured_frames += 1
	if _measured < 2.0:
		return
	var average := _measured / _measured_frames
	_measured = 0.0
	_measured_frames = 0
	var vp := get_viewport()
	if _before_lowering > 0.0 and average > _before_lowering * .92:
		vp.scaling_3d_scale = 1.0
		_tuning_done = true
	elif average > 1.0 / 50.0 and vp.scaling_3d_scale > .6:
		_before_lowering = average
		vp.scaling_3d_scale -= .2
	else:
		# Goed genoeg: vastzetten. Later omschakelen geeft zelf een hapering.
		_tuning_done = true


func _read_progress() -> void:
	var f := ConfigFile.new()
	if f.load(_save) != OK:
		return
	_level_id = clampi(int(f.get_value("game", "level", 1)), 1, maxi(_count, 1))
	for id: int in f.get_value("game", "done", []):
		_done[id] = true


func _write_progress() -> void:
	var f := ConfigFile.new()
	f.set_value("game", "level", _level_id)
	f.set_value("game", "done", _done.keys())
	f.save(_save)
