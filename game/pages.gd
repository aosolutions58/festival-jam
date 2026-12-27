class_name Pages
extends RefCounted
## Alles wat je vanaf het beginscherm opent: winkel, ranglijst, collectie, profiel, hulpjes kiezen, levens.

const SAND := Color("f3dfbd")
const ROW := Color("f7e8cd")
const GREY := Color("a9b8ae")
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
		hud._button(panel, Vector2(110, 110), Vector2(panel.size.x - 145, 35), SAND, JuicyButton.Icon.CLOSE).pressed.connect(hud.hide_overlay)


## Nog op slot: je ziet de bladzijde wel, met wat het is en vanaf welk level.
func _lock(panel: Control, which: Home.Tab, about: String) -> void:
	var from := hud._home.locked(which)
	if from == 0:
		return
	_layer(panel, func(on: Control) -> void:
		var top := 165.0 if which == Home.Tab.RANKING else 105.0
		hud._box(on, Rect2(20, top, panel.size.x - 40, panel.size.y - top - 20), Color(Palette.CREAM, .78), 46)
		var mid := Vector2(panel.size.x / 2, panel.size.y / 2 + 40)
		hud._box(on, Rect2(mid - Vector2(400, 290), Vector2(800, 580)), Home.BLUE, 60)
		on.draw_arc(mid + Vector2(0, -190), 40, PI, TAU, 24, Palette.CREAM, 20, true)
		hud._box(on, Rect2(mid + Vector2(-65, -190), Vector2(130, 105)), Color("ffc21c"), 26)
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
	var bundles := Wallet.SHOP.filter(func(i: Dictionary) -> bool: return i.help > 0 and not (i.id == "starter" and w.starter_bought))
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
		var n: int = {"small": 1, "medium": 3, "large": 5}[item.id]
		var box := Rect2(x, y, 294, 270)
		_layer(panel, func(on: Control) -> void:
			hud._box(on, box, ROW, 46)
			for i in n:
				JuicyButton.draw_coin(on, box.position + Vector2(147 + (i - (n - 1) / 2.0) * 34, 58 - (i % 2) * 14), 40)
			hud._text(on, box.position + Vector2(147, 124), str(item.coins), 54, Palette.INK))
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
			hud._text(on, Vector2(142, y + 80), tr_("NO_ADS"), 40, Palette.INK, 170))
	if not w.no_ads:
		_price(panel, Vector2(242, y + 29), Wallet.SHOP[-1])
	var film := hud._button(panel, Vector2(200, 100), Vector2(735, y + 30), Palette.GOOD if hud.films_left > 0 else GREY, JuicyButton.Icon.FILM)
	film.ink = Palette.CREAM
	film.pressed.connect(func() -> void:
		if hud.films_left > 0:
			hud._play_film(-3)
		else:
			film.refuse())


func _price(on: Control, at: Vector2, item: Dictionary) -> void:
	var b := hud._button(on, Vector2(230, 96), at, Palette.GOOD, JuicyButton.Icon.NONE, item.price)
	b.ink = Palette.CREAM
	b.pressed.connect(func() -> void: confirm_test(item))


func _bundle(panel: Control, y: float, item: Dictionary) -> void:
	var c: Color = {"starter": Color("f08a1c"), "friends": Color("1f9fd8"), "festival": Color("e8527f"), "vip": Color("6a3fc4")}[item.id]
	var row := _layer(panel, func(on: Control) -> void:
		hud._box(on, Rect2(0, 8, 920, 206), c.darkened(.28), 50)
		hud._box(on, Rect2(0, 0, 920, 206), c, 50)
		on.draw_string(hud._font, Vector2(38, 62), tr_("PACK_" + item.id.to_upper()), HORIZONTAL_ALIGNMENT_LEFT, 560, 48, Palette.CREAM)
		JuicyButton.draw_coin(on, Vector2(66, 110), 30)
		on.draw_string(hud._font, Vector2(108, 128), str(item.coins), HORIZONTAL_ALIGNMENT_LEFT, -1, 54, Palette.CREAM)
		JuicyButton.draw_heart(on, Vector2(330, 110), 30)
		on.draw_string(hud._font, Vector2(372, 126), "∞ " + tr_("HOURS") % item.hours if hud._font.has_char(0x221e) else tr_("HOURS") % item.hours, HORIZONTAL_ALIGNMENT_LEFT, -1, 44, Palette.CREAM)
		for k in 3:
			on.draw_string(hud._font, Vector2(108 + k * 150, 186), "x%d" % item.help, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Palette.CREAM)
		if item.no_ads:
			hud._text(on, Vector2(745, 170), tr_("NO_ADS"), 36, Palette.CREAM, 300))
	row.position = Vector2(40, y)
	for k in 3:
		_mini(row, Vector2(36 + k * 150, 142), Hud.BOOST[k][0], Color(c.darkened(.4)), 58)
	var b := hud._button(row, Vector2(260, 116), Vector2(620, 26 if item.no_ads else 44), Palette.GOOD, JuicyButton.Icon.NONE, item.price)
	b.ink = Palette.CREAM
	b.pressed.connect(func() -> void: confirm_test(item))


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
			hud._box(on, Rect2(45, y, 890, 120), Color("ffc21c") if row[3] else ROW, 44)
			if i < 3:
				on.draw_circle(Vector2(115, y + 60), 42, [Color("ffb800"), Color("b9c3d6"), Color("d9935a")][i], true, -1, true)
				on.draw_arc(Vector2(115, y + 60), 42, 0, TAU, 40, Palette.CREAM, 5, true)
			hud._text(on, Vector2(115, y + 60), str(i + 1), 52, Palette.CREAM if i < 3 else Palette.INK)
			face(on, Vector2(230, y + 56), row[2])
			var name: String = tr_("YOU") if row[3] else row[0]
			on.draw_string(hud._font, Vector2(300, y + 78), name, HORIZONTAL_ALIGNMENT_LEFT, 330, 54, Palette.INK)
			var prize := Rivals.prize(i + 1)
			if prize > 0:
				hud._draw_coins(on, Vector2(610, y + 60), str(prize), 40)
			var w := hud._font.get_string_size(str(row[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 54).x
			on.draw_string(hud._font, Vector2(895 - w, y + 78), str(row[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 54, Palette.INK)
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
			on.draw_string(hud._font, Vector2(62, y + 60), tr_("SET_%d" % s), HORIZONTAL_ALIGNMENT_LEFT, 500, 46, Palette.INK)
			if cards.in_set(s) == Cards.PER_SET:
				hud._star(on, Vector2(905, y + 42), 28, Color("ffc21c"))
			else:
				hud._draw_coins(on, Vector2(860, y + 44), "+%d" % Cards.SET_COINS, 42)
			for n in Cards.PER_SET:
				var id := s * Cards.PER_SET + n
				card(on, Vector2(124 + n * 150.5, y + 184), id, cards.have.has(id), 1.0))
	_lock(panel, Home.Tab.CARDS, "CARDS_ABOUT")


## Kaart van 138 x 196.
func card(on: CanvasItem, at: Vector2, id: int, known: bool, s: float) -> void:
	var size := Vector2(138, 196) * s
	hud._box(on, Rect2(at - size / 2 + Vector2(0, 6 * s), size), Color(Palette.INK, .3), 24 * s)
	hud._box(on, Rect2(at - size / 2, size), Palette.CREAM, 24 * s)
	var c: Color = Cards.SETS[id / Cards.PER_SET][1]
	hud._box(on, Rect2(at - size / 2, size).grow(-8 * s), c if known else Color("d9cbb2"), 18 * s)
	if known:
		on.draw_circle(at + Vector2(0, -8) * s, 54 * s, c.lightened(.3), true, -1, true)
		face(on, at + Vector2(0, -8) * s, id * 11 + 2, 1.02 * s, id / Cards.PER_SET)
		for n in id % Cards.PER_SET / 2 + 1:
			hud._star(on, at + Vector2((n - id % Cards.PER_SET / 2 * .5) * 32, 68) * s, 11 * s, Color("ffc21c"))
	else:
		hud._text(on, at, "?", int(80 * s), Color("a8977f"))


## Hoofd met muts, zoals de mensen in het spel. extra: 0 koptelefoon, 1 zonnebril, 2 hanenkam, 3 kroon.
func face(on: CanvasItem, at: Vector2, i: int, s := 1.0, extra := -1) -> void:
	on.draw_circle(at + Vector2(0, 4) * s, 42 * s, Palette.HAIR[i * 3 % Palette.HAIR.size()], true, -1, true)
	on.draw_circle(at + Vector2(0, 10) * s, 35 * s, Palette.SKIN[(i * 7 + 3) % Palette.SKIN.size()], true, -1, true)
	var c := Palette.KINDS[i % 6]
	if extra == 2:
		for n in 5:
			var a := PI * (1.24 + .13 * n)
			var foot := at + Vector2(0, 4) * s + Vector2.from_angle(a) * 32 * s
			on.draw_colored_polygon(PackedVector2Array([foot + Vector2.from_angle(a + PI / 2) * 12 * s, foot + Vector2.from_angle(a) * 32 * s, foot - Vector2.from_angle(a + PI / 2) * 12 * s]), c)
	elif extra == 3:
		var crown := PackedVector2Array()
		for p: Vector2 in [Vector2(-36, -12), Vector2(-40, -48), Vector2(-19, -30), Vector2(0, -56), Vector2(19, -30), Vector2(40, -48), Vector2(36, -12)]:
			crown.append(at + p * s)
		on.draw_colored_polygon(crown, Color("ffc21c"))
		on.draw_circle(at + Vector2(0, -24) * s, 7 * s, c, true, -1, true)
	else:
		var cap := PackedVector2Array()
		for n in 17:
			cap.append(at + (Vector2(0, -6) + Vector2.from_angle(PI + PI * n / 16.0) * 43) * s)
		on.draw_colored_polygon(cap, c)
		on.draw_line(at + Vector2(-42, -6) * s, at + Vector2(42, -6) * s, Palette.CREAM, 12 * s, true)
	if extra == 1:
		for x: float in [-1.0, 1.0]:
			on.draw_circle(at + Vector2(16 * x, 12) * s, 14 * s, Palette.INK, true, -1, true)
			on.draw_line(at + Vector2(16 * x - 6, 8) * s, at + Vector2(16 * x - 1, 4) * s, Color(1, 1, 1, .7), 4 * s, true)
		on.draw_line(at + Vector2(-34, 8) * s, at + Vector2(34, 8) * s, Palette.INK, 5 * s, true)
	else:
		for x: float in [-13.0, 13.0]:
			on.draw_circle(at + Vector2(x, 13) * s, 5 * s, Palette.INK, true, -1, true)
	on.draw_arc(at + Vector2(0, 22) * s, 11 * s, .3, PI - .3, 12, Palette.INK, 4 * s, true)
	if extra == 0:
		on.draw_arc(at, 46 * s, PI * 1.05, PI * 1.95, 24, Palette.INK, 9 * s, true)
		for x: float in [-1.0, 1.0]:
			hud._box(on, Rect2(at + Vector2(44 * x - 11, -8) * s, Vector2(22, 40) * s), Palette.INK, 10 * s)


# --- je festival -------------------------------------------------------------------------

func show_build(festival: Festival) -> void:
	var panel := hud._open(Vector2(1000, 1500), .5, .55, Home.Tab.FESTIVAL)
	_close(panel)
	_layer(panel, func(on: Control) -> void:
		hud._text(on, Vector2(500, 68), "%s  %d/%d" % [tr_("FESTIVAL"), festival.built.size(), Festival.ITEMS.size()], 62, Palette.INK, 720)
		hud._text(on, Vector2(500, 138), tr_("FESTIVAL_GAIN") % Festival.PER_WIN, 38, Color(Palette.INK, .65), 760)
		for i in Festival.ITEMS.size():
			var at := Vector2(40 + i % 2 * 470, 200 + i / 2 * 318)
			var have := festival.built.has(i)
			hud._box(on, Rect2(at, Vector2(450, 300)), Color("d3efd6") if have else ROW, 50)
			hud._text(on, at + Vector2(325, 70), tr_("FEST_%d" % i), 40, Palette.INK, 215)
			on.draw_texture_rect(Festival.icon(i), Rect2(at + Vector2(12, 45), Vector2(210, 210)), false))
	for i in Festival.ITEMS.size():
		var at := Vector2(40 + i % 2 * 470, 200 + i / 2 * 318)
		var price: int = Festival.ITEMS[i].price
		var have := festival.built.has(i)
		var can: bool = hud._wallet.coins >= price
		var b := hud._button(panel, Vector2(190, 130), at + Vector2(230, 130), Palette.GOOD if have or can else Color("e2cfb0"), JuicyButton.Icon.CHECK if have else JuicyButton.Icon.NONE)
		b.ink = Palette.CREAM if have or can else Palette.INK
		if have:
			b.mouse_filter = Control.MOUSE_FILTER_IGNORE
			continue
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
		hud._box(on, Rect2(320, 70, 260, 260), Home.BLUE, 70)
		hud._box(on, Rect2(338, 88, 224, 224), Color("ffd9ec"), 58)
		face(on, Vector2(450, 196), who[0], 2.2)
		hud._box(on, Rect2(330, 300, 240, 78), Color("ffc21c"), 39)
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
			on.draw_string(hud._font, Vector2(85, y + 75), tr_(rows[i][0]), HORIZONTAL_ALIGNMENT_LEFT, 610, 46, Palette.INK)
			var w := hud._font.get_string_size(rows[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 58).x
			on.draw_string(hud._font, Vector2(815 - w, y + 79), rows[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 58, Color("6a3fc4")))


# --- voor je begint ----------------------------------------------------------------------

## Welke hulpjes doen meteen mee? Op? Dan koop je er hier een met munten.
func show_ready(id: int) -> void:
	var w := hud._wallet
	var panel := hud._open(Vector2(900, 840))
	_close(panel)
	_layer(panel, func(on: Control) -> void:
		hud._text(on, Vector2(450, 95), tr_("LEVEL") % id, 84, Palette.INK, 560)
		hud._text(on, Vector2(450, 200), tr_("HARD") % Wallet.reward(id, true) if Wallet.hard(id) else tr_("READY"), 46, Color("d92f5f") if Wallet.hard(id) else Color(Palette.INK, .75), 800))
	var picked := {}
	for k in 3:
		var b := hud._button(panel, Vector2(245, 260), Vector2(62 + k * 265, 265), Hud.BOOST[k][1], Hud.BOOST[k][0])
		b.ink = Palette.CREAM
		if not w.learned[k]:
			b.icon = JuicyButton.Icon.LOCK
			b.color = Color("e6d6bb")
			b.ink = Color("a8977f")
			b.sub = tr_("LEVEL") % Wallet.FROM_LEVEL[k]
			b.pressed.connect(b.refuse)
			continue
		var show := func() -> void:
			b.sub = "x%d" % w.stock[k] if w.stock[k] > 0 else str(Wallet.PRICE[k])
			b.color = Color("ffc21c") if picked.has(k) else Hud.BOOST[k][1]
			b.ink = Palette.INK if picked.has(k) else Palette.CREAM
			b.star = picked.has(k)
			b.queue_redraw()
		show.call()
		b.pressed.connect(func() -> void:
			if picked.has(k):
				picked.erase(k)
			elif w.stock[k] > 0:
				picked[k] = true
			elif w.coins >= Wallet.PRICE[k]:
				hud.buy_help.emit(k)
				picked[k] = true
			else:
				show_shop()
				return
			show.call())
	var play := hud._button(panel, Vector2(460, 190), Vector2(220, 590), Palette.GOOD, JuicyButton.Icon.NEXT)
	play.ink = Palette.CREAM
	play.pressed.connect(func() -> void: hud.begin.emit(id, picked.keys()))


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
		JuicyButton.draw_heart(on, Vector2(400, 220), 135)
		hud._text(on, Vector2(400, 215), str(w.lives), 130, Palette.CREAM)
		hud._text(on, Vector2(400, 430), tr_("FULL") if w.lives >= Wallet.LIVES else tr_("NEXT_LIFE") % time_text(w.life_left(now)), 50, Palette.INK, 700))
	art.create_tween().set_loops().tween_callback(art.queue_redraw).set_delay(.5)
	if full:
		return
	var film := hud._button(panel, Vector2(320, 230), Vector2(65, 540), Palette.GOOD, JuicyButton.Icon.NONE, "+1")
	film.ink = Palette.CREAM
	film.sub = "film"
	film.pressed.connect(hud._play_film.bind(-4))
	var can := w.coins >= w.lives_price()
	var pay := hud._button(panel, Vector2(320, 230), Vector2(415, 540), Color("ffc21c") if can else Color("e2cfb0"), JuicyButton.Icon.NONE, "+%d" % (Wallet.LIVES - w.lives))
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
		JuicyButton.draw_heart(on, Vector2(0, -30), 115)
		hud._text(on, Vector2(0, -35), "-1", 105, Palette.CREAM)
		hud._text(on, Vector2(0, 155), tr_("QUIT"), 50, Palette.INK, 660))
	var yes := hud._button(panel, Vector2(280, 170), Vector2(80, 500), Palette.DANGER, JuicyButton.Icon.CHECK)
	yes.ink = Palette.CREAM
	yes.pressed.connect(then)
	var no := hud._button(panel, Vector2(280, 170), Vector2(400, 500), Palette.GOOD, JuicyButton.Icon.NEXT)
	no.ink = Palette.CREAM
	no.pressed.connect(hud.hide_overlay)
