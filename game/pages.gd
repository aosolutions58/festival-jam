class_name Pages
extends RefCounted
## Alles wat je vanaf het beginscherm opent: winkel, ranglijst, collectie, profiel, hulpjes kiezen, levens.

const SAND := Color("dcd8cb")
const ROW := Color("e9e5d9")
const GREY := Color("9aa7a5")
const FACES := 12

var hud: Hud


func _init(owner_hud: Hud) -> void:
	hud = owner_hud


func tr_(key: String) -> String:
	return hud.tr(key)


## 3 dagen, 12:05:00 of 19:34.
func time_text(s: int) -> String:
	s = maxi(0, s)
	if s >= 86400:
		return hud.tr("DAYS") % [s / 86400, s / 3600 % 24]
	return "%d:%02d:%02d" % [s / 3600, s / 60 % 60, s % 60] if s >= 3600 else "%d:%02d" % [s / 60, s % 60]


func _close(panel: Control) -> void:
	# Als tabblad ga je weg via de balk onderin.
	if not hud.at_home or hud._page_tab < 0:
		hud._button(panel, Vector2(110, 110), Vector2(panel.size.x - 145, 35), SAND, JuicyButton.Icon.CLOSE).pressed.connect(func() -> void:
			# Ligt er een afgelopen level onder, dan is er niets om naar terug te gaan.
			if hud.at_home or hud.board.accept_input:
				hud.hide_overlay()
			else:
				hud.go_home.emit())


## Nog op slot: je ziet de bladzijde wel, met wat het is en vanaf welk level.
func _lock(panel: Control, which: Home.Tab, about: String) -> void:
	var from := hud._home.locked(which)
	if from == 0:
		return
	_layer(panel, func(on: Control) -> void:
		var top := 165.0 if which == Home.Tab.RANKING else 105.0
		hud._box(on, Rect2(20, top, panel.size.x - 40, panel.size.y - top - 20), Color(Palette.CREAM, .78), 46)
		var mid := Vector2(panel.size.x / 2, panel.size.y / 2 + 40)
		Ui.shadow(on, Rect2(mid - Vector2(400, 290), Vector2(800, 580)), 70, .3)
		Ui.box(on, Rect2(mid - Vector2(400, 290), Vector2(800, 580)), Home.BLUE, 70, Ui.Shape.BUTTON)
		Ui.icon(on, "lock", mid + Vector2(0, -170), 210)
		var lines := tr_(about).split("|")
		for n in lines.size():
			hud._text(on, mid + Vector2(0, -20 + n * 66), lines[n], 48, Palette.CREAM, 730)
		hud._box(on, Rect2(mid + Vector2(-260, 135), Vector2(520, 110)), Palette.CREAM, 50)
		hud._text(on, mid + Vector2(0, 190), tr_("OPENS") % from, 50, Palette.INK, 480))


func _layer(panel: Control, how: Callable) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(how.bind(c))
	panel.add_child(c)
	return c


func _mini(on: Control, at: Vector2, icon: JuicyButton.Icon, c: Color, s := 62.0) -> void:
	var b := hud._button(on, Vector2(s, s), at, c, icon)
	b.ink = Palette.CREAM
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE


# --- winkel ------------------------------------------------------------------------------

func show_shop() -> void:
	var w := hud._wallet
	var bundles := Wallet.SHOP.filter(func(i: Dictionary) -> bool: return i.help > 0 and not w.owned.has(i.id))
	var top := 40.0 if hud.at_home else 160.0
	var panel := hud._open(Vector2(1000, top + bundles.size() * 226 + 520), .5, .55, Home.Tab.SHOP)
	_close(panel)
	if not hud.at_home:
		_layer(panel, func(on: Control) -> void: hud._draw_coins(on, Vector2(500, 90), str(w.coins), 84))
	var y := top
	for item: Dictionary in bundles:
		_bundle(panel, y, item)
		y += 226
	var x := 40.0
	for item in Wallet.SHOP.filter(func(i: Dictionary) -> bool: return i.help == 0 and i.coins > 0):
		var n: int = {"small": 1, "medium": 2, "large": 3}[item.id]
		var box := Rect2(x, y, 294, 270)
		_layer(panel, func(on: Control) -> void:
			hud._box(on, box, ROW, 46)
			Ui.icon(on, "coins%d" % n, box.position + Vector2(147, 48), [170, 170, 140][n - 1])
			hud._text(on, box.position + Vector2(147, 132), str(item.coins), 52, Palette.INK))
		_price(panel, Vector2(x + 32, y + 158), item)
		x += 313
	y += 288
	_layer(panel, func(on: Control) -> void:
		hud._box(on, Rect2(40, y, 450, 160), ROW, 46)
		hud._box(on, Rect2(510, y, 450, 160), ROW, 46)
		hud._draw_coins(on, Vector2(620, y + 78), "+%d" % Wallet.FILM_COINS, 56)
		if w.no_ads:
			hud._text(on, Vector2(265, y + 80), tr_("NO_ADS"), 48, Palette.INK, 400)
		else:
			Ui.icon(on, "noads", Vector2(142, y + 62), 136)
			hud._text(on, Vector2(265, y + 136), tr_("NO_ADS_ABOUT"), 32, Color(Palette.INK, .75), 420))
	if not w.no_ads:
		_price(panel, Vector2(242, y + 14), Wallet.SHOP[-1])
	var film := hud._button(panel, Vector2(200, 100), Vector2(735, y + 30), Palette.GOOD if hud.films_left > 0 else GREY, JuicyButton.Icon.FILM)
	film.ink = Palette.CREAM
	film.pressed.connect(func() -> void:
		if hud.films_left > 0:
			hud._play_film(-3)
		else:
			film.refuse())


func _price(on: Control, at: Vector2, item: Dictionary) -> void:
	_buy_button(on, Vector2(230, 96), at, item)


## Geen prijs van Google (geen internet)? Dan is de knop grijs en zegt hij waarom.
func _buy_button(on: Control, size_px: Vector2, at: Vector2, item: Dictionary) -> void:
	var price := hud.store.price(item)
	var b := hud._button(on, size_px, at, Palette.GOOD if price != "" else GREY, JuicyButton.Icon.NONE, price if price != "" else "...")
	b.ink = Palette.CREAM
	b.pressed.connect(func() -> void:
		if price == "":
			b.refuse()
			hud.toast(tr_("NO_SHOP"))
		elif hud.store.fake:
			confirm_test(item)
		else:
			hud.store.buy(item.id))


func _bundle(panel: Control, y: float, item: Dictionary) -> void:
	var c: Color = {"starter": Color("f08a1c"), "friends": Color("2684c9"), "festival": Color("c93a36"), "vip": Color("27335c")}[item.id]
	var row := _layer(panel, func(on: Control) -> void:
		hud._box(on, Rect2(0, 8, 920, 206), c.darkened(.35), 50)
		Ui.box(on, Rect2(0, 0, 920, 206), c, 50, Ui.Shape.BUTTON)
		Ui.rays(on, Vector2(118, 104), 260, Color(1, 1, 1, .35))
		Ui.big(on, item.id, Vector2(118, 100), 232)
		Ui.text(on, hud._font, Vector2(240, 60), tr_("PACK_" + item.id.to_upper()), 48, Palette.CREAM, 380)
		JuicyButton.draw_coin(on, Vector2(264, 104), 28)
		Ui.text(on, hud._font, Vector2(302, 122), str(item.coins), 52, Palette.CREAM)
		JuicyButton.draw_heart(on, Vector2(478, 104), 28)
		Ui.icon(on, "infinity", Vector2(478, 104), 36, Palette.CREAM)
		Ui.text(on, hud._font, Vector2(514, 120), tr_("HOURS") % item.hours, 42, Palette.CREAM)
		# Zoveel van elk hulpje en elk startvoordeel.
		Ui.text(on, hud._font, Vector2(240, 180), "%dx" % item.help, 42, Palette.CREAM)
		for k in 6:
			Ui.icon(on, ["clock", "surf", "mic", "hourglass", "rocket", "double"][k], Vector2(342 + k * 54, 165), 62)
		if item.no_ads:
			Ui.icon(on, "noads", Vector2(702, 166), 72)
			hud._text(on, Vector2(816, 166), tr_("NO_ADS"), 40, Palette.CREAM, 158))
	row.position = Vector2(40, y)
	_buy_button(row, Vector2(250, 112), Vector2(642, 22 if item.no_ads else 44), item)


## In de testversie kost niets echt geld; dat moet niemand kunnen missen.
func confirm_test(item: Dictionary) -> void:
	var panel := hud._open(Vector2(760, 640))
	hud._button(panel, Vector2(110, 110), Vector2(605, 40), SAND, JuicyButton.Icon.CLOSE).pressed.connect(show_shop)
	hud._art(panel, 270, func(on: Control) -> void:
		hud._text(on, Vector2(0, -130), "TEST", 90, Palette.DANGER)
		hud._text(on, Vector2(0, -10), item.price, 84, Palette.INK)
		hud._text(on, Vector2(0, 85), tr_("TEST_BUY"), 44, Palette.INK, 680))
	var b := hud._button(panel, Vector2(360, 170), Vector2(200, 420), Palette.GOOD, JuicyButton.Icon.CHECK)
	b.ink = Palette.CREAM
	b.pressed.connect(func() -> void: hud.buy.emit(item.id))


# --- ranglijst ---------------------------------------------------------------------------

## De eerste drie, en de plekken rond jou.
func show_ranking(table: Array, left: int) -> void:
	var me := 0
	for i in table.size():
		if table[i][3]:
			me = i
	var from := clampi(me - 2, 3, table.size() - 5)
	var shown := range(3) + range(from, from + 5)
	var panel := hud._open(Vector2(980, 1400), .5, .55, Home.Tab.RANKING)
	_layer(panel, func(on: Control) -> void:
		hud._text(on, Vector2(490, 70), tr_("RANKING"), 72, Palette.INK, 800)
		hud._text(on, Vector2(490, 135), tr_("TIME_LEFT") % [left / 86400, left / 3600 % 24], 42, Color(Palette.INK, .65))
		for n in shown.size():
			var i: int = shown[n]
			var y := 195.0 + n * 134 + (24 if n >= 3 else 0)
			var row: Array = table[i]
			hud._box(on, Rect2(45, y, 890, 120), Color("ffc02e") if row[3] else ROW, 44)
			if i < 3:
				Ui.icon(on, "medal%d" % (i + 1), Vector2(115, y + 50), 132)
			hud._text(on, Vector2(115, y + (62 if i < 3 else 60)), str(i + 1), 52, Palette.CREAM if i < 3 else Palette.INK)
			face(on, Vector2(230, y + 56), row[2])
			var name: String = tr_("YOU") if row[3] else row[0]
			Ui.text(on, hud._font, Vector2(300, y + 78), name, 54, Palette.INK, 330)
			var prize := Rivals.prize(i + 1)
			if prize > 0:
				hud._draw_coins(on, Vector2(610, y + 60), str(prize), 40)
			var w := hud._font.get_string_size(str(row[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 54).x
			Ui.text(on, hud._font, Vector2(895 - w, y + 78), str(row[1]), 54, Palette.INK, -1)
		hud._text(on, Vector2(490, 1335), tr_("BOTS"), 36, Color(Palette.INK, .6), 880))
	_lock(panel, Home.Tab.RANKING, "RANKING_ABOUT")


# --- collectie ---------------------------------------------------------------------------

func show_cards(cards: Cards) -> void:
	var panel := hud._open(Vector2(1000, 1440), .5, .55, Home.Tab.CARDS)
	_layer(panel, func(on: Control) -> void:
		hud._text(on, Vector2(500, 62), "%s  %d/%d" % [tr_("TAB_CARDS"), cards.have.size(), Cards.total()], 60, Palette.INK, 900)
		for s in Cards.SETS.size():
			var y := 120.0 + s * 318
			hud._box(on, Rect2(30, y, 940, 302), ROW, 46)
			Ui.text(on, hud._font, Vector2(62, y + 60), tr_("SET_%d" % s), 46, Palette.INK, 500)
			if cards.in_set(s) == Cards.PER_SET:
				hud._star(on, Vector2(905, y + 42), 28)
			else:
				hud._draw_coins(on, Vector2(860, y + 44), "+%d" % Cards.SET_COINS, 42)
			for n in Cards.PER_SET:
				var id := s * Cards.PER_SET + n
				card(on, Vector2(124 + n * 150.5, y + 184), id, cards.have.has(id), 1.0))
	_lock(panel, Home.Tab.CARDS, "CARDS_ABOUT")


## Kaart van 138 x 196.
func card(on: CanvasItem, at: Vector2, id: int, known: bool, s: float) -> void:
	var size := Vector2(138, 196) * s
	Ui.shadow(on, Rect2(at - size / 2, size), 24 * s, .25, 7 * s)
	hud._box(on, Rect2(at - size / 2, size), Palette.CREAM, 24 * s)
	var c: Color = Cards.SETS[id / Cards.PER_SET][1]
	Ui.box(on, Rect2(at - size / 2, size).grow(-8 * s), c if known else Color("cbc6b8"), 18 * s, Ui.Shape.BUTTON if known else Ui.Shape.WELL)
	if known:
		Ui.rays(on, at + Vector2(0, -8) * s, 128 * s, Color(1, 1, 1, .4))
		Ui.face(on, 19 + id, at + Vector2(0, -10) * s, 126 * s)
		for n in id % Cards.PER_SET / 2 + 1:
			hud._star(on, at + Vector2((n - id % Cards.PER_SET / 2 * .5) * 32, 68) * s, 14 * s)
	else:
		hud._text(on, at, "?", int(80 * s), Color("918d82"))


## Hoofd met muts, zoals de mensen in het spel.
func face(on: CanvasItem, at: Vector2, i: int, s := 1.0) -> void:
	Ui.face(on, i, at + Vector2(0, -3) * s, 118 * s)


# --- je festival -------------------------------------------------------------------------

func show_build(festival: Festival) -> void:
	var panel := hud._open(Vector2(1000, 1500), .5, .55, Home.Tab.FESTIVAL)
	_close(panel)
	var spot := func(i: int) -> Vector2: return Vector2(30 + i % 3 * 317, 185 + i / 3 * 324)
	_layer(panel, func(on: Control) -> void:
		hud._text(on, Vector2(500, 66), "%s  %d/%d" % [tr_("FESTIVAL"), festival.built.size(), Festival.ITEMS.size()], 62, Palette.INK, 720)
		hud._text(on, Vector2(500, 134), tr_("FESTIVAL_GAIN") % Festival.PER_WIN, 38, Color(Palette.INK, .65), 760)
		for i in Festival.ITEMS.size():
			var at: Vector2 = spot.call(i)
			var have := festival.built.has(i)
			Ui.box(on, Rect2(at, Vector2(306, 312)), Color("cfe6cf") if have else ROW, 46, Ui.Shape.WELL if have else Ui.Shape.CARD)
			on.draw_texture_rect(Festival.icon(i), Rect2(at + Vector2(62, 2), Vector2(182, 182)), false)
			hud._text(on, at + Vector2(153, 200), tr_("FEST_%d" % i), 38, Palette.INK, 280))
	for i in Festival.ITEMS.size():
		var at: Vector2 = spot.call(i)
		var price: int = Festival.ITEMS[i].price
		if festival.built.has(i):
			_layer(panel, func(on: Control) -> void: Ui.icon(on, "check", at + Vector2(153, 262), 72, Palette.GOOD))
			continue
		var can: bool = hud._wallet.coins >= price
		var b := hud._button(panel, Vector2(236, 82), at + Vector2(35, 222), Palette.GOOD if can else Color("cfcaba"), JuicyButton.Icon.NONE)
		b.ink = Palette.CREAM if can else Palette.INK
		b.sub = str(price)
		b.big_sub = true
		b.pressed.connect(func() -> void:
			if can:
				hud.build.emit(i)
			else:
				b.refuse())


# --- profiel -----------------------------------------------------------------------------

func show_profile(level: int, stats: Dictionary, cards: Cards, pick_face: Callable) -> void:
	var panel := hud._open(Vector2(900, 1290))
	_close(panel)
	var who := [int(stats.face)]
	var me := _layer(panel, func(on: Control) -> void:
		Ui.shadow(on, Rect2(320, 70, 260, 260), 70, .3)
		Ui.box(on, Rect2(320, 70, 260, 260), Home.BLUE.lightened(.1), 70, Ui.Shape.BUTTON)
		Ui.box(on, Rect2(338, 88, 224, 224), Color("b9d3e6"), 58, Ui.Shape.WELL)
		face(on, Vector2(450, 196), who[0], 2.2)
		Ui.box(on, Rect2(330, 300, 240, 78), Color("ffc02e"), 39, Ui.Shape.BUTTON)
		hud._text(on, Vector2(450, 338), tr_("LEVEL") % level, 48, Palette.INK, 210))
	for side: int in [-1, 1]:
		var b := hud._button(panel, Vector2(120, 120), Vector2(390 + side * 215, 140), SAND, JuicyButton.Icon.NEXT)
		b.flip = side < 0
		b.pressed.connect(func() -> void:
			who[0] = posmod(who[0] + side, FACES)
			me.queue_redraw()
			pick_face.call(who[0]))
	var best: int = stats.best_place
	var rows: Array = [["STAT_WON", str(int(stats.wins))], ["STAT_FIRST", "%d%%" % roundi(100.0 * stats.wins / maxf(1, stats.tries))],
		["STAT_PEOPLE", str(int(stats.people))], ["STAT_STREAK", str(int(stats.best_streak))],
		["STAT_PLACE", "#%d" % best if best > 0 else "-"], ["TAB_CARDS", "%d/%d" % [cards.have.size(), Cards.total()]]]
	_layer(panel, func(on: Control) -> void:
		for i in rows.size():
			var y := 420.0 + i * 136
			hud._box(on, Rect2(45, y, 810, 118), ROW, 42)
			Ui.text(on, hud._font, Vector2(85, y + 75), tr_(rows[i][0]), 46, Palette.INK, 610)
			var w := hud._font.get_string_size(rows[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 58).x
			Ui.text(on, hud._font, Vector2(815 - w, y + 79), rows[i][1], 58, Color("4a55b8"), -1))


# --- voor je begint ----------------------------------------------------------------------

## Startvoordelen kiezen. Op? Dan koop je er hier een met munten.
func show_ready(id: int, reward: int) -> void:
	var w := hud._wallet
	var panel := hud._open(Vector2(900, 900))
	_close(panel)
	_layer(panel, func(on: Control) -> void:
		hud._text(on, Vector2(450, 95), tr_("LEVEL") % id, 84, Palette.INK, 560)
		hud._text(on, Vector2(450, 200), tr_("HARD") % Wallet.reward(id, true) if Wallet.hard(id) else tr_("READY"), 46, Color("c9302c") if Wallet.hard(id) else Color(Palette.INK, .75), 800)
		for k in 3:
			if id >= Wallet.BOON_FROM[k]:
				hud._text(on, Vector2(184 + k * 265, 565), tr_("BOON_%d" % k) % reward if k == Wallet.Boon.DOUBLE else tr_("BOON_%d" % k), 38, Palette.INK, 250))
	var picked := {}
	for k in 3:
		var b := hud._button(panel, Vector2(245, 260), Vector2(62 + k * 265, 265), Hud.BOON[k][1], Hud.BOON[k][0])
		b.ink = Palette.CREAM
		if id < Wallet.BOON_FROM[k]:
			b.icon = JuicyButton.Icon.LOCK
			b.color = Color("d8d3c5")
			b.ink = Color("6b675d")
			b.sub = tr_("LEVEL") % Wallet.BOON_FROM[k]
			b.pressed.connect(b.refuse)
			continue
		var show := func() -> void:
			b.sub = "x%d" % w.boons[k] if w.boons[k] > 0 else str(Wallet.BOON_PRICE[k])
			b.color = Color("ffc02e") if picked.has(k) else Hud.BOON[k][1]
			b.ink = Palette.INK if picked.has(k) else Palette.CREAM
			b.star = picked.has(k)
			b.queue_redraw()
		show.call()
		b.pressed.connect(func() -> void:
			if picked.has(k):
				picked.erase(k)
			elif w.boons[k] > 0:
				picked[k] = true
			elif w.coins >= Wallet.BOON_PRICE[k]:
				hud.buy_boon.emit(k)
				picked[k] = true
			else:
				show_shop()
				return
			show.call())
	var play := hud._button(panel, Vector2(460, 190), Vector2(220, 645), Palette.GOOD, JuicyButton.Icon.NEXT)
	play.ink = Palette.CREAM
	play.pressed.connect(func() -> void: hud.begin.emit(id, picked.keys()))


# --- einde en licenties --------------------------------------------------------------------

## Laatste level gehaald.
func show_more(count: int, then: Callable) -> void:
	var panel := hud._open(Vector2(860, 1010))
	hud._hero(panel, 270, "festival", 430)
	_layer(panel, func(on: Control) -> void:
		hud._text(on, Vector2(430, 560), tr_("MORE_TITLE") % count, 64, Palette.INK, 780)
		var lines := tr_("MORE_ABOUT").split("|")
		for n in lines.size():
			hud._text(on, Vector2(430, 650 + n * 58), lines[n], 42, Color(Palette.INK, .75), 780))
	var b := hud._button(panel, Vector2(380, 180), Vector2(240, 780), Palette.GOOD, JuicyButton.Icon.CHECK)
	b.ink = Palette.CREAM
	b.pressed.connect(then)
	Sound.play("win")


## Wat we gebruiken van anderen; hun licentie vraagt dat je die in de app kunt lezen.
func show_licenses() -> void:
	var panel := hud._open(Vector2(980, 1500))
	hud._text_on(panel, Vector2(490, 95), tr_("LICENSES"), 60, 600)
	hud._button(panel, Vector2(110, 110), Vector2(835, 35), SAND, JuicyButton.Icon.CLOSE).pressed.connect(hud.show_settings)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(60, 180)
	scroll.size = Vector2(860, 1260)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll.add_child(list)
	var parts: Array[String] = ["Godot Engine (godotengine.org)\n\n" + Engine.get_license_text(),
		"Baloo 2 (font)\n\n" + FileAccess.get_file_as_string("res://game/baloo2-OFL.txt")]
	var names := ""
	for c: Dictionary in Engine.get_copyright_info():
		for p: Dictionary in c.parts:
			names += "%s: %s (%s)\n" % [c.name, ", ".join(p.copyright), p.license]
	parts.append(names)
	var all := Engine.get_license_info()
	for key: String in all:
		parts.append(key + "\n\n" + str(all[key]))
	# In stukken: één heel lange tekst is traag om op te maken.
	for part in parts:
		var l := Label.new()
		l.text = part
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.mouse_filter = Control.MOUSE_FILTER_PASS
		l.add_theme_font_override("font", preload("res://game/baloo2.ttf"))
		l.add_theme_font_size_override("font_size", 32)
		l.add_theme_color_override("font_color", Color(Palette.INK, .8))
		list.add_child(l)


# --- levens ------------------------------------------------------------------------------

func show_lives() -> void:
	var w := hud._wallet
	var full := w.lives >= Wallet.LIVES or w.endless(int(Time.get_unix_time_from_system()))
	var panel := hud._open(Vector2(800, 640 if full else 920))
	_close(panel)
	_layer(panel, func(on: Control) -> void:
		var lines := tr_("LIVES_ABOUT").split("|")
		for n in lines.size():
			hud._text(on, Vector2(400, panel.size.y - 105 + n * 48), lines[n], 38, Color(Palette.INK, .7), 720))
	var art := _layer(panel, func(on: Control) -> void:
		var now := int(Time.get_unix_time_from_system())
		JuicyButton.draw_heart(on, Vector2(400, 215), 165)
		hud._text(on, Vector2(400, 200), str(w.lives), 130, Palette.CREAM)
		hud._text(on, Vector2(400, 430), tr_("FULL") if w.lives >= Wallet.LIVES else tr_("NEXT_LIFE") % time_text(w.life_left(now)), 50, Palette.INK, 700))
	art.create_tween().set_loops().tween_callback(art.queue_redraw).set_delay(.5)
	if full:
		return
	var film := hud._button(panel, Vector2(320, 230), Vector2(65, 540), Palette.GOOD, JuicyButton.Icon.NONE, "+1")
	film.ink = Palette.CREAM
	film.sub = "film"
	film.pressed.connect(hud._play_film.bind(-4))
	var can := w.coins >= w.lives_price()
	var pay := hud._button(panel, Vector2(320, 230), Vector2(415, 540), Color("ffc02e") if can else Color("cfcaba"), JuicyButton.Icon.NONE, "+%d" % (Wallet.LIVES - w.lives))
	pay.sub = str(w.lives_price())
	pay.pressed.connect(func() -> void:
		if can:
			hud.fill_lives.emit()
		else:
			show_shop())


## Halverwege stoppen kost een leven: eerst vragen.
func show_quit(then: Callable) -> void:
	var panel := hud._open(Vector2(760, 720))
	_close(panel)
	hud._art(panel, 270, func(on: Control) -> void:
		JuicyButton.draw_heart(on, Vector2(0, -30), 150)
		hud._text(on, Vector2(0, -35), "-1", 105, Palette.CREAM)
		hud._text(on, Vector2(0, 155), tr_("QUIT"), 50, Palette.INK, 660))
	var yes := hud._button(panel, Vector2(280, 170), Vector2(80, 500), Palette.DANGER, JuicyButton.Icon.CHECK)
	yes.ink = Palette.CREAM
	yes.pressed.connect(then)
	var no := hud._button(panel, Vector2(280, 170), Vector2(400, 500), Palette.GOOD, JuicyButton.Icon.NEXT)
	no.ink = Palette.CREAM
	no.pressed.connect(hud.hide_overlay)
