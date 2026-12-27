class_name Home
extends Control
## Beginscherm: het podium met je eigen publiek, en onderin alles wat je kunt doen.

var hud: Hud
var _low := Control.new()
var _purse: JuicyButton
var _gear: JuicyButton
var _play: JuicyButton
var _gift := Control.new()
var _row: Array[JuicyButton] = []
var _part := 0


func _init(owner_hud: Hud) -> void:
	hud = owner_hud


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	_low.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_low)
	_purse = hud._button(self, Vector2(300, 128), Vector2(40, 36), Palette.CREAM, JuicyButton.Icon.COINS)
	_purse.pressed.connect(func() -> void: hud.show_shop())
	_gear = hud._button(self, Vector2(128, 128), Vector2.ZERO, Palette.CREAM, JuicyButton.Icon.GEAR)
	_gear.pressed.connect(func() -> void: hud.show_settings())
	var what: Array = [[JuicyButton.Icon.SHOP, Color("e8527f"), func() -> void: hud.show_shop()],
		[JuicyButton.Icon.TROPHY, Color("f09a1a"), func() -> void: hud.ranking.emit()],
		[JuicyButton.Icon.FILM, Palette.GOOD, func() -> void: hud.ask_free_coins(_row[2])],
		[JuicyButton.Icon.GRID, Color("1f9fd8"), func() -> void: hud.pick.emit(0)]]
	for i in what.size():
		var b := hud._button(_low, Vector2(200, 200), Vector2(i * 240, 0), what[i][1], what[i][0])
		b.ink = Palette.CREAM
		b.pressed.connect(what[i][2])
		_row.append(b)
	_gift.position = Vector2(0, 235)
	_gift.size = Vector2(920, 110)
	_gift.mouse_filter = MOUSE_FILTER_IGNORE
	_gift.draw.connect(_draw_gift)
	_low.add_child(_gift)
	_play = hud._button(_low, Vector2(680, 220), Vector2(120, 385), Palette.GOOD, JuicyButton.Icon.NONE)
	_play.ink = Palette.CREAM
	_play.pressed.connect(func() -> void: hud.pick.emit(-1))


func arrange(screen: Vector2, top: float, under: float) -> void:
	var width := minf(screen.x, 1080.0)
	var left := (screen.x - width) / 2
	_purse.position = Vector2(left + 40, top)
	_gear.position = Vector2(left + width - 168, top)
	_low.position = Vector2(left + (width - 920) / 2, screen.y - 660 - under)


func update(level: int, done: int, place: int, w: Wallet, films: int) -> void:
	_play.text = tr("LEVEL") % level
	_part = done % Wallet.GIFT_EVERY
	_purse.text = str(w.coins)
	_row[1].sub = "#%d" % place
	_row[2].sub = str(Wallet.FILM_COINS)
	_row[2].color = Palette.GOOD if films > 0 else Color("a9b8ae")
	for b: JuicyButton in _row + [_play, _purse]:
		b.queue_redraw()
	_gift.queue_redraw()


## Nog zoveel levels tot het cadeau.
func _draw_gift() -> void:
	hud._box(_gift, Rect2(Vector2.ZERO, _gift.size), Palette.CREAM, 55)
	var wide := 640.0
	hud._box(_gift, Rect2(30, 35, wide, 40), Color("e2cfb0"), 20)
	if _part > 0:
		hud._box(_gift, Rect2(30, 35, maxf(40, wide * _part / Wallet.GIFT_EVERY), 40), Color("ffc21c"), 20)
	hud._text(_gift, Vector2(755, 55), "%d/%d" % [_part, Wallet.GIFT_EVERY], 48, Palette.INK)
	JuicyButton.draw_gift(_gift, Vector2(862, 48), 84)
