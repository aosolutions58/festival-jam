extends Node3D
## Verloop van het spel: level laden, winnen, verliezen, voortgang bewaren.

const SAVE := "user://festival.cfg"      # eigen bestand: de vorige versie staat op hetzelfde adres

var _board := Board.new()
var _hud := Hud.new()
var _sound := Sound.new()
var _level_id := 1
var _count := 0
var _save := SAVE
var _done := {}
var _wallet := Wallet.new()
var _teach := -1             # hulpje dat nu wordt uitgelegd
var _film_used := false      # één filmpje per poging voor extra tijd
var _warmup := 4.0
var _measured := 0.0
var _measured_frames := 0
var _before_lowering := 0.0
var _tuning_done := false
var _calm := false
var _full_speed := 0.0       # zo lang tekenen we al op volle snelheid


func _ready() -> void:
	_count = Rules.count_levels()
	_read_progress()
	add_child(_sound)
	add_child(_board)
	add_child(_hud)
	_board.finished.connect(_on_finished)
	_board.progress.connect(_hud.set_progress)
	_board.helped.connect(func(kind: int) -> void:
		if _teach == kind:
			# De eerste keer is gratis.
			_wallet.learned[kind] = true
			_teach = -1
			_board.teaching = false
		else:
			_wallet.use(kind)
		_write_progress()
		_refresh())
	_hud.boost.connect(_on_boost)
	_hud.film_seen.connect(func(kind: int) -> void:
		if kind < 0:
			_film_used = true
			_go_on()
		else:
			_wallet.stock[kind] += 1
			_write_progress()
			_hud.hide_overlay()
			_refresh())
	_hud.buy_time.connect(func() -> void:
		_wallet.coins -= Wallet.EXTRA_PRICE
		_write_progress()
		_go_on())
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
	_film_used = false
	_teach = _wallet.lesson(id)
	_board.teaching = _teach >= 0
	_write_progress()
	_refresh()
	_hud.show_bar(true)


func _refresh() -> void:
	_hud.set_wallet(_wallet, _board.puzzle.aiming, _teach)


func _go_on() -> void:
	_hud.hide_overlay()
	_board.go_on()
	_refresh()


func _on_boost(kind: int) -> void:
	var p := _board.puzzle
	if not _board.accept_input or p.done == p.total:
		return
	if _teach >= 0 and _teach != kind:
		return
	if p.aiming == kind:
		p.aim(-1)
	elif kind == Wallet.PAUSE and p.frozen > 0.0:
		return
	elif _teach != kind and not _wallet.can(kind):
		p.aim(-1)
		_hud.show_offer(kind)
	elif kind == Wallet.PAUSE:
		p.freeze()
		_board.helped.emit(kind)
	else:
		p.aim(kind)
	_refresh()


func _on_finished(won: bool) -> void:
	var reward := 0
	if won:
		reward = Wallet.reward(_level_id, not _done.has(_level_id))
		_wallet.coins += reward
		_done[_level_id] = true
		_write_progress()
	_refresh()
	if not won:
		Sound.play("lose")
		Sound.buzz(70)
	if won:
		_hud.show_win(reward)
	else:
		_hud.show_lose(_wallet.coins >= Wallet.EXTRA_PRICE, not _film_used)


## Elke aanraking, ook op een knop, maakt het beeld meteen weer vlot.
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_board.stay_busy(.6)
		_rest(false)


func _unhandled_input(event: InputEvent) -> void:
	# Reageert op het neerzetten van de vinger, niet op het loslaten.
	if event is InputEventScreenTouch and event.pressed:
		_board.tap(event.position)
	elif event is InputEventScreenDrag:
		_board.drag(event.position)
	elif event is InputEventScreenTouch:
		_board.lift()


## Staat alles stil, dan half zo vaak tekenen: scheelt warmte en batterij.
func _rest(calm: bool) -> void:
	if calm == _calm:
		return
	_calm = calm
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.calm = %s" % ("true" if calm else "false"))
	else:
		Engine.max_fps = 30 if calm else 60


## Meet per 2 seconden. Onder 50 fps tekenen we op lagere resolutie; helpt dat niet
## (bijvoorbeeld een telefoon die zelf op 30 fps vastzet), dan zetten we het terug.
func _process(delta: float) -> void:
	_board.paused = _hud.is_open()
	if _board._showing:
		_hud.show_bar(false)
	_rest(_board.is_calm() and not _hud.is_moving())
	_warmup -= delta
	_full_speed = 0.0 if _calm else _full_speed + delta
	# Alleen meten als we echt op volle snelheid tekenen.
	if _warmup > 0.0 or _tuning_done or _full_speed < .2:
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
	_wallet.coins = maxi(0, int(f.get_value("wallet", "coins", Wallet.START)))
	var stock: Array = f.get_value("wallet", "stock", [])
	for i in mini(stock.size(), _wallet.stock.size()):
		_wallet.stock[i] = maxi(0, int(stock[i]))
	var learned: Array = f.get_value("wallet", "learned", [])
	for i in mini(learned.size(), _wallet.learned.size()):
		_wallet.learned[i] = bool(learned[i])
	_sound.music_on = f.get_value("sound", "music", true)
	_sound.effects_on = f.get_value("sound", "effects", true)
	_sound.buzz_on = f.get_value("sound", "buzz", true)
	for id: int in f.get_value("game", "done", []):
		_done[id] = true


func _write_progress() -> void:
	var f := ConfigFile.new()
	f.set_value("game", "level", _level_id)
	f.set_value("game", "done", _done.keys())
	f.set_value("wallet", "coins", _wallet.coins)
	f.set_value("wallet", "stock", Array(_wallet.stock))
	f.set_value("wallet", "learned", Array(_wallet.learned))
	f.set_value("sound", "music", _sound.music_on)
	f.set_value("sound", "effects", _sound.effects_on)
	f.set_value("sound", "buzz", _sound.buzz_on)
	f.save(_save)
