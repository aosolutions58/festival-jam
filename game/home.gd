class_name Home
extends Control
## Beginscherm: het podium met je eigen publiek, de speelknop en het cadeau. `frame` hoort erbij maar blijft
## ook boven de bladen staan: profiel, munten en levens bovenin, tabbladen onderin.

enum Tab { SHOP, RANKING, HOME, CARDS, FESTIVAL }
const NAMES := ["TAB_SHOP", "TAB_RANKING", "TAB_HOME", "TAB_CARDS", "TAB_FESTIVAL"]
const PICTURES := ["shop", "trophy", "stage", "cards", "wheel"]
const BAR := 190.0
const TOP := 150.0
const LOGO := preload("res://game/art/logo.png")
const BLUE := Color("2b3d66")

var hud: Hud
var frame := Control.new()
var tab := Tab.HOME
var inset := 0.0                         # rand van het scherm: camera boven, balkje onder
var under := 0.0
var _purse: JuicyButton
var _hearts: JuicyButton
var _gear: JuicyButton
var _face := Control.new()
var _play: JuicyButton
var _gift := Control.new()
var _can_build := false                  # genoeg munten voor iets nieuws
var _bar := Control.new()
var _part := 0
var _all_done := false                   # laatste level gehaald: verrassingslevels tot er nieuwe zijn
var _logo := Control.new()
var _logo_fits := false
var _logo_free := true
var _level := 1
var _who := 0
var _place := 0
var _up: Array[float] = [0.0, 0.0, 1.0, 0.0, 0.0]
var _speed: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
var _left := 0.0


func _init(owner_hud: Hud) -> void:
	hud = owner_hud


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	frame.mouse_filter = MOUSE_FILTER_IGNORE
	_face.size = Vector2(150, 160)
	_face.draw.connect(_draw_me)
	_face.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			Sound.play("button")
			hud.profile.emit())
	frame.add_child(_face)
	_purse = hud._button(frame, Vector2(310, 116), Vector2.ZERO, Palette.CREAM, JuicyButton.Icon.COINS)
	_purse.pressed.connect(func() -> void: hud.tab.emit(Tab.SHOP))
	_hearts = hud._button(frame, Vector2(360, 116), Vector2.ZERO, Palette.CREAM, JuicyButton.Icon.LIVES)
	_hearts.pressed.connect(func() -> void: hud.hearts.emit())
	_gear = hud._button(frame, Vector2(116, 116), Vector2.ZERO, Palette.CREAM, JuicyButton.Icon.GEAR)
	_gear.pressed.connect(func() -> void: hud.show_settings())
	_bar.draw.connect(_draw_bar)
	_bar.gui_input.connect(_on_bar)
	frame.add_child(_bar)
	_logo.mouse_filter = MOUSE_FILTER_IGNORE
	_logo.draw.connect(func() -> void: _logo.draw_texture_rect(LOGO, Rect2(Vector2.ZERO, _logo.size), false))
	add_child(_logo)
	_gift.size = Vector2(700, 96)
	_gift.mouse_filter = MOUSE_FILTER_IGNORE
	_gift.draw.connect(_draw_gift)
	add_child(_gift)
	_play = hud._button(self, Vector2(620, 220), Vector2.ZERO, Palette.GOOD, JuicyButton.Icon.NONE)
	_play.ink = Palette.CREAM
	_play.pulse = .018
	_play.pressed.connect(func() -> void: hud.play.emit())


func update_build(festival: Festival, coins: int) -> void:
	var i := festival.next()
	# Luchtballon, reuzenrad, achtbaan, kasteel en zeppelin staan waar het logo hangt: die gaan voor.
	_logo_free = not [5, 6, 9, 10, 11].any(func(n: int) -> bool: return festival.built.has(n))
	_logo.visible = _logo_fits and _logo_free
	_can_build = i >= 0 and coins >= Festival.ITEMS[i].price
	_bar.queue_redraw()


func arrange(screen: Vector2, top: float, low: float) -> void:
	inset = top
	under = low
	var width := minf(screen.x, 1080.0)
	var left := (screen.x - width) / 2
	_face.position = Vector2(left + 28, top + 4)
	_purse.position = Vector2(left + 200, top + 20)
	_hearts.position = Vector2(left + 532, top + 20)
	_gear.position = Vector2(left + width - 152, top + 20)
	_bar.position = Vector2(0, screen.y - BAR - low)
	_bar.size = Vector2(screen.x, BAR + low)
	_play.position = Vector2(screen.x / 2 - 310, screen.y - BAR - low - 300)
	_gift.position = Vector2(screen.x / 2 - 350, screen.y - BAR - low - 425)
	# Het logo past in de lucht boven het podium; op een kort scherm laten we het weg.
	var room := (screen.y - top) * .5 - 480.0
	var tall := clampf(room, 0.0, 330.0)
	_logo_fits = tall > 120.0
	_logo.visible = _logo_fits and _logo_free
	_logo.size = Vector2(tall * LOGO.get_width() / LOGO.get_height(), tall)
	_logo.position = Vector2((screen.x - _logo.size.x) / 2, top + TOP + 28)
	_bar.queue_redraw()


func update(level: int, reached: int, done: int, place: int, who: int, all_done := false) -> void:
	_all_done = all_done
	_play.text = tr("SURPRISE") if all_done else tr("LEVEL") % level
	_play.color = Color("7d48dc") if all_done else [Palette.GOOD, Color("ee7a1e"), Color("c9302c")][Wallet.hard(level)]
	_part = done % Wallet.GIFT_EVERY
	_level = reached
	_place = place
	_who = who
	for c: Control in [_play, _gift, _face, _bar]:
		c.queue_redraw()
	_clock()


## Munten en levens; de tijd tot het volgende leven telt af.
func _clock() -> void:
	var w := hud._wallet
	var now := int(Time.get_unix_time_from_system())
	w.refresh_lives(now)
	var n := -1 if w.endless(now) else w.lives
	var t := hud.pages.time_text(w.endless_until - now) if n < 0 else tr("FULL") if n == Wallet.LIVES else hud.pages.time_text(w.life_left(now))
	if _hearts.count != n or _hearts.text != t:
		_hearts.count = n
		_hearts.text = t
		_hearts.queue_redraw()
	if _purse.text != str(w.coins):
		_purse.text = str(w.coins)
		_purse.queue_redraw()


func _process(delta: float) -> void:
	if not frame.visible:
		return
	_left -= delta
	if _left < 0.0:
		_left = .25
		_clock()
	var moved := false
	for i in 5:
		var want := 1.0 if i == tab else 0.0
		if absf(_up[i] - want) > .002 or absf(_speed[i]) > .02:
			# Veer: schiet er net overheen en komt tot rust.
			var step := minf(delta, .02)
			_speed[i] += ((want - _up[i]) * 420.0 - _speed[i] * 26.0) * step
			_up[i] += _speed[i] * step
			moved = true
	if moved:
		hud.keep_moving(150)
		_bar.queue_redraw()


func locked(i: int) -> int:
	var from: int = {Tab.RANKING: Wallet.RANKING_FROM, Tab.CARDS: Wallet.CARDS_FROM}.get(i, 0)
	return from if _level < from else 0


func _on_bar(e: InputEvent) -> void:
	if not (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT):
		return
	var i := clampi(int(e.position.x / _bar.size.x * 5.0), 0, 4)
	if i != tab or hud.is_open():
		Sound.play("button")
		Sound.buzz(8)
		hud.tab.emit(i)


func _draw_me() -> void:
	hud._box(_face, Rect2(5, 9, 140, 136), BLUE.darkened(.4), 40)
	Ui.box(_face, Rect2(5, 0, 140, 136), BLUE.lightened(.1), 40, Ui.Shape.BUTTON)
	Ui.box(_face, Rect2(16, 11, 118, 114), Color("b9d3e6"), 32, Ui.Shape.WELL)
	hud.pages.face(_face, Vector2(75, 64), _who, 1.15)
	Ui.box(_face, Rect2(32, 110, 86, 50), Color("ffc02e"), 25, Ui.Shape.BUTTON)
	hud._text(_face, Vector2(75, 134), str(_level), 40, Palette.INK)


## Nog zoveel levels tot het cadeau.
func _draw_gift() -> void:
	Ui.shadow(_gift, Rect2(Vector2.ZERO, _gift.size), 48, .2, 8)
	hud._box(_gift, Rect2(Vector2(0, 7), _gift.size), Palette.CREAM.darkened(.25), 48)
	Ui.box(_gift, Rect2(Vector2.ZERO, _gift.size), Palette.CREAM, 48, Ui.Shape.BUTTON)
	if _all_done:
		hud._text(_gift, Vector2(350, 46), tr("MORE_SOON"), 46, Palette.INK, 640)
		return
	Ui.box(_gift, Rect2(30, 28, 430, 40), Color("cfc7b4"), 20, Ui.Shape.WELL)
	if _part > 0:
		Ui.box(_gift, Rect2(30, 28, maxf(40, 430.0 * _part / Wallet.GIFT_EVERY), 40), Color("ffc02e"), 20, Ui.Shape.BUTTON)
	hud._text(_gift, Vector2(535, 48), "%d/%d" % [_part, Wallet.GIFT_EVERY], 44, Palette.INK)
	Ui.icon(_gift, "gift", Vector2(638, 36), 128)


func _draw_bar() -> void:
	var w := _bar.size.x / 5.0
	Ui.box(_bar, Rect2(-40, 0, _bar.size.x + 80, _bar.size.y + 80), BLUE.darkened(.08), 46, Ui.Shape.BUTTON)
	for i in 5:
		var up := clampf(_up[i], 0.0, 1.2)
		if up > .01:
			var rect := Rect2(i * w - 6, 6 - 46 * up, w + 12, _bar.size.y + 90)
			Ui.shadow(_bar, rect, 46, .3 * minf(up, 1.0), 0)
			Ui.box(_bar, rect, Color(BLUE.lightened(.2), minf(up * 2.0, 1.0)), 46, Ui.Shape.BUTTON)
	for i in 5:
		var up := _up[i]
		var at := Vector2((i + .5) * w, 96 - 40 * up)
		var size_px := (118.0 + 34.0 * up) * (1.4 if i == Tab.HOME else 1.0)
		if locked(i):
			Ui.icon(_bar, "lock", at, 92 + 20 * up)
		else:
			Ui.icon(_bar, PICTURES[i], at, size_px)
		if up > .5:
			hud._text(_bar, Vector2((i + .5) * w, 156), tr(NAMES[i]), 38, Color(Palette.CREAM, clampf(up * 2.0 - 1.0, 0.0, 1.0)), w - 14)
		elif i == Tab.RANKING and not locked(i) and _place > 0:
			Ui.box(_bar, Rect2(at + Vector2(12, -76), Vector2(88, 48)), Palette.DANGER, 24, Ui.Shape.BUTTON)
			hud._text(_bar, at + Vector2(56, -53), "#%d" % _place, 32, Palette.CREAM)
		elif i == Tab.FESTIVAL and _can_build:
			Ui.box(_bar, Rect2(at + Vector2(32, -76), Vector2(46, 46)), Palette.DANGER, 23, Ui.Shape.BUTTON)
