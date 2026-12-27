class_name Hud
extends CanvasLayer
## Interface zonder zinnen: cijfers, vormen en knoppen.

signal retry
signal next
signal pick(level_id: int)
signal settings_changed
signal boost(kind: int)
signal buy_time
signal go_home
signal ranking
signal buy(id: String)
signal film_seen(kind: int)              # -1 = extra tijd, -2 = tussen levels, -3 = gratis munten

const BOOST: Array = [[JuicyButton.Icon.PAUSE, Color("1f9fd8")], [JuicyButton.Icon.SURF, Color("e8527f")], [JuicyButton.Icon.ARTIST, Color("6a3fc4")]]

var _root := Control.new()
var _top := Control.new()
var _chip: JuicyButton
var _bar := Control.new()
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
var at_home := false
var _wallet: Wallet
var films_left := 0
var _curtain := ColorRect.new()
var _opening: Tween
const PER_PAGE := 25
var _low := Control.new()                # onderin: munten en hulpjes
var _low_on := false
var _low_in := 0.0
var _purse := Control.new()
var _boosts: Array[JuicyButton] = []
var _coach := Control.new()              # uitleg: donkere waas en een tekstballon
var _teach := -1
var _aim := -1
var _tip := ""                # uitleg bij een nieuw obstakel, tot de eerste groep weg is
var _page := 0
var _coins := -1.0
var _coins_want := 0
var _font := FontVariation.new()


func _ready() -> void:
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font.base_font = preload("res://game/baloo2.ttf")
	_font.variation_opentype = {"wght": 800}
	_build_low()
	_root.add_child(_top)
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chip = JuicyButton.new(Vector2(190, 128), Palette.CREAM, JuicyButton.Icon.NONE, "1")
	_chip.pressed.connect(func() -> void: pick.emit(0))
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
	_bar.position = Vector2(270, 34)
	_bar.size = Vector2(width - 270 - 352, 56)
	_bar.queue_redraw()
	var under := 0.0
	if OS.has_feature("mobile"):
		var safe := DisplayServer.get_display_safe_area()
		var window := DisplayServer.window_get_size()
		under = maxf(0.0, window.y - safe.end.y) * size.y / maxf(window.y, 1.0)
	_home.arrange(size, 36 + inset, under)
	_low.position = Vector2(_top.position.x, size.y - (236 + under) * _low_in)
	_low.size = Vector2(width, 200)
	_purse.position = Vector2(40, 45)
	_purse.size = Vector2(270, 110)
	for i in _boosts.size():
		_boosts[i].position = Vector2(width - 40 - 190 - (2 - i) * 212, 0)
	if _panel:
		_panel.position = Vector2((size.x - _panel.size.x) / 2, (size.y - _panel.size.y) * _height)


func set_level(id: int) -> void:
	_chip.text = str(id)
	_tip = "TIP_%d" % id if id in [16, 21, 31, 41] else ""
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
	if _stats and is_instance_valid(_stats):
		_stats.text = "%d fps  %.1f ms  %dp  %s" % [Engine.get_frames_per_second(), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			DisplayServer.window_get_size().x * get_viewport().scaling_3d_scale, ProjectSettings.get_setting("application/config/version", "dev")]


func _box(on: CanvasItem, rect: Rect2, c: Color, r: float) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(int(r))
	sb.corner_detail = 14
	on.draw_style_box(sb, rect)


func _draw_bar() -> void:
	var h := _bar.size.y
	_box(_bar, Rect2(Vector2.ZERO, _bar.size), Palette.CREAM, h / 2)
	var inner := _bar.size.x - 16
	var w := maxf(h - 16, inner * _bar_value)
	if _bar_value > .001:
		_box(_bar, Rect2(8, 8, w, h - 16), Palette.GOOD, h / 2 - 8)
	_star(_bar, Vector2(_bar.size.x - 14, h / 2), 40.0, Color("ffc21c") if _bar_value > .985 else Color("e2cfb0"))


func _star(on: CanvasItem, at: Vector2, r: float, c: Color) -> void:
	for ring: Array in [[r * 1.22, Palette.CREAM], [r, c]]:
		var p := PackedVector2Array()
		for v in Palette.shape(2):
			p.append(at + Vector2(v.x, -v.y) * ring[0])
		on.draw_colored_polygon(p, ring[1])
		p.append(p[0])
		on.draw_polyline(p, ring[1], 2.0, true)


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
	_top.visible = not on
	if on:
		_tip = ""
		_coach.queue_redraw()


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
	var tw := create_tween().set_parallel()
	tw.tween_property(_overlay, "modulate:a", 0.0, .16)
	if _panel:
		tw.tween_property(_panel, "scale", Vector2.ONE * .85, .16).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(_overlay.hide)


func _open(size_px: Vector2, height := .5, dark := .55) -> Control:
	_height = height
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
		_box(panel, Rect2(Vector2(0, 16), size_px), Palette.INK.lightened(.1), 90)
		_box(panel, Rect2(Vector2.ZERO, size_px), Palette.CREAM, 90))
	_layout()
	_overlay.show()
	_overlay.modulate.a = 0.0
	panel.scale = Vector2.ONE * .6
	_opening = create_tween().set_parallel()
	var tw := _opening
	tw.tween_property(_overlay, "modulate:a", 1.0, .15)
	tw.tween_property(panel, "scale", Vector2.ONE, .42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return panel


func show_win(coins: int, place: int, before: int) -> void:
	# Laag en zonder donkere waas: het feest blijft in beeld.
	var panel := _open(Vector2(720, 790), .8, 0.0)
	_art(panel, 212, _draw_win)
	var row := Control.new()
	row.position = Vector2(360, 495)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row)
	var shown := [0]
	row.draw.connect(func() -> void:
		_draw_coins(row, Vector2(-165, 0), "+%d" % shown[0], 80)
		# Plek op de ranglijst, met een pijl als je gestegen bent.
		var w := _text(row, Vector2(165, 0), "#%d" % place, 80, Palette.INK)
		if place < before:
			var at := Vector2(165 + w / 2 + 42, 0)
			row.draw_colored_polygon(PackedVector2Array([at + Vector2(-26, 18), at + Vector2(0, -24), at + Vector2(26, 18)]), Palette.GOOD))
	var tw := row.create_tween()
	tw.tween_interval(.45)
	tw.tween_method(func(v: float) -> void:
		shown[0] = roundi(v)
		row.queue_redraw(), 0.0, float(coins), .5)
	tw.parallel().tween_callback(Sound.play.bind("pop", 1.3))
	var b := _button(panel, Vector2(400, 180), Vector2(260, 565), Palette.GOOD, JuicyButton.Icon.NEXT)
	_button(panel, Vector2(170, 180), Vector2(60, 565), Color("f3dfbd"), JuicyButton.Icon.HOME).pressed.connect(func() -> void: go_home.emit())
	b.ink = Palette.CREAM
	b.pressed.connect(func() -> void: next.emit())


## Tijd om: verder met extra tijd (munten of een filmpje), of opnieuw.
func show_lose(can_pay: bool, can_film: bool) -> void:
	var panel := _open(Vector2(820, 960))
	_art(panel, 235, _draw_lose)
	var more := "+%d" % int(Wallet.EXTRA_TIME)
	var pay := _button(panel, Vector2(330, 230), Vector2(65 if can_film else 245, 445), Color("ffc21c") if can_pay else Color("e2cfb0"), JuicyButton.Icon.NONE, more)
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
	_button(panel, Vector2(200, 150), Vector2(195, 740), Color("f3dfbd"), JuicyButton.Icon.HOME).pressed.connect(func() -> void: go_home.emit())
	_button(panel, Vector2(200, 150), Vector2(425, 740), Color("f3dfbd"), JuicyButton.Icon.RETRY).pressed.connect(func() -> void: retry.emit())


## Hulpje op en te weinig munten: eentje erbij voor een filmpje.
func show_offer(kind: int) -> void:
	var panel := _open(Vector2(720, 800))
	_art(panel, 478, func(on: Control) -> void: _text(on, Vector2.ZERO, tr("HELP_%d" % kind), 46, Palette.INK, 640))
	_button(panel, Vector2(110, 110), Vector2(565, 45), Color("f3dfbd"), JuicyButton.Icon.CLOSE).pressed.connect(hide_overlay)
	var what := _button(panel, Vector2(290, 290), Vector2(215, 130), BOOST[kind][1], BOOST[kind][0])
	what.ink = Palette.CREAM
	what.sub = "x1"
	what.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shop := _button(panel, Vector2(280, 200), Vector2(375, 535), Color("e8527f"), JuicyButton.Icon.SHOP)
	shop.ink = Palette.CREAM
	shop.pressed.connect(show_shop)
	var film := _button(panel, Vector2(280, 200), Vector2(65, 535), Palette.GOOD, JuicyButton.Icon.FILM)
	film.ink = Palette.CREAM
	film.pressed.connect(_play_film.bind(kind))


## Nepfilmpje om het gevoel te testen; hier komt later de echte reclame.
func _play_film(kind: int) -> void:
	if _film:
		return
	_moving_until = Time.get_ticks_msec() + 3400
	_film = Control.new()
	_film.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_film)
	_film.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var film := _film
	var t := [0.0]
	film.draw.connect(func() -> void:
		film.draw_rect(Rect2(Vector2.ZERO, film.size), Color("1d1430"))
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
	on.draw_string(_font, mid + Vector2(-w / 2, size_px * .34), what, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, c)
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
		_box(_purse, Rect2(Vector2.ZERO, _purse.size), Palette.CREAM, _purse.size.y / 2)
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
		b.color = Color("ffc21c") if aiming == kind else BOOST[kind][1]
		b.ink = Palette.INK if aiming == kind else Palette.CREAM
		b.queue_redraw()


func _draw_win(on: Control) -> void:
	for i in 12:
		var a := TAU * i / 12.0
		on.draw_line(Vector2.from_angle(a) * 185, Vector2.from_angle(a) * (215 + 15 * (i % 2)), Palette.KINDS[i % 6], 16, true)
	_star(on, Vector2.ZERO, 150, Color("ffc21c"))


## Verdrietige wekker: de tijd is om.
func _draw_lose(on: Control) -> void:
	for s: float in [-1.0, 1.0]:
		on.draw_circle(Vector2(92 * s, -132), 46, Palette.DANGER, true, -1, true)
		on.draw_line(Vector2(80 * s, 80), Vector2(112 * s, 128), Palette.DANGER, 30, true)
	on.draw_circle(Vector2(0, -30), 154, Palette.DANGER, true, -1, true)
	on.draw_circle(Vector2(0, -30), 130, Color("ffc21c"), true, -1, true)
	for s in [-1, 1]:
		on.draw_circle(Vector2(44 * s, -55), 15, Palette.INK, true, -1, true)
	on.draw_arc(Vector2(0, 55), 52, PI * 1.2, PI * 1.8, 24, Palette.INK, 16, true)


func show_picker(count: int, current: int, done: Dictionary, page := -1) -> void:
	var fresh := page < 0
	page = (current - 1) / PER_PAGE if fresh else page
	_page = page
	var pages := ceili(count / float(PER_PAGE))
	var panel := _open(Vector2(960, 1260))
	if not fresh:
		# Bladeren: niet opnieuw laten opspringen.
		_overlay.modulate.a = 1.0
		_opening.kill()
		panel.scale = Vector2.ONE
	_button(panel, Vector2(110, 110), Vector2(805, 45), Color("f3dfbd"), JuicyButton.Icon.CLOSE).pressed.connect(hide_overlay)
	for i in mini(PER_PAGE, count - page * PER_PAGE):
		var id := page * PER_PAGE + i + 1
		var b := _button(panel, Vector2(150, 150), Vector2(61 + (i % 5) * 172, 190 + (i / 5) * 172), Color("f3dfbd"), JuicyButton.Icon.NONE, str(id))
		if id == current:
			b.color = Palette.KINDS[4]
			b.ink = Palette.CREAM
		b.star = done.has(id)
		var open := id == 1 or id == current or done.has(id) or done.has(id - 1)
		if not open:
			b.icon = JuicyButton.Icon.LOCK
			b.text = ""
			b.color = Color("e6d6bb")
			b.ink = Color("a8977f")
		b.pressed.connect(func() -> void:
			if open:
				pick.emit(id)
			else:
				b.refuse())
	for side: int in [-1, 1]:
		if page + side >= 0 and page + side < pages:
			var b := _button(panel, Vector2(200, 120), Vector2(380 + side * 319, 1080), Color("f3dfbd"), JuicyButton.Icon.NEXT)
			b.flip = side < 0
			b.pressed.connect(func() -> void: show_picker(count, current, done, page + side))
	var dots := Control.new()
	dots.position = Vector2(480, 1135)
	dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dots.draw.connect(func() -> void:
		for i in pages:
			dots.draw_circle(Vector2((i - (pages - 1) / 2.0) * 46, 0), 13, Palette.KINDS[4] if i == page else Color("e2cfb0"), true, -1, true))
	panel.add_child(dots)


# --- winkel, ranglijst, cadeaus ----------------------------------------------------------

func ask_free_coins(from: JuicyButton) -> void:
	if films_left > 0:
		_play_film(-3)
	else:
		from.refuse()


func show_shop() -> void:
	var panel := _open(Vector2(980, 1480))
	_button(panel, Vector2(110, 110), Vector2(825, 40), Color("f3dfbd"), JuicyButton.Icon.CLOSE).pressed.connect(hide_overlay)
	_art(panel, 95, func(on: Control) -> void: _draw_coins(on, Vector2.ZERO, str(_wallet.coins), 84))
	var y := 180.0
	for item in Wallet.SHOP:
		if (item.id == "starter" and _wallet.starter_bought) or (item.id == "no_ads" and _wallet.no_ads):
			continue
		_shop_row(panel, y, item)
		y += 212
	_shop_row(panel, y, {"id": "film", "coins": Wallet.FILM_COINS, "help": 0, "price": ""})


func _shop_row(panel: Control, y: float, item: Dictionary) -> void:
	var special: bool = item.id == "starter"
	var row := Control.new()
	row.position = Vector2(45, y)
	row.size = Vector2(890, 192)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.draw.connect(func() -> void:
		_box(row, Rect2(Vector2.ZERO, row.size), Color("ffe08a") if special else Color("f7e8cd"), 50)
		if item.id == "no_ads":
			_text(row, Vector2(380, 96), tr("NO_ADS"), 54, Palette.INK, 360)
			return
		var n: int = {"film": 1, "small": 2, "starter": 3, "medium": 3, "large": 5}[item.id]
		for i in n:
			JuicyButton.draw_coin(row, Vector2(105 + (i - (n - 1) / 2.0) * 26, 96 - (i % 2) * 24), 46)
		_text(row, Vector2(370, 66 if special else 96), str(item.coins), 78, Palette.INK)
		if special:
			_text(row, Vector2(370, 140), tr("STARTER") % item.help, 40, Palette.INK, 380))
	panel.add_child(row)
	if item.id == "no_ads":
		var icon := _button(row, Vector2(150, 150), Vector2(30, 21), Color("8a7bd0"), JuicyButton.Icon.NO_ADS)
		icon.ink = Palette.CREAM
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var b := _button(row, Vector2(270, 140), Vector2(595, 26), Palette.GOOD, JuicyButton.Icon.NONE, item.price)
	b.ink = Palette.CREAM
	if item.id == "film":
		b.icon = JuicyButton.Icon.FILM
		if films_left <= 0:
			b.color = Color("a9b8ae")
		b.pressed.connect(func() -> void: ask_free_coins(b))
	else:
		b.pressed.connect(func() -> void: _confirm_test(item))


## In de testversie kost niets echt geld; dat moet niemand kunnen missen.
func _confirm_test(item: Dictionary) -> void:
	var panel := _open(Vector2(760, 640))
	_button(panel, Vector2(110, 110), Vector2(605, 40), Color("f3dfbd"), JuicyButton.Icon.CLOSE).pressed.connect(show_shop)
	_art(panel, 270, func(on: Control) -> void:
		_text(on, Vector2(0, -130), "TEST", 90, Palette.DANGER)
		_text(on, Vector2(0, -10), item.price, 84, Palette.INK)
		_text(on, Vector2(0, 85), tr("TEST_BUY"), 44, Palette.INK, 680))
	var b := _button(panel, Vector2(360, 170), Vector2(200, 420), Palette.GOOD, JuicyButton.Icon.CHECK)
	b.ink = Palette.CREAM
	b.pressed.connect(func() -> void: buy.emit(item.id))


## Cadeau, aankoop of prijs van de ranglijst. Staat al op je rekening; dit is het feestje erbij.
func show_prize(coins: int, help: int, note: String, then: Callable) -> void:
	var panel := _open(Vector2(760, 860))
	_art(panel, 250, func(on: Control) -> void:
		for i in 12:
			var a := TAU * i / 12.0
			on.draw_line(Vector2.from_angle(a) * 175, Vector2.from_angle(a) * (200 + 15 * (i % 2)), Palette.KINDS[i % 6], 16, true)
		JuicyButton.draw_gift(on, Vector2(0, 10), 230))
	_art(panel, 535, func(on: Control) -> void:
		_text(on, Vector2(0, -45), note, 50, Palette.INK, 680)
		if coins > 0:
			_draw_coins(on, Vector2(-130 if help > 0 else 0, 55), "+%d" % coins, 76)
		if help > 0:
			_text(on, Vector2(190, 55), tr("HELPERS") % help, 44, Palette.INK, 290))
	var b := _button(panel, Vector2(360, 170), Vector2(200, 645), Palette.GOOD, JuicyButton.Icon.CHECK)
	b.ink = Palette.CREAM
	b.pressed.connect(then)
	Sound.play("win")


## De eerste drie, en de plekken rond jou.
func show_ranking(table: Array, left: int) -> void:
	var me := 0
	for i in table.size():
		if table[i][3]:
			me = i
	var from := clampi(me - 2, 3, table.size() - 5)
	var shown := range(3) + range(from, from + 5)
	var panel := _open(Vector2(980, 1400))
	_button(panel, Vector2(110, 110), Vector2(825, 40), Color("f3dfbd"), JuicyButton.Icon.CLOSE).pressed.connect(hide_overlay)
	var list := Control.new()
	list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list.draw.connect(func() -> void:
		_text(list, Vector2(430, 70), tr("RANKING"), 72, Palette.INK, 640)
		_text(list, Vector2(430, 135), tr("TIME_LEFT") % [left / 86400, left / 3600 % 24], 42, Color(Palette.INK, .65))
		for n in shown.size():
			var i: int = shown[n]
			var y := 195.0 + n * 134 + (24 if n >= 3 else 0)
			var row: Array = table[i]
			_box(list, Rect2(45, y, 890, 120), Color("ffc21c") if row[3] else Color("f7e8cd"), 44)
			if i < 3:
				list.draw_circle(Vector2(115, y + 60), 42, [Color("ffb800"), Color("b9c3d6"), Color("d9935a")][i], true, -1, true)
				list.draw_arc(Vector2(115, y + 60), 42, 0, TAU, 40, Palette.CREAM, 5, true)
			_text(list, Vector2(115, y + 60), str(i + 1), 52, Palette.CREAM if i < 3 else Palette.INK)
			_face(list, Vector2(230, y + 60), row[2])
			var name: String = tr("YOU") if row[3] else row[0]
			list.draw_string(_font, Vector2(300, y + 78), name, HORIZONTAL_ALIGNMENT_LEFT, 330, 54, Palette.INK)
			var prize := Rivals.prize(i + 1)
			if prize > 0:
				_draw_coins(list, Vector2(610, y + 60), str(prize), 40)
			var w := _font.get_string_size(str(row[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 54).x
			list.draw_string(_font, Vector2(895 - w, y + 78), str(row[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 54, Palette.INK)
		_text(list, Vector2(490, 1335), tr("BOTS"), 36, Color(Palette.INK, .6), 880))
	panel.add_child(list)


## Hoofd met muts, zoals de mensen in het spel.
func _face(on: CanvasItem, at: Vector2, i: int) -> void:
	on.draw_circle(at + Vector2(0, 4), 42, Palette.HAIR[i * 3 % Palette.HAIR.size()], true, -1, true)
	on.draw_circle(at + Vector2(0, 10), 35, Palette.SKIN[(i * 7 + 3) % Palette.SKIN.size()], true, -1, true)
	var cap := PackedVector2Array()
	for n in 17:
		cap.append(at + Vector2(0, -6) + Vector2.from_angle(PI + PI * n / 16.0) * 43)
	on.draw_colored_polygon(cap, Palette.KINDS[i % 6])
	on.draw_line(at + Vector2(-42, -6), at + Vector2(42, -6), Palette.CREAM, 12, true)
	for x: float in [-13.0, 13.0]:
		on.draw_circle(at + Vector2(x, 13), 5, Palette.INK, true, -1, true)
	on.draw_arc(at + Vector2(0, 20), 11, .3, PI - .3, 12, Palette.INK, 4, true)


## Muziek, geluid en (waar het kan) trillen aan of uit.
func show_settings() -> void:
	var rows: Array = [[JuicyButton.Icon.MUSIC, Sound.it.music_on, func(on: bool) -> void: Sound.it.set_music(on)],
		[JuicyButton.Icon.SPEAKER, Sound.it.effects_on, func(on: bool) -> void: Sound.it.effects_on = on]]
	if Sound.can_buzz():
		rows.append([JuicyButton.Icon.BUZZ, Sound.it.buzz_on, func(on: bool) -> void:
			Sound.it.buzz_on = on
			Sound.buzz(30)])
	var panel := _open(Vector2(820, 560))
	var close := JuicyButton.new(Vector2(110, 110), Color("f3dfbd"), JuicyButton.Icon.CLOSE)
	close.position = Vector2(665, 45)
	close.pressed.connect(hide_overlay)
	panel.add_child(close)
	if not at_home:
		_button(panel, Vector2(110, 110), Vector2(45, 45), Color("f3dfbd"), JuicyButton.Icon.HOME).pressed.connect(func() -> void: go_home.emit())
	for i in rows.size():
		var b := JuicyButton.new(Vector2(200, 200), Palette.GOOD, rows[i][0])
		var show := func(on: bool) -> void:
			b.off = not on
			b.color = Palette.GOOD if on else Color("e2cfb0")
			b.ink = Palette.CREAM if on else Palette.INK
			b.queue_redraw()
		show.call(rows[i][1])
		b.position = Vector2(410 - rows.size() * 120 + i * 240 + 20, 200)
		b.pressed.connect(func() -> void:
			show.call(b.off)
			rows[i][2].call(not b.off)
			settings_changed.emit())
		panel.add_child(b)
	_stats = Label.new()
	_stats.position = Vector2(70, 465)
	_stats.add_theme_font_override("font", preload("res://game/baloo2.ttf"))
	_stats.add_theme_font_size_override("font_size", 32)
	_stats.add_theme_color_override("font_color", Color(Palette.INK, .6))
	panel.add_child(_stats)
