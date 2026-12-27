class_name JuicyButton
extends Control
## Ronde knop met diepte die direct indrukt en terugveert. Tekent zijn eigen icoon.

signal pressed

enum Icon { NONE, NEXT, RETRY, CLOSE, GEAR, MUSIC, SPEAKER, BUZZ, PAUSE, SURF, ARTIST, FILM, LOCK, HOME, SHOP, TROPHY, GRID, COINS, CHECK, NO_ADS, LIVES }

var picture: Texture2D       # plaatje in plaats van een icoon
var dot := false             # rood bolletje: hier kun je iets
var count := 0               # getal in het hart

var color := Palette.CREAM
var ink := Palette.INK
var icon := Icon.NONE
var text := ""
var star := false
var sub := ""               # regel eronder: "x2", een prijs ("60") of "film"
var big_sub := false         # alleen een prijs, in het midden
var flip := false           # pijl de andere kant op
var off := false             # streep door het icoon
var _down := 0.0
var _vel := 0.0
var _held := false
var _font := FontVariation.new()


func _init(size_px: Vector2, c: Color, i := Icon.NONE, label := "") -> void:
	custom_minimum_size = size_px
	size = size_px
	color = c
	icon = i
	text = label
	_font.base_font = preload("res://game/baloo2.ttf")
	_font.variation_opentype = {"wght": 800}


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if event.pressed:
			_held = true
		elif _held:
			_held = false
			_vel = -7.0
			if Rect2(Vector2.ZERO, size).grow(40).has_point(event.position):
				Sound.play("button")
				pressed.emit()


func _process(delta: float) -> void:
	delta = minf(delta, .02)
	var target := 1.0 if _held else 0.0
	_vel += ((target - _down) * 900.0 - _vel * 28.0) * delta
	_down += _vel * delta
	if absf(_vel) > .01 or absf(target - _down) > .002:
		queue_redraw()


func _draw() -> void:
	var r := minf(size.x, size.y) * .36
	var depth := size.y * .09
	var push := clampf(_down, -.5, 1.2) * depth
	var face := Rect2(Vector2(0, push), Vector2(size.x, size.y - depth))
	_box(Rect2(Vector2(0, depth), Vector2(size.x, size.y - depth)), color.darkened(.28), r)
	_box(face, color, r)
	var mid := face.get_center()
	var u := face.size.y
	if big_sub:
		_draw_sub(mid, u * .42)
	elif sub != "":
		_draw_sub(mid + Vector2(0, u * .29), u * .3)
		mid.y -= u * .14
		u *= .74
	if picture:
		draw_texture_rect(picture, Rect2(mid - Vector2.ONE * u * .52, Vector2.ONE * u * 1.04), false)
	match icon:
		Icon.PAUSE:
			draw_arc(mid, u * .29, 0, TAU, 40, ink, u * .08, true)
			for s: float in [-1.0, 1.0]:
				draw_line(mid + Vector2(.085 * s, -.11) * u, mid + Vector2(.085 * s, .11) * u, ink, u * .08, true)
		Icon.SURF:
			# Iemand met de armen omhoog, opgetild.
			draw_circle(mid + Vector2(0, -.13) * u, u * .1, ink, true, -1, true)
			for s: float in [-1.0, 1.0]:
				draw_line(mid + Vector2(.05 * s, .06) * u, mid + Vector2(.21 * s, -.2) * u, ink, u * .075, true)
				draw_line(mid + Vector2(.25 * s, .33) * u, mid + Vector2(0, .23) * u, ink, u * .08, true)
			_poly(Palette.round_rect(.17, .2, .07), mid + Vector2(0, .08) * u, u)
		Icon.ARTIST:
			var tilt := Vector2(-.7, .7)
			draw_line(mid - tilt * u * .06, mid + tilt * u * .36, ink, u * .11, true)
			draw_circle(mid - tilt * u * .17, u * .15, ink, true, -1, true)
			draw_line(mid + (-tilt * .05 + Vector2(-.13, -.13)) * u, mid + (-tilt * .05 + Vector2(.13, .13)) * u, color, u * .035, true)
			for a: float in [-.75, -.05]:
				draw_line(mid + (Vector2(.12, -.12) + Vector2.from_angle(a - .4) * .23) * u, mid + (Vector2(.12, -.12) + Vector2.from_angle(a - .4) * .31) * u, ink, u * .05, true)
		Icon.FILM:
			_film(mid, u)
		Icon.HOME:
			_poly(Palette.grow(PackedVector2Array([Vector2(-.24, -.01), Vector2(0, -.23), Vector2(.24, -.01)]), .04), mid, u)
			_poly(Palette.round_rect(.36, .27, .04), mid + Vector2(0, .12) * u, u)
			_poly(Palette.round_rect(.1, .17, .02), mid + Vector2(0, .17) * u, u, color)
		Icon.SHOP:
			draw_arc(mid + Vector2(0, -.08) * u, u * .12, PI, TAU, 24, ink, u * .06, true)
			_poly(Palette.grow(PackedVector2Array([Vector2(-.2, -.06), Vector2(.2, -.06), Vector2(.25, .25), Vector2(-.25, .25)]), .04), mid, u)
			draw_arc(mid + Vector2(0, .03) * u, u * .1, 0, PI, 24, color, u * .05, true)
		Icon.TROPHY:
			for s: float in [-1.0, 1.0]:
				draw_arc(mid + Vector2(.2 * s, -.12) * u, u * .09, 0, TAU, 24, ink, u * .045, true)
			_poly(Palette.grow(PackedVector2Array([Vector2(-.17, -.25), Vector2(.17, -.25), Vector2(.14, -.03), Vector2(.05, .07), Vector2(-.05, .07), Vector2(-.14, -.03)]), .03), mid, u)
			draw_line(mid + Vector2(0, .05) * u, mid + Vector2(0, .22) * u, ink, u * .08, true)
			_poly(Palette.round_rect(.32, .1, .04), mid + Vector2(0, .25) * u, u)
		Icon.GRID:
			for x in 3:
				for y in 3:
					_poly(Palette.round_rect(.14, .14, .04), mid + Vector2(x - 1, y - 1) * .19 * u, u)
		Icon.COINS:
			draw_coin(self, mid + Vector2(-size.x * .5 + u * .52, 0), u * .3)
			var at := mid + Vector2(size.x * .5 - u * .42, 0)
			draw_circle(at, u * .23, Palette.GOOD, true, -1, true)
			for d: Vector2 in [Vector2(.12, 0), Vector2(0, .12)]:
				draw_line(at - d * u, at + d * u, Palette.CREAM, u * .07, true)
		Icon.LIVES:
			var heart := mid + Vector2(-size.x * .5 + u * .55, 0)
			draw_heart(self, heart, u * .37)
			var what := "∞" if count < 0 else str(count)
			if count < 0:
				for s: float in [-1.0, 1.0]:
					draw_arc(heart + Vector2(.095 * s, -.02) * u, u * .085, 0, TAU, 24, Palette.CREAM, u * .055, true)
			else:
				var hs := int(u * .48)
				draw_string(_font, heart + Vector2(-_font.get_string_size(what, HORIZONTAL_ALIGNMENT_LEFT, -1, hs).x / 2, hs * .29), what, HORIZONTAL_ALIGNMENT_LEFT, -1, hs, Palette.CREAM)
			if count >= 0 and count < Wallet.LIVES:
				var plus := mid + Vector2(size.x * .5 - u * .42, 0)
				draw_circle(plus, u * .23, Palette.GOOD, true, -1, true)
				for d: Vector2 in [Vector2(.12, 0), Vector2(0, .12)]:
					draw_line(plus - d * u, plus + d * u, Palette.CREAM, u * .07, true)
		Icon.CHECK:
			draw_polyline(PackedVector2Array([mid + Vector2(-.2, .02) * u, mid + Vector2(-.05, .16) * u, mid + Vector2(.22, -.15) * u]), ink, u * .11, true)
		Icon.NO_ADS:
			_film(mid, u)
			draw_line(mid + Vector2(-.3, .27) * u, mid + Vector2(.3, -.27) * u, color, u * .16, true)
			draw_line(mid + Vector2(-.3, .27) * u, mid + Vector2(.3, -.27) * u, Palette.DANGER, u * .08, true)
		Icon.LOCK:
			draw_arc(mid + Vector2(0, -.06) * u, u * .13, PI, TAU, 24, ink, u * .07, true)
			_poly(Palette.round_rect(.38, .28, .06), mid + Vector2(0, .1) * u, u)
		Icon.NEXT:
			var p := Palette.grow(PackedVector2Array([Vector2(-.13, -.19), Vector2(.2, 0), Vector2(-.13, .19)]), .06)
			_poly(p, mid + Vector2(u * .01, 0), -u if flip else u)
		Icon.RETRY:
			draw_arc(mid, u * .22, -PI * .28, PI * 1.35, 32, ink, u * .095, true)
			var tip := mid + Vector2.from_angle(-PI * .3) * u * .22
			_poly(Palette.grow(PackedVector2Array([Vector2(-.13, -.09), Vector2(.09, -.12), Vector2(.06, .1)]), .02), tip, u)
		Icon.CLOSE:
			for s in [-1, 1]:
				draw_line(mid + Vector2(-.17, -.17 * s) * u, mid + Vector2(.17, .17 * s) * u, ink, u * .11, true)
		Icon.GEAR:
			for i in 8:
				var a := Vector2.from_angle(TAU * i / 8.0)
				draw_line(mid + a * u * .16, mid + a * u * .29, ink, u * .11, true)
			draw_arc(mid, u * .165, 0, TAU, 40, ink, u * .11, true)
		Icon.MUSIC:
			for s: float in [-1.0, 1.0]:
				draw_circle(mid + Vector2(s * .16 - .05, .17 - s * .03) * u, u * .09, ink, true, -1, true)
				draw_line(mid + Vector2(s * .16 + .015, .16 - s * .03) * u, mid + Vector2(s * .16 + .015, -.18 - s * .03) * u, ink, u * .05, true)
			draw_line(mid + Vector2(-.17, -.13) * u, mid + Vector2(.2, -.19) * u, ink, u * .1, true)
		Icon.SPEAKER:
			_poly(Palette.grow(PackedVector2Array([Vector2(-.26, -.07), Vector2(-.17, -.07), Vector2(-.04, -.18), Vector2(-.04, .18), Vector2(-.17, .07), Vector2(-.26, .07)]), .025), mid, u)
			for r2: float in [.13, .24]:
				draw_arc(mid + Vector2(.02, 0) * u, u * r2, -PI * .28, PI * .28, 20, ink, u * .055, true)
		Icon.BUZZ:
			_poly(Palette.round_rect(.24, .42, .05), mid, u)
			for s: float in [-1.0, 1.0]:
				draw_line(mid + Vector2(.2 * s, -.11) * u, mid + Vector2(.2 * s, .11) * u, ink, u * .05, true)
				draw_line(mid + Vector2(.29 * s, -.06) * u, mid + Vector2(.29 * s, .06) * u, ink, u * .05, true)
	if off:
		draw_line(mid + Vector2(-.24, .24) * u, mid + Vector2(.24, -.24) * u, color, u * .17, true)
		draw_line(mid + Vector2(-.24, .24) * u, mid + Vector2(.24, -.24) * u, Palette.DANGER, u * .08, true)
	if text != "":
		var fs := int(u * .56)
		var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var room := size.x * .86 if icon == Icon.NONE else size.x - u * (1.95 if icon == Icon.LIVES else 1.75)
		if w > room:
			fs = int(fs * room / w)
			w = room
		if icon == Icon.LIVES:
			mid.x += u * (.12 if count >= 0 and count < Wallet.LIVES else .4)
		draw_string(_font, mid + Vector2(-w / 2, fs * .33), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
	if dot:
		draw_circle(Vector2(size.x - u * .1, push + u * .1), u * .17, Palette.CREAM, true, -1, true)
		draw_circle(Vector2(size.x - u * .1, push + u * .1), u * .13, Palette.DANGER, true, -1, true)
	if star:
		_poly(Palette.shape(2), Vector2(size.x - u * .12, push + u * .12), u * .2, Color("ffc21c"), true)


func _film(at: Vector2, u: float) -> void:
	_poly(Palette.round_rect(.62, .46, .1), at, u)
	_poly(Palette.grow(PackedVector2Array([Vector2(-.06, -.1), Vector2(.1, 0), Vector2(-.06, .1)]), .02), at, u, color)


func _draw_sub(at: Vector2, h: float) -> void:
	if sub == "film":
		_film(at, h * 1.7)
		return
	var fs := int(h * .95)
	var w := _font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	if w > size.x * .82:
		fs = int(fs * size.x * .82 / w)
		w = size.x * .82
	var coin := h * .95 if sub.is_valid_int() else 0.0
	if coin > 0.0:
		draw_coin(self, at + Vector2(-w / 2 - h * .08, 0), h * .42)
	draw_string(_font, at + Vector2((coin - w) / 2, fs * .34), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)


static func draw_coin(on: CanvasItem, at: Vector2, r: float) -> void:
	on.draw_circle(at, r, Color("d98a00"), true, -1, true)
	on.draw_circle(at, r * .84, Color("ffc21c"), true, -1, true)
	var p := PackedVector2Array()
	for v in Palette.shape(2):
		p.append(at + Vector2(v.x, -v.y) * r * .52)
	on.draw_colored_polygon(p, Color("fff3c4"))


static func draw_heart(on: CanvasItem, at: Vector2, r: float, c := Color("ff3f58")) -> void:
	for ring: Array in [[r * 1.12, c.darkened(.25)], [r, c]]:
		var p := PackedVector2Array()
		for v in Palette.shape(0):
			p.append(at + Vector2(v.x, -v.y) * ring[0])
		on.draw_colored_polygon(p, ring[1])
		p.append(p[0])
		on.draw_polyline(p, ring[1], 2.0, true)


static func draw_gift(on: CanvasItem, at: Vector2, s: float) -> void:
	on.draw_rect(Rect2(at + Vector2(-.42, -.1) * s, Vector2(.84, .55) * s), Color("e8527f"))
	on.draw_rect(Rect2(at + Vector2(-.5, -.28) * s, Vector2(1.0, .24) * s), Color("ff7ba2"))
	on.draw_rect(Rect2(at + Vector2(-.09, -.28) * s, Vector2(.18, .73) * s), Color("ffd45c"))
	for x: float in [-1.0, 1.0]:
		on.draw_arc(at + Vector2(.15 * x, -.37) * s, s * .12, 0, TAU, 20, Color("ffd45c"), s * .08, true)


## Kan nu niet: nee schudden.
func refuse() -> void:
	Sound.play("locked")
	var x := position.x
	var tw := create_tween()
	for d: float in [12.0, -10.0, 6.0, 0.0]:
		tw.tween_property(self, "position:x", x + d, .05)


func _poly(p: PackedVector2Array, at: Vector2, s: float, c := ink, flip := false) -> void:
	var out := PackedVector2Array()
	for v in p:
		out.append(at + Vector2(v.x, -v.y if flip else v.y) * s)
	draw_colored_polygon(out, c)
	out.append(out[0])
	draw_polyline(out, c, 2.0, true)


func _box(rect: Rect2, c: Color, r: float) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(int(r))
	sb.corner_detail = 12
	draw_style_box(sb, rect)
