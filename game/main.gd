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
var _store := Store.new()
var _paid := []                          # kenmerken van aankopen die al gegeven zijn
var _rivals := Rivals.new()
var _cards := Cards.new()
# Voor het profiel; blijft op het toestel.
var _stats := {"face": 0, "tries": 0, "wins": 0, "people": 0, "streak": 0, "best_streak": 0, "best_place": 0}
var _paid_life := false      # deze poging heeft al een leven gekost
var direct := false          # tests: meteen in het level, zonder beginscherm
var _wins := 0               # sinds de laatste reclame
var _won := 0                            # laatste winst, kan nog verdubbeld
var _last_ad := 0
var _double := false                     # startvoordeel: deze winst telt dubbel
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
	_hud.board = _board
	add_child(_store)
	_hud.store = _store
	_store.film_closed.connect(_hud.film_over)
	_store.between_closed.connect(func() -> void: _hud.film_over(true))
	_store.bought.connect(_on_paid)
	_store.buy_stopped.connect(func(pending: bool) -> void:
		if pending:
			_hud.toast(tr("PENDING")))
	_store.prices_known.connect(func() -> void:
		if _hud.is_open() and _hud._page_tab == Home.Tab.SHOP:
			_hud.pages.show_shop())
	_store.start_shop()
	get_tree().quit_on_go_back = false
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
				_hud.pages.show_shop()
		elif kind == -4:
			_wallet.lives = mini(_wallet.lives + 1, Wallet.LIVES)
			_write_progress()
			_hud.hide_overlay()
			_refresh()
		elif kind == -5:
			_wallet.coins += _won
			_won = 0
			# Net een filmpje gezien: dan niet ook nog reclame voor het volgende level.
			_wins = 0
			_last_ad = Time.get_ticks_msec()
			_write_progress()
			_refresh()
			_hud.win_doubled()
		else:
			_wallet.stock[kind] += 1
			_write_progress()
			_hud.hide_overlay()
			_refresh())
	_hud.buy_time.connect(func() -> void:
		_wallet.coins -= Wallet.EXTRA_PRICE
		_write_progress()
		_go_on())
	_hud.retry.connect(func() -> void: _leave(_prepare.bind(_level_id)))
	_hud.next.connect(_on_next)
	_hud.go_home.connect(func() -> void: _leave(func() -> void: _hud.change(_go_home)))
	_hud.tab.connect(_on_tab)
	_hud.profile.connect(func() -> void: _hud.pages.show_profile(_reached(), _stats, _cards, func(face: int) -> void:
		_stats.face = face
		_write_progress()
		_refresh()))
	_hud.build.connect(func(which: int) -> void:
		var price: int = Festival.ITEMS[which].price
		if _wallet.coins < price or _board.festival.built.has(which):
			return
		_wallet.coins -= price
		_board.festival.build(which)
		_write_progress()
		_hud.hide_overlay()
		_refresh())
	_hud.hearts.connect(func() -> void: _hud.pages.show_lives())
	_hud.fill_lives.connect(func() -> void:
		_wallet.coins -= _wallet.lives_price()
		_wallet.lives = Wallet.LIVES
		Sound.play("win")
		_write_progress()
		_hud.hide_overlay()
		_refresh())
	_hud.buy_boon.connect(func(kind: int) -> void:
		_wallet.coins -= Wallet.BOON_PRICE[kind]
		_wallet.boons[kind] += 1
		Sound.play("unlock")
		_write_progress()
		_refresh())
	_hud.begin.connect(func(id: int, picks: Array) -> void: _hud.change(_start.bind(id, picks)))
	_hud.buy.connect(_on_buy)
	_hud.settings_changed.connect(_write_progress)
	_hud.play.connect(func() -> void:
		if _all_done():
			_level_id = _surprise()
		_leave(_prepare.bind(_level_id)))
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


## Verste level dat je kunt spelen: jouw niveau.
func _reached() -> int:
	var far := 0
	for id: int in _done:
		far = maxi(far, id)
	return clampi(maxi(far + 1, 1 if direct else _level_id), 1, _count)


func _all_done() -> bool:
	return _done.has(_count) and _done.size() >= _count


## Alles gehaald: telkens een ander level uit de moeilijkste helft.
func _surprise() -> int:
	var id := _level_id
	while id == _level_id:
		id = randi_range(_count / 2, _count)
	return id


## Weg uit een level dat al begonnen is, kost een leven; dat vragen we eerst, behalve als de tijd om is.
func _leave(then: Callable) -> void:
	var p := _board.puzzle
	if p == null or _paid_life or not p._started or p.done == p.total or _wallet.endless(_now()):
		then.call()
	elif p._left <= 0.0:
		_pay_life()
		then.call()
	else:
		_hud.pages.show_quit(func() -> void:
			_pay_life()
			then.call())


func _pay_life() -> void:
	_paid_life = true
	_stats.streak = 0
	_wallet.lose_life(_now())
	_write_progress()


## Geen levens meer? Dan naar huis, met de keuze om er een te halen.
func _try(id: int, picks: Array = []) -> void:
	if _wallet.can_play(_now()):
		_start(id, picks)
		return
	_level_id = id
	if not _hud.at_home:
		_go_home()
	_hud.pages.show_lives()


## Eerst startvoordelen kiezen, zodra je er een hebt.
func _prepare(id: int) -> void:
	if not _wallet.can_play(_now()):
		_try(id)
	elif id < Wallet.BOON_FROM[0]:
		_hud.change(_start.bind(id))
	else:
		_hud.pages.show_ready(id, _reward(id))


func _on_tab(which: int) -> void:
	match which:
		Home.Tab.SHOP:
			_hud.pages.show_shop()
		Home.Tab.RANKING:
			_hud.pages.show_ranking(_rivals.table(_now(), _stats.face), _rivals.began + Rivals.ROUND - _now())
		Home.Tab.CARDS:
			_hud.pages.show_cards(_cards)
		Home.Tab.FESTIVAL:
			_hud.pages.show_build(_board.festival)
		_:
			_hud.hide_overlay()


func _go_home() -> void:
	# Net gewonnen? Dan staat de knop op het volgende level.
	if _done.has(_level_id) and _board.puzzle and _board.puzzle.done == _board.puzzle.total:
		_level_id = _level_id % _count + 1
	# Overgeslagen of al gehaald, en er zijn (weer) nieuwe levels: daar verder.
	if not direct and _done.has(_level_id) and not _all_done():
		_level_id = _reached()
	_teach = -1
	if _rivals.began == 0:
		_rivals.start(_now())
	_hud.hide_overlay()
	_hud.show_bar(false)
	_hud.show_home(true)
	_board.set_place(_level_id)
	if _reached() > Store.ADS_AFTER:
		_store.start_ads()
	_board.show_home(mini(30 + _done.size(), 56))
	_write_progress()
	_refresh()
	_hand_out()


## Wat er nog klaarligt: het cadeau per tien levels en de prijs van de vorige ranglijst.
func _hand_out() -> void:
	if _done.size() / Wallet.GIFT_EVERY > _wallet.gifts:
		_wallet.gifts += 1
		_give(Wallet.GIFT_COINS, 1, tr("GIFT"), (_wallet.gifts - 1) % 3)
	elif _cards.full_sets() > _cards.paid:
		_cards.paid += 1
		_give(Cards.SET_COINS, 1, tr("SET_DONE"), Wallet.ARTIST)
	elif _rivals.over(_now()):
		var place := _rivals.rank(_now())
		var played := _rivals.points > 0
		_rivals.start(_now())
		if played and Rivals.prize(place) > 0:
			_give(Rivals.prize(place), 0, tr("PLACE") % place)
		else:
			_write_progress()
			_refresh()


func _give(coins: int, help: int, note: String, kind := -1) -> void:
	_wallet.add(coins, help, kind)
	_write_progress()
	_refresh()
	_hud.show_prize(coins, help, note, func() -> void:
		_hud.hide_overlay()
		if _hud.at_home:
			_hand_out(), 0, kind)


## Echte aankoop. Eerst geven en bewaren, dan pas aan Google melden dat het klaar is: valt het spel ertussen
## uit, dan komt de aankoop bij de volgende start gewoon weer langs en krijg je hem niet dubbel.
func _on_paid(id: String, token: String, before: bool) -> void:
	var once := Wallet.ONCE.has(id)
	if before and once:
		_wallet.restore(id)
		_write_progress()
		_refresh()
		return
	var fresh := not _paid.has(token)
	if fresh:
		_paid.append(token)
		if _paid.size() > 60:
			_paid.pop_front()
		_on_buy(id)
	if _write_progress():
		_store.finish(token, not once)


## Testversie: geen echte betaling.
func _on_buy(id: String) -> void:
	for item in Wallet.SHOP:
		if item.id == id:
			_wallet.bought(id, _now())
			_write_progress()
			_refresh()
			_hud.show_prize(item.coins, item.help, tr("NO_ADS") if id == "no_ads" else tr("THANKS"), _hud.pages.show_shop, item.hours)


func _on_next() -> void:
	var due := not _wallet.no_ads and _level_id >= Wallet.ADS_FROM and _wins >= Wallet.ADS_EVERY and _store.between_ready() \
		and Time.get_ticks_msec() - _last_ad > Wallet.ADS_GAP * 1000.0
	if due:
		_wins = 0
		_last_ad = Time.get_ticks_msec()
		_hud._play_film(-2)
	else:
		_play_next()


func _play_next() -> void:
	if _level_id == _count and _done.has(_count):
		_hud.pages.show_more(_count, func() -> void: _hud.change(_go_home))
		return
	if _all_done():
		_prepare(_surprise())
		return
	_prepare(_level_id % _count + 1)


func _start(id: int, picks: Array = []) -> void:
	_level_id = id
	_hud.show_home(false)
	_hud.hide_overlay()
	_hud.set_level(id)
	_board.load_level(id)
	_film_used = false
	_paid_life = false
	_stats.tries += 1
	_double = false
	_teach = _wallet.lesson(id)
	_board.teaching = _teach >= 0
	picks.sort()
	for n in picks.size():
		if _wallet.boons[picks[n]] <= 0:
			continue
		_wallet.boons[picks[n]] -= 1
		match picks[n]:
			Wallet.Boon.TIME:
				_board.after(.6, _board.puzzle.more_time.bind(Wallet.BOON_TIME))
			Wallet.Boon.FLYING:
				for g in Wallet.BOON_GROUPS:
					_board.after(.9 + .5 * g, _board.puzzle.head_start)
			Wallet.Boon.DOUBLE:
				_double = true
	_write_progress()
	_refresh()
	_hud.show_bar(true)


func _refresh() -> void:
	_hud.films_left = _wallet.films_left(_today())
	_hud.set_wallet(_wallet, _board.puzzle.aiming if _board.puzzle else -1, _teach)
	if _hud.at_home:
		_hud._home.update(_level_id, _reached(), _done.size(), _rivals.rank(_now()), _stats.face, _all_done())
		_hud._home.update_build(_board.festival, _wallet.coins)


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


## Wat winnen oplevert, zonder verdubbelen.
func _reward(id: int) -> int:
	return Wallet.reward(id, not _done.has(id)) + (0 if _done.has(id) else Festival.PER_WIN * _board.festival.built.size())


func _on_finished(won: bool) -> void:
	var reward := 0
	var double := won and _level_id >= Wallet.DOUBLE_FROM and not _done.has(_level_id)
	if _rivals.began == 0:
		_rivals.start(_now())
	var before := _rivals.rank(_now())
	var card: Array = []
	if won:
		_wins += 1
		_stats.wins += 1
		_stats.streak += 1
		_stats.best_streak = maxi(_stats.best_streak, _stats.streak)
		_stats.people += _board.crowd.people.size()
		# Punten: iedereen die je naar het feest bracht, en wat voor tijd over. Nog eens spelen telt half.
		var score := _board.crowd.people.size() + int(_board.puzzle._left / 3.0)
		_rivals.points += score if not _done.has(_level_id) else score / 2
		reward = _reward(_level_id)
		if _double:
			reward *= 2
		_wallet.coins += reward
		_won = reward
		if not _done.has(_level_id):
			card = _cards.draw()
			_wallet.coins += 0 if card[1] else Cards.DOUBLE
		_done[_level_id] = true
		var place := _rivals.rank(_now())
		if _stats.best_place == 0 or place < _stats.best_place:
			_stats.best_place = place
		_write_progress()
	_refresh()
	if _reached() > Store.ADS_AFTER:
		_store.start_ads()
	if not won:
		Sound.play("lose")
		Sound.buzz(70)
	if won:
		var ranked := _reached() >= Wallet.RANKING_FROM
		_hud.show_win(reward, _rivals.rank(_now()) if ranked else 0, before, card, double, _double)
	else:
		_hud.show_lose(_wallet.coins >= Wallet.EXTRA_PRICE, not _film_used)


## Terugknop van Android: venster dicht, dan naar huis, dan pas weg.
func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_GO_BACK_REQUEST or _hud.is_showing_film() or _hud._curtain.color.a > 0.0:
		return
	Sound.play("button")
	if _hud.is_open():
		if _hud.at_home or _board.accept_input:
			_hud.hide_overlay()
		else:
			_hud.go_home.emit()
	elif _hud.at_home:
		get_tree().quit()
	elif not _board._showing:
		_hud.go_home.emit()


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
	# Bestand kapot of half geschreven? Dan de vorige keer.
	if f.load(_save) != OK or not f.has_section("game"):
		f = ConfigFile.new()
		if f.load(_save + ".oud") != OK:
			return
	_level_id = clampi(int(f.get_value("game", "level", 1)), 1, maxi(_count, 1))
	_wallet.coins = maxi(0, int(f.get_value("wallet", "coins", Wallet.START)))
	var stock: Array = f.get_value("wallet", "stock", [])
	for i in mini(stock.size(), _wallet.stock.size()):
		_wallet.stock[i] = maxi(0, int(stock[i]))
	var boons: Array = f.get_value("wallet", "boons", [])
	for i in mini(boons.size(), _wallet.boons.size()):
		_wallet.boons[i] = maxi(0, int(boons[i]))
	_wallet.no_ads = f.get_value("wallet", "no_ads", false)
	for id: String in f.get_value("wallet", "owned", []):
		_wallet.owned[id] = true
	_paid = f.get_value("wallet", "paid", [])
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
	_wallet.lives = clampi(int(f.get_value("wallet", "lives", Wallet.LIVES)), 0, Wallet.LIVES)
	_wallet.life_from = f.get_value("wallet", "life_from", 0)
	_wallet.endless_until = f.get_value("wallet", "endless", 0)
	for i: int in f.get_value("game", "festival", []):
		_board.festival.built[i] = true
	_cards.paid = f.get_value("cards", "paid", 0)
	for id: int in f.get_value("cards", "have", []):
		_cards.have[id] = true
	var stats: Dictionary = f.get_value("game", "stats", {})
	for key: String in _stats:
		_stats[key] = int(stats.get(key, _stats[key]))
	if stats.is_empty():
		# Van voor er een profiel was: wat je al haalde, telt mee.
		for id: int in _done:
			_cards.draw()
			_stats.wins += 1
			_stats.tries += 1
			for shape: Array in Rules.new(Rules.read(id)).shapes:
				_stats.people += shape.size()


## Schrijft eerst een nieuw bestand en wisselt dan om: nooit een half bestand, ook niet bij een lege batterij.
func _write_progress() -> bool:
	var f := ConfigFile.new()
	f.set_value("game", "level", _level_id)
	f.set_value("game", "done", _done.keys())
	f.set_value("wallet", "coins", _wallet.coins)
	f.set_value("wallet", "stock", Array(_wallet.stock))
	f.set_value("wallet", "boons", Array(_wallet.boons))
	f.set_value("wallet", "no_ads", _wallet.no_ads)
	f.set_value("wallet", "owned", _wallet.owned.keys())
	f.set_value("wallet", "paid", _paid)
	f.set_value("wallet", "film_day", _wallet.film_day)
	f.set_value("wallet", "films", _wallet.films)
	f.set_value("wallet", "gifts", _wallet.gifts)
	f.set_value("wallet", "lives", _wallet.lives)
	f.set_value("wallet", "life_from", _wallet.life_from)
	f.set_value("wallet", "endless", _wallet.endless_until)
	f.set_value("cards", "have", _cards.have.keys())
	f.set_value("cards", "paid", _cards.paid)
	f.set_value("game", "stats", _stats)
	f.set_value("game", "festival", _board.festival.built.keys())
	f.set_value("rivals", "began", _rivals.began)
	f.set_value("rivals", "points", _rivals.points)
	f.set_value("wallet", "learned", Array(_wallet.learned))
	f.set_value("sound", "music", _sound.music_on)
	f.set_value("sound", "effects", _sound.effects_on)
	f.set_value("sound", "buzz", _sound.buzz_on)
	if f.save(_save + ".nieuw") != OK:
		return false
	if FileAccess.file_exists(_save):
		DirAccess.rename_absolute(_save, _save + ".oud")
	return DirAccess.rename_absolute(_save + ".nieuw", _save) == OK

