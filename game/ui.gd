class_name Ui
extends RefCounted
## Knoppen, kaarten en iconen uit Blender (art/build_art.py -- ui ui_big ui_faces ui_shapes).

enum Shape { BUTTON, CARD, WELL }        # bol, bijna vlak, verdiept

# Zelfde volgorde als GLYPHS + COLORED in build_art.py. De eerste WHITE stuks zijn wit en krijgen hier hun kleur.
const NAMES: Array[String] = ["next", "retry", "close", "check", "plus", "home", "gear", "music", "speaker", "buzz", "infinity", "arrow",
	"coin", "heart", "gift", "star", "lock", "film", "noads", "slash", "clock", "surf", "mic", "shop", "trophy", "stage", "cards", "wheel",
	"coins1", "coins2", "coins3", "medal1", "medal2", "medal3", "hourglass", "rocket", "double"]
const WHITE := 12
const BIG: Array[String] = ["winstar", "sadclock", "bigheart", "starter", "friends", "festival", "vip"]

const SHAPES := preload("res://game/art/ui_shapes.png")
const ICONS := preload("res://game/art/ui_icons.png")
const BIGS := preload("res://game/art/ui_big.png")
const FACES := preload("res://game/art/ui_faces.png")
const CELL := 192.0
const PAD := 6.0                         # rand in het plaatje, met twee punten speling voor een gladde rand
const RAD := 82.0


## Vlak met ronde hoeken van `r`; de hoeken blijven rond, het midden rekt mee.
static func box(on: CanvasItem, rect: Rect2, c: Color, r: float, shape := Shape.CARD) -> void:
	r = minf(r, minf(rect.size.x, rect.size.y) / 2.0)
	var column := 0.0 if shape == Shape.BUTTON else CELL
	_nine(on, rect, c, r, Vector2(column, 0), shape == Shape.WELL)
	if shape != Shape.WELL and c.a > .9:
		_nine(on, rect, Color.WHITE, r, Vector2(column, CELL), false)


## Zachte schaduw onder een vlak.
static func shadow(on: CanvasItem, rect: Rect2, r: float, much := .3, drop := 14.0) -> void:
	rect.position.y += drop
	_nine(on, rect.grow(r * .18), Color(Palette.INK, much), r * 1.18, Vector2(CELL * 2, 0), false)


static func _nine(on: CanvasItem, rect: Rect2, c: Color, r: float, cell: Vector2, upside_down: bool) -> void:
	var out := 2.0 * r / 80.0
	rect = rect.grow(out)
	r += out
	var xs := [rect.position.x, rect.position.x + r, rect.end.x - r, rect.end.x]
	var ys := [rect.position.y, rect.position.y + r, rect.end.y - r, rect.end.y]
	var from := [PAD, PAD + RAD, CELL - PAD - RAD, CELL - PAD]
	for y in 3:
		for x in 3:
			var to := Rect2(xs[x], ys[y], xs[x + 1] - xs[x], ys[y + 1] - ys[y])
			if to.size.x < .01 or to.size.y < .01:
				continue
			var src := Rect2(cell + Vector2(from[x], from[y]), Vector2(from[x + 1] - from[x], from[y + 1] - from[y]))
			if upside_down:
				# Negatieve hoogte = gespiegeld; de plek blijft de linkerbovenhoek.
				src = Rect2(cell + Vector2(from[x], CELL - from[y + 1]), Vector2(src.size.x, -src.size.y))
			on.draw_texture_rect_region(SHAPES, to, src, c)


## Icoon van `size` breed rond `mid`. tint geldt alleen voor de witte.
static func icon(on: CanvasItem, what: String, mid: Vector2, size: float, tint := Color.WHITE, alpha := 1.0) -> void:
	var i := NAMES.find(what)
	var c := tint if i < WHITE else Color.WHITE
	c.a *= alpha
	on.draw_texture_rect_region(ICONS, Rect2(mid - Vector2.ONE * size / 2, Vector2.ONE * size), Rect2(i % 7 * 160, i / 7 * 160, 160, 160), c)


static func big(on: CanvasItem, what: String, mid: Vector2, size: float) -> void:
	var i := BIG.find(what)
	on.draw_texture_rect_region(BIGS, Rect2(mid - Vector2.ONE * size / 2, Vector2.ONE * size), Rect2(i % 4 * 320, i / 4 * 320, 320, 320))


## 0-18: gezicht met muts, 19-42: de kaarten uit de collectie.
static func face(on: CanvasItem, i: int, mid: Vector2, size: float) -> void:
	on.draw_texture_rect_region(FACES, Rect2(mid - Vector2.ONE * size / 2, Vector2.ONE * size), Rect2(i % 7 * 128, i / 7 * 128, 128, 128))


## Zonnestralen achter een prijs.
static func rays(on: CanvasItem, mid: Vector2, size: float, c: Color) -> void:
	on.draw_texture_rect_region(SHAPES, Rect2(mid - Vector2.ONE * size / 2, Vector2.ONE * size), Rect2(CELL * 2, CELL, CELL, CELL), c)


## Tekst met een zacht randje schaduw als hij licht is.
static func text(on: CanvasItem, font: Font, at: Vector2, what: String, size: int, c: Color, room := -1.0) -> void:
	if c.get_luminance() > .75:
		on.draw_string(font, at + Vector2(0, size * .055), what, HORIZONTAL_ALIGNMENT_LEFT, room, size, Color(Palette.INK, .38 * c.a))
	on.draw_string(font, at, what, HORIZONTAL_ALIGNMENT_LEFT, room, size, c)
