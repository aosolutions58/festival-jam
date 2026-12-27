class_name Home
extends Control
## Beginscherm: het podium met je eigen publiek, de speelknop en het cadeau. `frame` hoort erbij maar blijft
## ook boven de bladen staan: profiel, munten en levens bovenin, tabbladen onderin.

enum Tab { SHOP, RANKING, HOME, CARDS, LEVELS }
const NAMES := ["TAB_SHOP", "TAB_RANKING", "TAB_HOME", "TAB_CARDS", "TAB_LEVELS"]
const BAR := 190.0
const TOP := 150.0
const BLUE := Color("5b46d8")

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
var _build: JuicyButton                  # het volgende voor je festival
var _bar := Control.new()
var _part := 0
var _level := 1
var _who := 0
var _place := 0
var _up: Array[float] = [0.0, 0.0, 1.0, 0.0, 0.0]
var _no := -1                            # tabblad dat nog dicht is en net werd aangetikt
var _no_time := 0.0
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
	_gift.size = Vector2(700, 96)
	_gift.mouse_filter = MOUSE_FILTER_IGNORE
	_gift.draw.connect(_draw_gift)
	add_child(_gift)
	_play = hud._button(self, Vector2(620, 220), Vector2.ZERO, Palette.GOOD, JuicyButton.Icon.NONE)
	_play.ink = Palette.CREAM
	_build = hud._button(self, Vector2(200, 210), Vector2.ZERO, Palette.CREAM, JuicyButton.Icon.NONE)
	_build.pressed.connect(func() -> void: hud.building.emit())
	_play.pressed.connect(func() -> void: hud.pick.emit(-1))


func update_build(festival: Festival, coins: int) -> void:
	var i := festival.next()
	_build.visible = i >= 0
	if i >= 0:
		_build.picture = Festival.icon(i)
		_build.sub = str(Festival.ITEMS[i].price)
		_build.dot = coins >= Festival.ITEMS[i].price
		_build.queue_redraw()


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
	_build.position = Vector2(left + width - 232, _gift.position.y - 235)
	_bar.queue_redraw()


func update(level: int, reached: int, done: int, place: int, who: int) -> void:
	_play.text = tr("LEVEL") % level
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
	var moved := _no_time > 0.0
	_no_time = maxf(0.0, _no_time - delta)
	for i in 5:
		var want := 1.0 if i == tab else 0.0
		if absf(_up[i] - want) > .002:
			_up[i] = lerpf(_up[i], want, 1.0 - exp(-16.0 * delta))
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
	if locked(i):
		_no = i
		_no_time = 1.6
		Sound.play("locked")
	elif i != tab or hud.is_open():
		Sound.play("button")
		Sound.buzz(8)
		hud.tab.emit(i)


func _draw_me() -> void:
	hud._box(_face, Rect2(5, 8, 140, 136), BLUE.darkened(.35), 40)
	hud._box(_face, Rect2(5, 0, 140, 136), BLUE, 40)
	hud._box(_face, Rect2(15, 10, 120, 116), Color("ffd9ec"), 32)
	hud.pages.face(_face, Vector2(75, 66), _who, 1.15)
	hud._box(_face, Rect2(32, 112, 86, 48), Color("ffc21c"), 24)
	hud._text(_face, Vector2(75, 135), str(_level), 40, Palette.INK)


## Nog zoveel levels tot het cadeau.
func _draw_gift() -> void:
	hud._box(_gift, Rect2(Vector2.ZERO, _gift.size), Palette.CREAM, 48)
	hud._box(_gift, Rect2(30, 30, 430, 36), Color("e2cfb0"), 18)
	if _part > 0:
		hud._box(_gift, Rect2(30, 30, maxf(36, 430.0 * _part / Wallet.GIFT_EVERY), 36), Color("ffc21c"), 18)
	hud._text(_gift, Vector2(535, 48), "%d/%d" % [_part, Wallet.GIFT_EVERY], 44, Palette.INK)
	JuicyButton.draw_gift(_gift, Vector2(640, 42), 74)


func _draw_bar() -> void:
	var w := _bar.size.x / 5.0
	_bar.draw_rect(Rect2(0, 0, _bar.size.x, _bar.size.y), BLUE.darkened(.12))
	_bar.draw_rect(Rect2(0, 0, _bar.size.x, 10), BLUE.lightened(.18))
	for i in range(1, 5):
		_bar.draw_line(Vector2(i * w, 45), Vector2(i * w, BAR - 40), BLUE.darkened(.35), 5)
	for i in 5:
		var up := _up[i]
		if up > .01:
			var rect := Rect2(i * w - 6, 4 - 44 * up, w + 12, _bar.size.y + 90)
			hud._box(_bar, rect, BLUE.darkened(.4), 46)
			hud._box(_bar, rect.grow(-8), BLUE.lightened(.16), 40)
	for i in 5:
		var up := _up[i]
		var at := Vector2((i + .5) * w, 92 - 36 * up)
		var s := 58.0 + 18.0 * up
		if locked(i):
			hud._box(_bar, Rect2(at - Vector2(34, 8), Vector2(68, 54)), BLUE.lightened(.35), 14)
			_bar.draw_arc(at + Vector2(0, -8), 22, PI, TAU, 24, BLUE.lightened(.35), 12, true)
		else:
			_icon(i, at, s)
		if up > .5:
			hud._text(_bar, Vector2((i + .5) * w, 154), tr(NAMES[i]), 38, Color(Palette.CREAM, up * 2.0 - 1.0), w - 10)
		elif i == Tab.RANKING and not locked(i) and _place > 0:
			hud._box(_bar, Rect2(at + Vector2(12, -74), Vector2(84, 46)), Palette.DANGER, 23)
			hud._text(_bar, at + Vector2(54, -52), "#%d" % _place, 32, Palette.CREAM)
	if _no_time > 0.0:
		var x := clampf((_no + .5) * w, 170, _bar.size.x - 170)
		hud._box(_bar, Rect2(x - 150, -110, 300, 88), Palette.CREAM, 44)
		_bar.draw_colored_polygon(PackedVector2Array([Vector2((_no + .5) * w - 20, -26), Vector2((_no + .5) * w + 20, -26), Vector2((_no + .5) * w, 4)]), Palette.CREAM)
		hud._text(_bar, Vector2(x, -66), tr("LEVEL") % locked(_no), 46, Palette.INK)


func _icon(i: int, at: Vector2, s: float) -> void:
	var on := _bar
	match i:
		Tab.SHOP:
			hud._box(on, Rect2(at + Vector2(-.75, -.1) * s, Vector2(1.5, .95) * s), Palette.CREAM, s * .14)
			hud._box(on, Rect2(at + Vector2(-.28, .22) * s, Vector2(.56, .63) * s), Color("8a4b2a"), s * .1)
			for n in 5:
				var c := Color("ff4f86") if n % 2 == 0 else Palette.CREAM
				var x := (n - 2.5) * .38
				on.draw_rect(Rect2(at + Vector2(x, -.8) * s, Vector2(.38, .7) * s), c)
				on.draw_circle(at + Vector2(x + .19, -.1) * s, s * .19, c, true, -1, true)
		Tab.RANKING:
			var gold := Color("ffc21c")
			for x: float in [-1.0, 1.0]:
				on.draw_arc(at + Vector2(.55 * x, -.42) * s, s * .26, 0, TAU, 28, gold.darkened(.18), s * .13, true)
			on.draw_colored_polygon(PackedVector2Array([at + Vector2(-.6, -.85) * s, at + Vector2(.6, -.85) * s, at + Vector2(.46, -.05) * s, at + Vector2(.16, .24) * s, at + Vector2(-.16, .24) * s, at + Vector2(-.46, -.05) * s]), gold)
			on.draw_rect(Rect2(at + Vector2(-.11, .2) * s, Vector2(.22, .4) * s), gold.darkened(.18))
			hud._box(on, Rect2(at + Vector2(-.45, .55) * s, Vector2(.9, .28) * s), gold, s * .1)
			hud._star(on, at + Vector2(0, -.4) * s, s * .24, Color("ff4f86"))
		Tab.HOME:
			var arch := PackedVector2Array()
			for n in 21:
				arch.append(at + (Vector2(0, .45) + Vector2(cos(PI + PI * n / 20.0) * .92, sin(PI + PI * n / 20.0) * 1.15)) * s)
			on.draw_colored_polygon(arch, Color("3b2390"))
			on.draw_polyline(arch, Color("ff86c3"), s * .2, true)
			hud._box(on, Rect2(at + Vector2(-1.02, .42) * s, Vector2(2.04, .4) * s), Palette.CREAM, s * .12)
			for n in 5:
				on.draw_circle(at + Vector2((n - 2) * .38, .62) * s, s * .075, Color("ffc21c"), true, -1, true)
			hud._star(on, at + Vector2(0, -.12) * s, s * .38, Color("ffc21c"))
		Tab.CARDS:
			for n: int in [-1, 1, 0]:
				on.draw_set_transform(at + Vector2(.36 * n, .08 * absi(n)) * s, .22 * n)
				hud._box(on, Rect2(Vector2(-.47, -.72) * s, Vector2(.94, 1.44) * s), Palette.CREAM, s * .16)
				hud._box(on, Rect2(Vector2(-.36, -.6) * s, Vector2(.72, 1.2) * s), [Color("ff4f86"), Color("ff9d2e"), Color("22b5e8")][n + 1], s * .1)
			on.draw_set_transform(Vector2.ZERO)
			hud._star(on, at, s * .27, Color("ffc21c"))
		Tab.LEVELS:
			for n in 9:
				hud._box(on, Rect2(at + (Vector2(n % 3 - 1.5, n / 3 - 1.5) * .54 + Vector2(.03, .03)) * s, Vector2(.48, .48) * s), Palette.KINDS[[4, 1, 5, 2, 0, 3, 1, 5, 2][n]].lightened(.12), s * .12)
