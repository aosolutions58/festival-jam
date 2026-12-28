class_name Hud
extends CanvasLayer
## Interface zonder zinnen: cijfers, vormen en knoppen.

signal retry
signal next
signal play
signal settings_changed
signal boost(kind: int)
signal buy_time
signal go_home
signal tab(which: int)                  # Home.Tab
signal profile
signal build(which: int)
signal hearts
signal fill_lives
signal buy_boon(kind: int)
signal begin(level_id: int, picks: Array)
signal buy(id: String)                    # nepaankoop in de testversie
signal film_seen(kind: int)              # -1 = extra tijd, -2 = tussen levels, -3 = gratis munten, -4 = leven, -5 = winst verdubbelen

const PRIVACY := "https://aosolutions58.github.io/festival-jam/privacy.html"
const BOON: Array = [[JuicyButton.Icon.HOURGLASS, Color("1f9a94")], [JuicyButton.Icon.ROCKET, Color("c93a36")], [JuicyButton.Icon.DOUBLE, Color("3c4a78")]]
const BOOST: Array = [[JuicyButton.Icon.PAUSE, Color("2684c9")], [JuicyButton.Icon.SURF, Color("ee7a1e")], [JuicyButton.Icon.ARTIST, Color("4a55b8")]]

var _root := Control.new()
var _top := Control.new()
var _chip: JuicyButton
var _bar := Control.new()
var board: Board              # voor de klok
var _clock := ""
var _clock_color := Color.WHITE
var _clock_pop := 0.0
var _was_frozen := false
var _bar_value := 0.0
var _bar_target := 0.0
var _moving_until := 0
var _overlay := Control.new()
var _scrim := ColorRect.new()
var _panel: Control
var _height := .5             # 0 = bovenaan, 1 = onderaan
var _stats: Label
var _film: Control
var _home: Home
var pages := Pages.new(self)
var store: Store
var _toast: Control
var _waits_for := 0           # soort filmpje dat nu van Google draait
var _page_tab := -1            # open tabblad, of -1
var _fit := 1.0
var at_home := false
var _wallet: Wallet
var films_left := 0
var _curtain := ColorRect.new()
var _opening: Tween
var _closing: Tween
var _low := Control.new()                # onderin: munten en hulpjes
var _low_on := false
var _low_in := 0.0
var _purse := Control.new()
var _boosts: Array[JuicyButton] = []
var _coach := Control.new()              # uitleg: donkere waas en een tekstballon
var _teach := -1
var _aim := -1
var _tip := ""                # uitleg bij een nieuw obstakel, tot de eerste groep weg is
var _double: Callable
var _coins := -1.0
var _coins_want := 0
var _font := FontVariation.new()


func _ready() -> void:
	add_child(_root)
	# De plaatjes worden vaak verkleind getekend; zo blijven ze glad.
	_root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font.base_font = preload("res://game/baloo2.ttf")
	_font.variation_opentype = {"wght": 800}
	_build_low()
	_root.add_child(_top)
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chip = JuicyButton.new(Vector2(190, 128), Palette.CREAM, JuicyButton.Icon.NONE, "1")
	_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.add_child(_chip)
	var again := JuicyButton.new(Vector2(128, 128), Palette.CREAM, JuicyButton.Icon.RETRY)
	again.name = "Again"
	again.pressed.connect(func() -> void: retry.emit())
	_top.add_child(again)
	var gear := JuicyButton.new(Vector2(128, 128), Palette.CREAM, JuicyButton.Icon.GEAR)
	gear.name = "Gear"
	gear.pressed.connect(show_settings)
	_top.add_child(gear)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.draw.connect(_draw_bar)
	_top.add_child(_bar)
	_home = Home.new(self)
	_root.add_child(_home)
	_home.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_home.hide()
	_root.add_child(_home.frame)
	_home.frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_home.frame.hide()
	_root.add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.hide()
	_scrim.color = Color(Palette.INK, .55)
	_scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.add_child(_scrim)
	_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_curtain.color = Color(Palette.INK, 0.0)
	_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_curtain)
	_curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_viewport().size_changed.connect(_layout)
	_layout()


func _layout() -> void:
	var size := get_viewport().get_visible_rect().size
	var inset := 0.0
	if OS.has_feature("mobile"):
		var window := DisplayServer.window_get_size()
		inset = DisplayServer.get_display_safe_area().position.y * size.y / maxf(window.y, 1.0)
	var width := minf(size.x, 1080.0)
	_top.position = Vector2((size.x - width) / 2, 36 + inset)
	_top.size = Vector2(width, 128)
	_chip.position = Vector2(40, 0)
	_top.get_node("Again").position = Vector2(width - 312, 0)
	_top.get_node("Gear").position = Vector2(width - 168, 0)
	_bar.position = Vector2(width / 2 - 170, 0)
	_bar.size = Vector2(340, 122)
	_bar.queue_redraw()
	var under := 0.0
	if OS.has_feature("mobile"):
		var safe := DisplayServer.get_display_safe_area()
		var window := DisplayServer.window_get_size()
		under = maxf(0.0, window.y - safe.end.y) * size.y / maxf(window.y, 1.0)
	_home.arrange(size, 20 + inset, under)
	_low.position = Vector2(_top.position.x, size.y - (236 + under) * _low_in)
	_low.size = Vector2(width, 200)
	_purse.position = Vector2(40, 45)
	_purse.size = Vector2(270, 110)
	for i in _boosts.size():
		_boosts[i].position = Vector2(width - 40 - 190 - (2 - i) * 212, 0)
	if _panel:
		# Past het niet, dan wordt het hele venster iets kleiner.
		var free := Rect2(20, 30, size.x - 40, size.y - 60)
		if _page_tab >= 0 and at_home:
			free = Rect2(20, _home.inset + Home.TOP + 25, size.x - 40, size.y - _home.inset - Home.TOP - Home.BAR - under - 90)
		_fit = minf(1.0, minf(free.size.x / _panel.size.x, free.size.y / _panel.size.y))
		if _opening == null or not _opening.is_running():
			_panel.scale = Vector2.ONE * _fit
		_panel.position = free.position + (free.size - _panel.size) * Vector2(.5, _height)


func set_level(id: int) -> void:
	_chip.text = str(id)
	_tip = "TIP_%d" % id if id in [16, 21, 31, 41, 101, 151] else ""
	_chip.queue_redraw()
	_bar_value = 0.0
	_bar_target = 0.0
	_bar.queue_redraw()


func set_progress(done: int, total: int) -> void:
	_bar_target = float(done) / total
	if done > 0 and _tip != "":
		_tip = ""
		_coach.queue_redraw()


func _process(delta: float) -> void:
	if _teach >= 0 and _aim < 0:
		_coach.queue_redraw()
	if absf(_coins_want - _coins) > .01:
		_coins = _coins_want if _coins < 0.0 or absf(_coins_want - _coins) < .5 else lerpf(_coins, _coins_want, 1.0 - exp(-8.0 * delta))
		_purse.queue_redraw()
	if absf(_bar_target - _bar_value) > .0005:
		_bar_value = lerpf(_bar_value, _bar_target, 1.0 - exp(-9.0 * delta))
		_bar.queue_redraw()
	if board and board.puzzle and not at_home:
		var p := board.puzzle
		if p.frozen > 0.0 and not _was_frozen:
			_clock_pop = 1.0
		_was_frozen = p.frozen > 0.0
		_clock_pop = move_toward(_clock_pop, 0.0, delta * 2.5)
		if _clock != p.clock_text() or _clock_color != p.clock_color() or _clock_pop > 0.0:
			_clock = p.clock_text()
			_clock_color = p.clock_color()
			_bar.queue_redraw()
	if _stats and is_instance_valid(_stats):
		_stats.text = "%d fps  %.1f ms  %dp  %s" % [Engine.get_frames_per_second(), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			DisplayServer.window_get_size().x * get_viewport().scaling_3d_scale, ProjectSettings.get_setting("application/config/version", "dev")]


func _box(on: CanvasItem, rect: Rect2, c: Color, r: float) -> void:
	Ui.box(on, rect, c, r)


## Klok met de voortgang als licht randje eronder.
func _draw_bar() -> void:
	var size := _bar.size
	Ui.shadow(_bar, Rect2(Vector2(0, 8), size), size.y / 2, .22, 6)
	_box(_bar, Rect2(Vector2(0, 10), size), _clock_color.darkened(.4), size.y / 2)
	Ui.box(_bar, Rect2(Vector2.ZERO, size), _clock_color, size.y / 2, Ui.Shape.BUTTON)
	# Vergroten en niet een grotere letter: elke lettermaat kost blijvend geheugen.
	_bar.draw_set_transform(Vector2(size.x / 2, size.y / 2 - 10), 0.0, Vector2.ONE * (1.0 + .33 * _clock_pop))
	_text(_bar, Vector2.ZERO, _clock, 78, Palette.CREAM)
	_bar.draw_set_transform(Vector2.ZERO)
	var line := Rect2(60, size.y - 30, size.x - 120, 16)
	Ui.box(_bar, line, Color(Palette.INK, .5), 8, Ui.Shape.WELL)
	if _bar_value > .001:
		line.size.x = maxf(16, line.size.x * _bar_value)
		Ui.box(_bar, line, Color("ffc02e"), 8, Ui.Shape.BUTTON)


func _star(on: CanvasItem, at: Vector2, r: float) -> void:
	Ui.icon(on, "star", at, r * 2.4)


## Even donker, dan het nieuwe beeld.
func change(what: Callable) -> void:
	if _curtain.color.a > 0.0:
		return
	_moving_until = Time.get_ticks_msec() + 700
	_curtain.mouse_filter = Control.MOUSE_FILTER_STOP
	var tw := create_tween()
	tw.tween_property(_curtain, "color:a", 1.0, .14)
	tw.tween_callback(what)
	tw.tween_interval(.05)
	tw.tween_property(_curtain, "color:a", 0.0, .22)
	tw.tween_callback(func() -> void: _curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE)


func show_home(on: bool) -> void:
	at_home = on
	_home.visible = on
	_home.frame.visible = on
	_top.visible = not on
	if on:
		_tip = ""
		_coach.queue_redraw()


func keep_moving(ms: int) -> void:
	_moving_until = maxi(_moving_until, Time.get_ticks_msec() + ms)


## Menu open: de klok staat stil.
func is_open() -> bool:
	return _overlay.visible


## Net geopend of een balk die loopt: dan soepel tekenen.
func is_moving() -> bool:
	return Time.get_ticks_msec() < _moving_until or (_teach >= 0 and _aim < 0) or absf(_bar_target - _bar_value) > .003


func hide_overlay() -> void:
	if not _overlay.visible:
		return
	_moving_until = Time.get_ticks_msec() + 400
	_page_tab = -1
	_home.tab = Home.Tab.HOME
	_closing = create_tween().set_parallel()
	var tw := _closing
	tw.tween_property(_overlay, "modulate:a", 0.0, .16)
	if _panel:
		tw.tween_property(_panel, "scale", Vector2.ONE * _fit * .85, .16).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(_overlay.hide)


## page: tabblad van het beginscherm; dan blijven de balken boven en onder in beeld.
func _open(size_px: Vector2, height := .5, dark := .55, page := -1) -> Control:
	_height = height
	if _closing:
		_closing.kill()          # anders verbergt het vorige venster dit nieuwe
	var was_page := _page_tab
	_page_tab = page if at_home else -1
	if _page_tab >= 0:
		_home.tab = page as Home.Tab
	if at_home and (_home.frame.get_index() > _overlay.get_index()) != (_page_tab >= 0):
		_root.move_child(_home.frame, _overlay.get_index())
	var switching := was_page >= 0 and _page_tab >= 0 and _overlay.visible
	_scrim.color.a = dark
	_moving_until = Time.get_ticks_msec() + 900
	if _panel:
		_panel.queue_free()
	_stats = null
	_panel = Control.new()
	_panel.size = size_px
	_panel.pivot_offset = size_px / 2
	_overlay.add_child(_panel)
	var panel := _panel
	panel.draw.connect(func() -> void:
		# Glanzende lijst met een zacht verdiept blad erin.
		var frame := Rect2(Vector2.ZERO, size_px).grow(17)
		Ui.shadow(panel, frame, 100, .4, 22)
		_box(panel, Rect2(frame.position + Vector2(0, 12), frame.size), Home.BLUE.darkened(.42), 104)
		Ui.box(panel, frame, Home.BLUE.lightened(.1), 104, Ui.Shape.BUTTON)
		Ui.box(panel, Rect2(Vector2.ZERO, size_px), Palette.CREAM, 86, Ui.Shape.WELL))
	_opening = null if _opening and not _opening.is_valid() else _opening
	_layout()
	_overlay.show()
	_overlay.modulate.a = 1.0 if switching else 0.0
	panel.scale = Vector2.ONE * _fit * (.93 if switching else .6)
	if _opening:
		_opening.kill()
	_opening = create_tween().set_parallel()
	var tw := _opening
	tw.tween_property(_overlay, "modulate:a", 1.0, .15)
	tw.tween_property(panel, "scale", Vector2.ONE * _fit, .42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return panel


func show_win(coins: int, place: int, before: int, card: Array, double: bool, boosted := false) -> void:
	# Laag en zonder donkere waas: het feest blijft in beeld.
	var panel := _open(Vector2(720, 880), .85, 0.0)
	_hero(panel, 205, "winstar", 430)
	var row := Control.new()
	row.position = Vector2(360, 535)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row)
	var shown := [0]
	row.draw.connect(func() -> void:
		_draw_coins(row, Vector2(-220 if place > 0 else -165, 0), "+%d" % shown[0], 72)
		if boosted:
			# Startvoordeel: dubbele munten.
			var tag := Vector2(-220 if place > 0 else -165, -78)
			Ui.box(row, Rect2(tag - Vector2(55, 32), Vector2(110, 64)), Color("ffc02e"), 32, Ui.Shape.BUTTON)
			_text(row, tag, "x2", 46, Palette.INK)
		if place == 0:
			return
		# Plek op de ranglijst, met een pijl als je gestegen bent.
		var w := _text(row, Vector2(215, 0), "#%d" % place, 72, Palette.INK)
		if place < before:
			Ui.icon(row, "arrow", Vector2(215 + w / 2 + 38, 0), 66, Palette.GOOD))
	var tw := row.create_tween()
	tw.tween_interval(.45)
	tw.tween_method(func(v: float) -> void:
		shown[0] = roundi(v)
		row.queue_redraw(), 0.0, float(coins), .5)
	tw.parallel().tween_callback(Sound.play.bind("pop", 1.3))
	if not card.is_empty():
		# De kaart draait om; dubbel levert munten op.
		var art := Control.new()
		art.position = Vector2(0 if place > 0 else 165, 0)
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var open := [false]
		art.draw.connect(func() -> void:
			pages.card(art, Vector2.ZERO, card[0], open[0], .92)
			if open[0] and not card[1]:
				_box(art, Rect2(-62, 58, 124, 50), Palette.CREAM, 25)
				_draw_coins(art, Vector2(0, 83), "+%d" % Cards.DOUBLE, 38))
		row.add_child(art)
		var flip := art.create_tween()
		flip.tween_interval(.7)
		flip.tween_property(art, "scale:x", .01, .12)
		flip.tween_callback(func() -> void:
			open[0] = true
			art.queue_redraw()
			Sound.play("unlock")
			Sound.buzz(15))
		flip.tween_property(art, "scale:x", 1.0, .28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var b := _button(panel, Vector2(210 if double else 400, 180), Vector2(465 if double else 260, 660), Palette.GOOD, JuicyButton.Icon.NEXT)
	if double:
		var film := _button(panel, Vector2(210, 180), Vector2(235, 660), Color("ffc02e"), JuicyButton.Icon.NONE, "x2")
		film.sub = "film"
		film.pressed.connect(_play_film.bind(-5))
		_double = func() -> void:
			film.hide()
			b.position.x = 260
			b.size.x = 400
			b.pivot_offset = b.size / 2
			var up := row.create_tween()
			up.tween_method(func(v: float) -> void:
				shown[0] = roundi(v)
				row.queue_redraw(), float(coins), coins * 2.0, .6)
	_button(panel, Vector2(170 if not double else 150, 180), Vector2(60, 660), Color("dcd8cb"), JuicyButton.Icon.HOME).pressed.connect(func() -> void: go_home.emit())
	b.ink = Palette.CREAM
	b.pressed.connect(func() -> void: next.emit())


## Het filmpje is gezien: de munten tellen door tot het dubbele.
func win_doubled() -> void:
	if _double.is_valid():
		_double.call()


## Tijd om: verder met extra tijd (munten of een filmpje), of opnieuw.
func show_lose(can_pay: bool, can_film: bool) -> void:
	var panel := _open(Vector2(820, 960))
	_hero(panel, 225, "sadclock", 400, Color(0, 0, 0, 0))
	var more := "+%d" % int(Wallet.EXTRA_TIME)
	var pay := _button(panel, Vector2(330, 230), Vector2(65 if can_film else 245, 445), Color("ffc02e") if can_pay else Color("cfcaba"), JuicyButton.Icon.NONE, more)
	pay.sub = str(Wallet.EXTRA_PRICE)
	pay.pressed.connect(func() -> void:
		if can_pay:
			buy_time.emit()
		else:
			pay.refuse())
	if can_film:
		var film := _button(panel, Vector2(330, 230), Vector2(425, 445), Palette.GOOD, JuicyButton.Icon.NONE, more)
		film.ink = Palette.CREAM
		film.sub = "film"
		film.pressed.connect(_play_film.bind(-1))
	_button(panel, Vector2(200, 150), Vector2(195, 740), Color("dcd8cb"), JuicyButton.Icon.HOME).pressed.connect(func() -> void: go_home.emit())
	_button(panel, Vector2(200, 150), Vector2(425, 740), Color("dcd8cb"), JuicyButton.Icon.RETRY).pressed.connect(func() -> void: retry.emit())


## Hulpje op en te weinig munten: eentje erbij voor een filmpje.
func show_offer(kind: int) -> void:
	var panel := _open(Vector2(720, 800))
	_art(panel, 478, func(on: Control) -> void: _text(on, Vector2.ZERO, tr("HELP_%d" % kind), 46, Palette.INK, 640))
	_button(panel, Vector2(110, 110), Vector2(565, 45), Color("dcd8cb"), JuicyButton.Icon.CLOSE).pressed.connect(hide_overlay)
	var what := _button(panel, Vector2(290, 290), Vector2(215, 130), BOOST[kind][1], BOOST[kind][0])
	what.ink = Palette.CREAM
	what.sub = "x1"
	what.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shop := _button(panel, Vector2(280, 200), Vector2(375, 535), Color("ee7a1e"), JuicyButton.Icon.SHOP)
	shop.ink = Palette.CREAM
	shop.pressed.connect(pages.show_shop)
	var film := _button(panel, Vector2(280, 200), Vector2(65, 535), Palette.GOOD, JuicyButton.Icon.FILM)
	film.ink = Palette.CREAM
	film.pressed.connect(_play_film.bind(kind))


## Echte reclame van Google. Het spel eronder is even afgedekt en reageert niet.
func _real_film(kind: int) -> void:
	var between := kind == -2
	if not (store.between_ready() if between else store.film_ready()):
		if between:
			film_seen.emit(kind)
		else:
			toast(tr("NO_FILM"))
		return
	_waits_for = kind
	_film = ColorRect.new()
	_film.color = Color("121a2c")
	_film.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_film)
	_film.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if between:
		store.show_between()
	else:
		store.show_film()
	# Tijdens reclame staat het spel stil. Loopt het toch door, dan is er iets mis: nooit blijven hangen.
	_film.create_tween().tween_callback(film_over.bind(false)).set_delay(8.0)


func film_over(seen: bool) -> void:
	if _film == null or store.fake:
		return
	_film.queue_free()
	_film = null
	if seen or _waits_for == -2:
		film_seen.emit(_waits_for)


func is_showing_film() -> bool:
	return _film != null


## Korte melding bovenin, gaat vanzelf weg.
func toast(what: String) -> void:
	if _toast:
		_toast.queue_free()
	_toast = Control.new()
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_toast)
	var t := _toast
	var room := minf(get_viewport().get_visible_rect().size.x, 1080.0) - 160.0
	var w := minf(_font.get_string_size(what, HORIZONTAL_ALIGNMENT_LEFT, -1, 46).x, room) + 90.0
	t.position = Vector2(get_viewport().get_visible_rect().size.x / 2, _top.position.y + 215)
	t.draw.connect(func() -> void:
		Ui.shadow(t, Rect2(-w / 2, -55, w, 110), 55, .3, 10)
		_box(t, Rect2(-w / 2, -55, w, 110), Palette.INK, 55)
		_text(t, Vector2.ZERO, what, 46, Palette.CREAM, room))
	keep_moving(3200)
	t.scale = Vector2.ONE * .6
	var tw := t.create_tween()
	tw.tween_property(t, "scale", Vector2.ONE, .3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(2.4)
	tw.tween_property(t, "modulate:a", 0.0, .3)
	tw.tween_callback(func() -> void:
		t.queue_free()
		if _toast == t:
			_toast = null)


## Nepfilmpje in de testversie.
func _play_film(kind: int) -> void:
	if _film:
		return
	if not store.fake:
		_real_film(kind)
		return
	_moving_until = Time.get_ticks_msec() + 3400
	_film = Control.new()
	_film.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_film)
	_film.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var film := _film
	var t := [0.0]
	film.draw.connect(func() -> void:
		film.draw_rect(Rect2(Vector2.ZERO, film.size), Color("121a2c"))
		var mid := film.size / 2
		film.draw_arc(mid, 190, 0, TAU, 64, Color(1, 1, 1, .15), 30, true)
		film.draw_arc(mid, 190, -PI / 2, -PI / 2 + TAU * maxf(t[0], .001) / 3.0, 64, Palette.GOOD, 30, true)
		_text(film, mid, str(maxi(1, 3 - int(t[0]))), 190, Palette.CREAM)
		_text(film, mid + Vector2(0, 330), "TEST", 70, Color(1, 1, 1, .4)))
	var tw := film.create_tween()
	tw.tween_method(func(v: float) -> void:
		t[0] = v
		film.queue_redraw(), 0.0, 3.0, 3.0)
	tw.tween_callback(func() -> void:
		film.queue_free()
		_film = null
		Sound.play("unlock")
		film_seen.emit(kind))


func _button(on: Control, size_px: Vector2, at: Vector2, c: Color, icon: JuicyButton.Icon, label := "") -> JuicyButton:
	var b := JuicyButton.new(size_px, c, icon, label)
	b.position = at
	on.add_child(b)
	return b


func _art(panel: Control, y: float, how: Callable) -> void:
	var art := Control.new()
	art.position = Vector2(panel.size.x / 2, y)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.draw.connect(how.bind(art))
	panel.add_child(art)
	art.scale = Vector2.ONE * .01
	var tw := art.create_tween()
	tw.tween_interval(.14)
	tw.tween_property(art, "scale", Vector2.ONE, .5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _text(on: CanvasItem, mid: Vector2, what: String, size_px: int, c: Color, room := 9999.0) -> float:
	var w := _font.get_string_size(what, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
	if w > room:
		size_px = int(size_px * room / w)
		w = room
	Ui.text(on, _font, mid + Vector2(-w / 2, size_px * .34), what, size_px, c)
	return w


func _draw_coins(on: CanvasItem, mid: Vector2, what: String, size_px: int) -> void:
	var w := _text(on, mid + Vector2(size_px * .5, 0), what, size_px, Palette.INK)
	JuicyButton.draw_coin(on, mid + Vector2(-w / 2 - size_px * .15, 0), size_px * .44)


# --- hulpjes onderin ---------------------------------------------------------------------

func _build_low() -> void:
	_root.add_child(_coach)
	_coach.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_coach.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_coach.draw.connect(_draw_coach)
	_root.add_child(_low)
	_low.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_purse.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_purse.draw.connect(func() -> void:
		Ui.shadow(_purse, Rect2(Vector2.ZERO, _purse.size), 50, .22, 8)
		_box(_purse, Rect2(Vector2(0, 9), _purse.size), Palette.CREAM.darkened(.28), 55)
		Ui.box(_purse, Rect2(Vector2.ZERO, _purse.size), Palette.CREAM, 55, Ui.Shape.BUTTON)
		_draw_coins(_purse, _purse.size / 2, str(roundi(_coins)), 62))
	_low.add_child(_purse)
	for kind in BOOST.size():
		var b := _button(_low, Vector2(190, 200), Vector2.ZERO, BOOST[kind][1], BOOST[kind][0])
		b.ink = Palette.CREAM
		b.pressed.connect(func() -> void: boost.emit(kind))
		_boosts.append(b)


## Schuift naar binnen bij een level en weg als het feest begint.
func show_bar(on: bool) -> void:
	if on == _low_on:
		return
	_low_on = on
	_moving_until = Time.get_ticks_msec() + 500
	create_tween().tween_method(func(v: float) -> void:
		_low_in = v
		_layout(), _low_in, 1.0 if on else 0.0, .35).set_trans(Tween.TRANS_BACK if on else Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## Eerste keer: alleen het nieuwe hulpje blijft licht, met een ballon erboven. Daarna, en ook bij elk
## later gebruik, staat bovenin wat je moet aantikken.
func _draw_coach() -> void:
	var size := _coach.size
	if _aim >= 0:
		_balloon(Vector2(size.x / 2, _top.position.y + 128 + 85), tr("PICK_%d" % _aim), false)
	elif _teach >= 0:
		_coach.draw_rect(Rect2(Vector2.ZERO, size), Color(Palette.INK, .6))
		var b := _boosts[_teach]
		var hop := absf(sin(Time.get_ticks_msec() * .005)) * 22.0
		_balloon(Vector2(_low.position.x + b.position.x + b.size.x / 2, _low.position.y - 115 - hop), tr("HELP_%d" % _teach), true)
	elif _tip != "":
		_balloon(Vector2(size.x / 2, _top.position.y + 128 + 85), tr(_tip), false)


func _balloon(at: Vector2, what: String, tail: bool) -> void:
	var room := minf(_coach.size.x, 1080.0) - 140.0
	var w := minf(_font.get_string_size(what, HORIZONTAL_ALIGNMENT_LEFT, -1, 54).x, room) + 90.0
	var x := clampf(at.x, w / 2 + 25.0, _coach.size.x - w / 2 - 25.0)
	if tail:
		_coach.draw_colored_polygon(PackedVector2Array([at + Vector2(-38, 50), at + Vector2(38, 50), at + Vector2(0, 100)]), Palette.CREAM)
	_box(_coach, Rect2(x - w / 2, at.y - 60, w, 120), Palette.CREAM, 60)
	_text(_coach, Vector2(x, at.y), what, 54, Palette.INK, room)


func set_wallet(w: Wallet, aiming: int, teach: int) -> void:
	_coins_want = w.coins
	_wallet = w
	_teach = teach
	_aim = aiming
	_coach.queue_redraw()
	_purse.modulate.a = .35 if teach >= 0 else 1.0
	for kind in _boosts.size():
		var b := _boosts[kind]
		b.sub = "x%d" % w.stock[kind] if w.stock[kind] > 0 else str(Wallet.PRICE[kind]) if w.can(kind) else "film"
		if teach == kind:
			b.sub = tr("FREE")
		b.visible = teach == kind or w.learned[kind]
		b.modulate.a = 1.0 if teach in [-1, kind] else .35
		b.color = Color("ffc02e") if aiming == kind else BOOST[kind][1]
		b.ink = Palette.INK if aiming == kind else Palette.CREAM
		b.queue_redraw()


## Plaatje dat binnenveert, met draaiende zonnestralen erachter, en daarna zachtjes blijft wiegen.
func _hero(panel: Control, y: float, what: String, size_px: float, glow := Color("ffd35c")) -> void:
	var at := Vector2(panel.size.x / 2, y)
	if glow.a > 0.0:
		var rays := Control.new()
		rays.position = at
		rays.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rays.draw.connect(func() -> void: Ui.rays(rays, Vector2.ZERO, size_px * 1.75, glow))
		panel.add_child(rays)
		rays.create_tween().set_loops().tween_property(rays, "rotation", TAU, 16.0).from(0.0)
		rays.modulate.a = 0.0
		rays.create_tween().tween_property(rays, "modulate:a", .85, .5).set_delay(.3)
	var pic := Control.new()
	pic.position = at
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.draw.connect(func() -> void:
		if what == "gift":
			Ui.icon(pic, what, Vector2.ZERO, size_px)
		else:
			Ui.big(pic, what, Vector2.ZERO, size_px))
	panel.add_child(pic)
	pic.scale = Vector2.ONE * .01
	pic.rotation = -.5
	var tw := pic.create_tween()
	tw.tween_interval(.12)
	tw.tween_property(pic, "scale", Vector2.ONE, .7).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(pic, "rotation", .06, .5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func() -> void:
		var sway := pic.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
		sway.tween_property(pic, "rotation", -.06, 1.1)
		sway.tween_property(pic, "rotation", .06, 1.1))


# --- cadeaus en instellingen -------------------------------------------------------------

## Cadeau, aankoop of prijs van de ranglijst. Staat al op je rekening; dit is het feestje erbij.
func show_prize(coins: int, help: int, note: String, then: Callable, hours := 0, kind := -1) -> void:
	var panel := _open(Vector2(760, 860))
	_hero(panel, 245, "gift", 330)
	_art(panel, 535, func(on: Control) -> void:
		_text(on, Vector2(0, -45), note, 50, Palette.INK, 680)
		if coins > 0:
			_draw_coins(on, Vector2(-130 if help > 0 else 0, 55), "+%d" % coins, 76)
		if help > 0 and kind < 0:
			_text(on, Vector2(190, 55), tr("HELPERS") % help, 44, Palette.INK, 290)
		if hours > 0:
			JuicyButton.draw_heart(on, Vector2(250, -170), 62)
			_text(on, Vector2(250, -170), tr("HOURS") % hours, 40, Palette.CREAM))
	if help > 0 and kind >= 0:
		pages._mini(panel, Vector2(480, 525), BOOST[kind][0], BOOST[kind][1], 108)
	var b := _button(panel, Vector2(360, 170), Vector2(200, 645), Palette.GOOD, JuicyButton.Icon.CHECK)
	b.ink = Palette.CREAM
	b.pressed.connect(then)
	Sound.play("win")


## Muziek, geluid en (waar het kan) trillen aan of uit; daaronder wat een app moet laten zien.
func show_settings() -> void:
	var rows: Array = [[JuicyButton.Icon.MUSIC, Sound.it.music_on, func(on: bool) -> void: Sound.it.set_music(on)],
		[JuicyButton.Icon.SPEAKER, Sound.it.effects_on, func(on: bool) -> void: Sound.it.effects_on = on]]
	if Sound.can_buzz():
		rows.append([JuicyButton.Icon.BUZZ, Sound.it.buzz_on, func(on: bool) -> void:
			Sound.it.buzz_on = on
			Sound.buzz(30)])
	var links: Array = [["PRIVACY", func() -> void: OS.shell_open(PRIVACY)], ["LICENSES", pages.show_licenses]]
	if store.has_privacy():
		links.append(["AD_CHOICE", store.show_privacy])
	var panel := _open(Vector2(860, 660 + links.size() * 125))
	_text_on(panel, Vector2(430, 100), tr("SETTINGS"), 62, 480)
	_button(panel, Vector2(110, 110), Vector2(705, 45), Color("dcd8cb"), JuicyButton.Icon.CLOSE).pressed.connect(hide_overlay)
	if not at_home:
		_button(panel, Vector2(110, 110), Vector2(45, 45), Color("dcd8cb"), JuicyButton.Icon.HOME).pressed.connect(func() -> void: go_home.emit())
	for i in rows.size():
		var b := _button(panel, Vector2(210, 210), Vector2(430 - rows.size() * 122.5 + i * 245 + 17, 215), Palette.GOOD, rows[i][0])
		var show := func(on: bool) -> void:
			b.off = not on
			b.color = Palette.GOOD if on else Color("cfcaba")
			b.ink = Palette.CREAM if on else Palette.INK
			b.queue_redraw()
		show.call(rows[i][1])
		b.pressed.connect(func() -> void:
			show.call(b.off)
			rows[i][2].call(not b.off)
			settings_changed.emit())
	for i in links.size():
		_button(panel, Vector2(600, 108), Vector2(130, 480 + i * 125), Color("dcd8cb"), JuicyButton.Icon.NONE, tr(links[i][0])).pressed.connect(links[i][1])
	var version := str(ProjectSettings.get_setting("application/config/version", "dev"))
	if not store.fake and not OS.is_debug_build():
		_text_on(panel, Vector2(430, panel.size.y - 75), "Festival Jam %s  -  AO Solutions" % version, 34, 720)
		return
	_stats = Label.new()
	_stats.position = Vector2(130, panel.size.y - 100)
	_stats.add_theme_font_override("font", preload("res://game/baloo2.ttf"))
	_stats.add_theme_font_size_override("font_size", 32)
	_stats.add_theme_color_override("font_color", Color(Palette.INK, .6))
	panel.add_child(_stats)


func _text_on(panel: Control, at: Vector2, what: String, size_px: int, room: float) -> void:
	pages._layer(panel, func(on: Control) -> void: _text(on, at, what, size_px, Palette.INK, room))
