extends Node3D
## Verloop van het spel: level laden, winnen, verliezen, voortgang bewaren.

const SAVE := "user://slide.cfg"

var _board := Board.new()
var _hud := Hud.new()
var _sound := Sound.new()
var _level_id := 1
var _count := 0
var _done := {}
var _warmup := 4.0
var _measured := 0.0
var _measured_frames := 0
var _before_lowering := 0.0
var _tuning_done := false


func _ready() -> void:
	_count = Rules.count_levels()
	_read_progress()
	add_child(_sound)
	add_child(_board)
	add_child(_hud)
	_board.finished.connect(_on_finished)
	_board.progress.connect(_hud.set_progress)
	_hud.retry.connect(func() -> void: _start(_level_id))
	_hud.next.connect(func() -> void: _start(_level_id % _count + 1))
	_hud.settings_changed.connect(_write_progress)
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
	_board.load_level(id)
	_write_progress()


func _on_finished(won: bool) -> void:
	if won:
		_done[_level_id] = true
		_write_progress()
	Sound.play("win" if won else "lose")
	Sound.buzz(45 if won else 70)
	_hud.show_result(won)


func _unhandled_input(event: InputEvent) -> void:
	# Reageert op het neerzetten van de vinger, niet op het loslaten.
	if event is InputEventScreenTouch and event.pressed:
		_board.tap(event.position)
	elif event is InputEventScreenDrag:
		_board.drag(event.position)
	elif event is InputEventScreenTouch:
		_board.lift()


## Meet per 2 seconden. Onder 50 fps tekenen we op lagere resolutie; helpt dat niet
## (bijvoorbeeld een telefoon die zelf op 30 fps vastzet), dan zetten we het terug.
func _process(delta: float) -> void:
	_board.paused = _hud.is_open()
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
	if f.load(SAVE) != OK:
		return
	_level_id = clampi(int(f.get_value("game", "level", 1)), 1, maxi(_count, 1))
	_sound.music_on = f.get_value("sound", "music", true)
	_sound.effects_on = f.get_value("sound", "effects", true)
	_sound.buzz_on = f.get_value("sound", "buzz", true)
	for id: int in f.get_value("game", "done", []):
		_done[id] = true


func _write_progress() -> void:
	var f := ConfigFile.new()
	f.set_value("game", "level", _level_id)
	f.set_value("game", "done", _done.keys())
	f.set_value("sound", "music", _sound.music_on)
	f.set_value("sound", "effects", _sound.effects_on)
	f.set_value("sound", "buzz", _sound.buzz_on)
	f.save(SAVE)
