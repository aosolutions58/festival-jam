class_name Hud
extends CanvasLayer
## Interface zonder zinnen: cijfers, vormen en knoppen.

signal retry
signal next
signal pick(level_id: int)
signal settings_changed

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


func _ready() -> void:
	add_child(_root)
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	_root.add_child(_overlay)
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.hide()
	_scrim.color = Color(Palette.INK, .55)
	_scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.add_child(_scrim)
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
	if _panel:
		_panel.position = Vector2((size.x - _panel.size.x) / 2, (size.y - _panel.size.y) * _height)


func set_level(id: int) -> void:
	_chip.text = str(id)
	_chip.queue_redraw()
	_bar_value = 0.0
	_bar_target = 0.0
	_bar.queue_redraw()


func set_progress(done: int, total: int) -> void:
	_bar_target = float(done) / total


func _process(delta: float) -> void:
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


## Menu open: de klok staat stil.
func is_open() -> bool:
	return _overlay.visible


## Net geopend of een balk die loopt: dan soepel tekenen.
func is_moving() -> bool:
	return Time.get_ticks_msec() < _moving_until or absf(_bar_target - _bar_value) > .003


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
	var tw := create_tween().set_parallel()
	tw.tween_property(_overlay, "modulate:a", 1.0, .15)
	tw.tween_property(panel, "scale", Vector2.ONE, .42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return panel


func show_result(won: bool) -> void:
	# Na winst laag en zonder donkere waas: het feest blijft in beeld.
	var panel := _open(Vector2(720, 700), .78, 0.0) if won else _open(Vector2(720, 700))
	var art := Control.new()
	art.position = Vector2(360, 235)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.draw.connect(_draw_win.bind(art) if won else _draw_lose.bind(art))
	panel.add_child(art)
	art.scale = Vector2.ONE * .01
	var tw := create_tween()
	tw.tween_interval(.14)
	tw.tween_property(art, "scale", Vector2.ONE, .5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var b := JuicyButton.new(Vector2(400, 180), Palette.GOOD if won else Color("ffc21c"),
		JuicyButton.Icon.NEXT if won else JuicyButton.Icon.RETRY)
	b.ink = Palette.CREAM if won else Palette.INK
	b.position = Vector2(160, 455)
	b.pressed.connect(func() -> void: (next if won else retry).emit())
	panel.add_child(b)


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


func show_picker(count: int, current: int, done: Dictionary) -> void:
	var rows := ceili(count / 5.0)
	var panel := _open(Vector2(960, 250 + rows * 172))
	var close := JuicyButton.new(Vector2(110, 110), Color("f3dfbd"), JuicyButton.Icon.CLOSE)
	close.position = Vector2(805, 45)
	close.pressed.connect(hide_overlay)
	panel.add_child(close)
	for i in count:
		var id := i + 1
		var b := JuicyButton.new(Vector2(150, 150), Color("8d4be6") if id == current else Color("f3dfbd"),
			JuicyButton.Icon.NONE, str(id))
		b.ink = Palette.CREAM if id == current else Palette.INK
		b.star = done.has(id)
		b.position = Vector2(61 + (i % 5) * 172, 190 + (i / 5) * 172)
		b.pressed.connect(func() -> void: pick.emit(id))
		panel.add_child(b)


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
