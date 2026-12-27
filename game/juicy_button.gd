class_name JuicyButton
extends Control
## Bolle knop met diepte die direct indrukt en terugveert. Vorm en iconen komen uit Blender (game/ui.gd).

signal pressed

enum Icon { NONE, NEXT, RETRY, CLOSE, GEAR, MUSIC, SPEAKER, BUZZ, PAUSE, SURF, ARTIST, FILM, LOCK, HOME, SHOP, COINS, CHECK, LIVES, HOURGLASS, ROCKET, DOUBLE }
const PICTURE := {Icon.NEXT: "next", Icon.RETRY: "retry", Icon.CLOSE: "close", Icon.GEAR: "gear", Icon.MUSIC: "music", Icon.SPEAKER: "speaker",
	Icon.BUZZ: "buzz", Icon.PAUSE: "clock", Icon.SURF: "surf", Icon.ARTIST: "mic", Icon.FILM: "film", Icon.LOCK: "lock", Icon.HOME: "home",
	Icon.SHOP: "shop", Icon.CHECK: "check",
	Icon.HOURGLASS: "hourglass", Icon.ROCKET: "rocket", Icon.DOUBLE: "double"}

var count := 0               # getal in het hart

var color := Palette.CREAM
var ink := Palette.INK
var icon := Icon.NONE
var text := ""
var star := false
var sub := ""               # regel eronder: "x2", een prijs ("60") of "film"
var big_sub := false         # alleen een prijs, in het midden
var flip := false           # pijl de andere kant op
var pulse := 0.0             # rustig ademen, om op te vallen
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
	pivot_offset = size / 2
	scale = Vector2.ONE * (1.0 - .045 * _down + pulse * sin(Time.get_ticks_msec() * .0035))


func _draw() -> void:
	var r := minf(size.x, size.y) * .36
	var depth := size.y * .09
	var push := clampf(_down, -.5, 1.2) * depth
	var face := Rect2(Vector2(0, push), Vector2(size.x, size.y - depth))
	var under := Rect2(Vector2(0, depth), Vector2(size.x, size.y - depth))
	Ui.shadow(self, under, r, .22, size.y * .05)
	Ui.box(self, under, color.darkened(.32), r)
	Ui.box(self, face, color, r, Ui.Shape.BUTTON)
	var mid := face.get_center()
	var u := face.size.y
	if big_sub:
		_draw_sub(mid, u * .54)
	elif sub != "":
		_draw_sub(mid + Vector2(0, u * .29), u * .3)
		mid.y -= u * .15
		u *= .74
	var side := size.x * .5
	match icon:
		Icon.COINS:
			draw_coin(self, mid + Vector2(-side + u * .52, 0), u * .34)
			_plus(mid + Vector2(side - u * .42, 0), u)
		Icon.LIVES:
			var heart := mid + Vector2(-side + u * .55, 0)
			draw_heart(self, heart, u * .42)
			if count < 0:
				Ui.icon(self, "infinity", heart, u * .52, Palette.CREAM)
			else:
				var hs := int(u * .48)
				var what := str(count)
				Ui.text(self, _font, heart + Vector2(-_font.get_string_size(what, HORIZONTAL_ALIGNMENT_LEFT, -1, hs).x / 2, hs * .29), what, hs, Palette.CREAM)
				if count < Wallet.LIVES:
					_plus(mid + Vector2(side - u * .42, 0), u)
		Icon.NONE:
			pass
		_:
			var what: String = PICTURE[icon]
			var big := u * (.6 if Ui.NAMES.find(what) < Ui.WHITE else .84 if sub == "" else 1.0)
			if flip:
				draw_set_transform(mid, 0.0, Vector2(-1, 1))
				Ui.icon(self, what, Vector2.ZERO, big, ink)
				draw_set_transform(Vector2.ZERO)
			else:
				if ink.get_luminance() > .75 and Ui.NAMES.find(what) < Ui.WHITE:
					Ui.icon(self, what, mid + Vector2(0, u * .03), big, Palette.INK, .3)
				Ui.icon(self, what, mid, big, ink)
	if off:
		Ui.icon(self, "slash", mid, u * .72)
	if text != "":
		var fs := int(u * .56)
		var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var room := size.x * .86 if icon == Icon.NONE else size.x - u * (1.95 if icon == Icon.LIVES else 1.75)
		if w > room:
			fs = int(fs * room / w)
			w = room
		if icon == Icon.COINS:
			mid.x += u * .08
		if icon == Icon.LIVES:
			mid.x += u * (.12 if count >= 0 and count < Wallet.LIVES else .4)
		Ui.text(self, _font, mid + Vector2(-w / 2, fs * .33), text, fs, ink)
	if star:
		var at := Vector2(size.x - u * .14, push + u * .14)
		Ui.box(self, Rect2(at - Vector2.ONE * u * .19, Vector2.ONE * u * .38), Palette.GOOD, u * .19, Ui.Shape.BUTTON)
		Ui.icon(self, "check", at, u * .27, Palette.CREAM)


func _plus(at: Vector2, u: float) -> void:
	Ui.box(self, Rect2(at - Vector2.ONE * u * .24, Vector2.ONE * u * .48), Palette.GOOD, u * .24, Ui.Shape.BUTTON)
	Ui.icon(self, "plus", at, u * .32, Palette.CREAM)


func _draw_sub(at: Vector2, h: float) -> void:
	if sub == "film":
		Ui.icon(self, "film", at, h * 1.55)
		return
	var fs := int(h * .95)
	var w := _font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var coin := h * 1.1 if sub.is_valid_int() else 0.0
	var room := size.x * .88 - coin
	if w > room:
		fs = int(fs * room / w)
		w = room
	if coin > 0.0:
		draw_coin(self, at + Vector2(-w / 2 - h * .06, 0), h * .5)
	Ui.text(self, _font, at + Vector2((coin - w) / 2, fs * .34), sub, fs, ink)


# De iconen vullen 86% van hun vakje; r is de halve breedte van wat je ziet.
static func draw_coin(on: CanvasItem, at: Vector2, r: float) -> void:
	Ui.icon(on, "coin", at, r * 2.32)


static func draw_heart(on: CanvasItem, at: Vector2, r: float) -> void:
	Ui.icon(on, "heart", at, r * 2.32)


## Kan nu niet: nee schudden.
func refuse() -> void:
	Sound.play("locked")
	var x := position.x
	var tw := create_tween()
	for d: float in [12.0, -10.0, 6.0, 0.0]:
		tw.tween_property(self, "position:x", x + d, .05)
