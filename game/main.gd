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
var _rivals := Rivals.new()
var direct := false          # tests: meteen in het level, zonder beginscherm
var _wins := 0               # sinds de laatste reclame
var _last_ad := 0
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
		if kind == -1:
			_film_used = true
			_go_on()
		elif kind == -2:
			_play_next()
		elif kind == -3:
			_wallet.add(Wallet.FILM_COINS, 0)
			_wallet.count_film(_today())
			_write_progress()
			_refresh()
			if _hud.is_open():
				_hud.show_shop()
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
	_hud.next.connect(_on_next)
	_hud.go_home.connect(func() -> void: _hud.change(_go_home))
	_hud.ranking.connect(func() -> void: _hud.show_ranking(_rivals.table(_now()), _rivals.began + Rivals.ROUND - _now()))
	_hud.buy.connect(_on_buy)
	_hud.settings_changed.connect(_write_progress)
	_hud.pick.connect(func(id: int) -> void:
		if id == 0:
			_hud.show_picker(_count, _level_id, _done)
		else:
			_hud.change(_start.bind(_level_id if id < 0 else id)))
	if OS.has_feature("web"):
		# Handig bij testen: ...?level=7
		var asked := str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('level') || ''")).to_int()
		if asked >= 1 and asked <= _count:
			_level_id = asked
			direct = true
	if direct:
		_start(_level_id)
	else:
		_go_home()


static func _now() -> int:
	return int(Time.get_unix_time_from_system())


static func _today() -> int:
	return _now() / 86400


func _go_home() -> void:
	# Net gewonnen? Dan staat de knop op het volgende level.
	if _done.has(_level_id) and _board.puzzle and _board.puzzle.done == _board.puzzle.total:
		_level_id = _level_id % _count + 1
	_teach = -1
	if _rivals.began == 0:
		_rivals.start(_now())
	_hud.hide_overlay()
	_hud.show_bar(false)
	_hud.show_home(true)
	_board.show_home(mini(16 + _done.size(), 72))
	_write_progress()
	_refresh()
	_hand_out()


## Wat er nog klaarligt: het cadeau per tien levels en de prijs van de vorige ranglijst.
func _hand_out() -> void:
	if _done.size() / Wallet.GIFT_EVERY > _wallet.gifts:
		_wallet.gifts += 1
		_give(Wallet.GIFT_COINS, 1, tr("GIFT"))
	elif _rivals.over(_now()):
		var place := _rivals.rank(_now())
		var played := _rivals.points > 0
		_rivals.start(_now())
		if played and Rivals.prize(place) > 0:
			_give(Rivals.prize(place), 0, tr("PLACE") % place)
		else:
			_write_progress()
			_refresh()


func _give(coins: int, help: int, note: String) -> void:
	_wallet.add(coins, help)
	_write_progress()
	_refresh()
	_hud.show_prize(coins, help, note, func() -> void:
		_hud.hide_overlay()
		if _hud.at_home:
			_hand_out())


## Nog geen echte betaling: dit is de testversie.
func _on_buy(id: String) -> void:
	for item in Wallet.SHOP:
		if item.id == id:
			_wallet.bought(id)
			_write_progress()
			_refresh()
			_hud.show_prize(item.coins, item.help, tr("NO_ADS") if id == "no_ads" else tr("THANKS"), _hud.show_shop)


func _on_next() -> void:
	var due := not _wallet.no_ads and _level_id >= Wallet.ADS_FROM and _wins >= Wallet.ADS_EVERY \
		and Time.get_ticks_msec() - _last_ad > Wallet.ADS_GAP * 1000.0
	if due:
		_wins = 0
		_last_ad = Time.get_ticks_msec()
		_hud._play_film(-2)
	else:
		_play_next()


func _play_next() -> void:
	_hud.change(_start.bind(_level_id % _count + 1))


func _start(id: int) -> void:
	_level_id = id
	_hud.show_home(false)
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
	_hud.films_left = _wallet.films_left(_today())
	_hud.set_wallet(_wallet, _board.puzzle.aiming if _board.puzzle else -1, _teach)
	if _hud.at_home:
		_hud._home.update(_level_id, _done.size(), _rivals.rank(_now()), _wallet, _hud.films_left)


func _go_on() -> void:
	_hud.hide_overlay()
	_board.go_on()
	_refresh()


func _on_boost(kind: int) -> void:
	var p := _board.puzzle
	if p == null or not _board.accept_input or p.done == p.total:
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
	if _rivals.began == 0:
		_rivals.start(_now())
	var before := _rivals.rank(_now())
	if won:
		_wins += 1
		# Punten: iedereen die je naar het feest bracht, en wat voor tijd over. Nog eens spelen telt half.
		var score := _board.crowd.people.size() + int(_board.puzzle._left / 3.0)
		_rivals.points += score if not _done.has(_level_id) else score / 2
		reward = Wallet.reward(_level_id, not _done.has(_level_id))
		_wallet.coins += reward
		_done[_level_id] = true
		_write_progress()
	_refresh()
	if not won:
		Sound.play("lose")
		Sound.buzz(70)
	if won:
		_hud.show_win(reward, _rivals.rank(_now()), before)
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
	_wallet.no_ads = f.get_value("wallet", "no_ads", false)
	_wallet.starter_bought = f.get_value("wallet", "starter", false)
	_wallet.film_day = f.get_value("wallet", "film_day", 0)
	_wallet.films = f.get_value("wallet", "films", 0)
	_rivals.began = f.get_value("rivals", "began", 0)
	_rivals.points = f.get_value("rivals", "points", 0)
	var learned: Array = f.get_value("wallet", "learned", [])
	for i in mini(learned.size(), _wallet.learned.size()):
		_wallet.learned[i] = bool(learned[i])
	_sound.music_on = f.get_value("sound", "music", true)
	_sound.effects_on = f.get_value("sound", "effects", true)
	_sound.buzz_on = f.get_value("sound", "buzz", true)
	for id: int in f.get_value("game", "done", []):
		_done[id] = true
	_wallet.gifts = f.get_value("wallet", "gifts", 0)


func _write_progress() -> void:
	var f := ConfigFile.new()
	f.set_value("game", "level", _level_id)
	f.set_value("game", "done", _done.keys())
	f.set_value("wallet", "coins", _wallet.coins)
	f.set_value("wallet", "stock", Array(_wallet.stock))
	f.set_value("wallet", "no_ads", _wallet.no_ads)
	f.set_value("wallet", "starter", _wallet.starter_bought)
	f.set_value("wallet", "film_day", _wallet.film_day)
	f.set_value("wallet", "films", _wallet.films)
	f.set_value("wallet", "gifts", _wallet.gifts)
	f.set_value("rivals", "began", _rivals.began)
	f.set_value("rivals", "points", _rivals.points)
	f.set_value("wallet", "learned", Array(_wallet.learned))
	f.set_value("sound", "music", _sound.music_on)
	f.set_value("sound", "effects", _sound.effects_on)
	f.set_value("sound", "buzz", _sound.buzz_on)
	f.save(_save)
