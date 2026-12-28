extends SceneTree
## Test hulpjes, munten, extra tijd en vrijspelen via echte aanrakingen op het hele spel.
##   godot --headless --fixed-fps 60 --path . -s tools/helptest.gd
## Met `-- map` erachter bewaart hij ook plaatjes in die map (dan zonder --headless).

var m
var b: Board
var errors := 0
var shots := ""


func _init() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	print("goed  " if ok else "FOUT  ", what)
	errors += int(not ok)


func wait(n: int) -> void:
	for i in n:
		await process_frame


func touch(at: Vector2) -> void:
	for on: bool in [true, false]:
		var e := InputEventScreenTouch.new()
		e.position = root.get_final_transform() * at
		e.pressed = on
		Input.parse_input_event(e)
		await wait(3)


func button(on: Control) -> void:
	await touch(on.get_global_rect().get_center())


func group(i: int) -> void:
	await touch(b.camera.unproject_position(b.puzzle._world(Vector2(b.puzzle.rules.at[i] + b.puzzle.rules.shapes[i][0])) + Vector3(0, .5, 0)))


func shot(name: String) -> void:
	if shots != "":
		# Alleen tekenen voor een plaatje; kan omdat we met --fixed-fps draaien.
		RenderingServer.render_loop_enabled = true
		for i in 3:
			await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s.png" % [shots, name])
		RenderingServer.render_loop_enabled = false


## De knoppen in het open venster, van boven naar beneden.
func in_panel() -> Array:
	return m._hud._panel.get_children().filter(func(c: Node) -> bool: return c is JuicyButton)


func find(on: Node, what: String) -> JuicyButton:
	if on is JuicyButton and on.text == what:
		return on
	for c in on.get_children():
		var hit := find(c, what)
		if hit:
			return hit
	return null


func tab(i: int) -> void:
	var bar: Control = m._hud._home._bar
	await touch(bar.global_position + Vector2((i + .5) * bar.size.x / 5.0, 90))
	await wait(30)


func level(id: int) -> void:
	m._start(id)
	await wait(75)


func _run() -> void:
	TranslationServer.set_locale("nl")
	shots = "".join(OS.get_cmdline_user_args())
	root.size = Vector2i(540, 1080) if shots != "" else Vector2i(1080, 2160)
	m = load("res://game/main.tscn").instantiate()
	m.direct = true
	m._save = "user://helptest.cfg"
	for end in ["", ".oud", ".nieuw"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(m._save + end))
	root.add_child(m)
	b = m._board
	var hud: Hud = m._hud
	var w: Wallet = m._wallet
	await wait(80)
	check(b.puzzle._left < b.puzzle.rules.time and not b.puzzle._started, "klok loopt meteen, zonder aanraken")
	await wait(180)
	check(b.puzzle._started, "na drie tellen telt de poging")
	check(m._level_id == 1 and w.coins == Wallet.START, "begint bij level 1 met %d munten" % w.coins)
	check(not hud._boosts[0].visible, "in level 1 nog geen hulpjes")
	await shot("1_level1")

	m._done = {1: true, 2: true, 3: true}
	await level(4)
	await wait(60)
	await shot("3_level4")

	# Uitleg: het veld wacht, de eerste keer is gratis
	check(m._teach == Wallet.PAUSE and hud._boosts[0].visible and not hud._boosts[1].visible, "alleen de klok wordt uitgelegd")
	await group(0)
	check(b.puzzle._held == -1 and b.puzzle._left == b.puzzle.rules.time, "veld en klok wachten op de uitleg")
	await button(hud._boosts[Wallet.PAUSE])
	check(w.learned[Wallet.PAUSE] and w.stock[Wallet.PAUSE] == Wallet.GIFT and not b.teaching, "eerste keer is gratis")
	var left := b.puzzle._left
	await wait(300)
	check(b.puzzle._left == left, "klok staat stil")
	await shot("4_stil")
	await wait(400)
	check(b.puzzle._left < left and left - b.puzzle._left < 2.5, "klok loopt na 10 seconden weer")

	await level(4)
	check(m._teach == -1 and not hud._boosts[1].visible, "volgende uitleg pas vanaf level 5")
	await level(5)
	await shot("5a_uitleg")
	await button(hud._boosts[Wallet.SURF])
	await wait(20)
	await shot("5b_uitleg")
	await group(0)
	await wait(50)
	check(w.learned[Wallet.SURF] and w.stock[Wallet.SURF] == Wallet.GIFT and not b.arrow.visible, "crowdsurfen uitgelegd, gratis")
	await level(16)
	await shot("5c_uitleg")
	await button(hud._boosts[Wallet.ARTIST])
	await group(0)
	check(w.learned[Wallet.ARTIST] and w.stock[Wallet.ARTIST] == Wallet.GIFT, "artiest uitgelegd, gratis")

	# Eén groep
	await level(16)
	check(m._teach == -1, "alles uitgelegd")
	var locked := range(b.puzzle.rules.at.size()).filter(func(i: int) -> bool: return b.puzzle.rules.locked(i))
	var before := b.puzzle.done
	await button(hud._boosts[Wallet.SURF])
	check(b.puzzle.aiming == Wallet.SURF, "wacht op een keuze")
	await wait(20)
	await shot("5_kiezen")
	await button(hud._boosts[Wallet.SURF])
	check(b.puzzle.aiming == -1 and w.stock[Wallet.SURF] == 1, "nog eens drukken: toch niet, kost niets")
	await button(hud._boosts[Wallet.SURF])
	await group(locked[0])
	await wait(24)
	await shot("6_surfen")
	check(b.puzzle.rules.at[locked[0]] == null and b.puzzle.done > before and w.stock[Wallet.SURF] == 0, "ook een groep op slot gaat weg")
	await wait(60)

	# Hele kleur
	var i: int = range(b.puzzle.rules.at.size()).filter(func(n: int) -> bool: return b.puzzle.rules.at[n] != null)[0]
	var kind := b.puzzle.rules.kinds[i]
	await button(hud._boosts[Wallet.ARTIST])
	await group(i)
	await wait(30)
	await shot("7_kleur")
	check(not range(b.puzzle.rules.at.size()).any(func(n: int) -> bool: return b.puzzle.rules.at[n] != null and b.puzzle.rules.kinds[n] == kind), "de hele kleur is weg")
	check(w.stock[Wallet.ARTIST] == 0, "kost één stuk")

	# Betalen met munten, en als die op zijn een filmpje
	await level(8)
	w.stock.fill(0)
	w.coins = Wallet.PRICE[Wallet.SURF]
	m._refresh()
	await button(hud._boosts[Wallet.SURF])
	await group(0)
	check(w.coins == 0 and b.puzzle.rules.at[0] == null, "betaald met munten")
	await wait(30)
	await button(hud._boosts[Wallet.SURF])
	await wait(40)
	check(hud.is_open(), "munten op: aanbod")
	await shot("8_aanbod")
	check(hud._scrim.get_global_rect().size == root.get_visible_rect().size, "waas achter het venster vult het scherm")
	await group(3)
	check(b.puzzle._held == -1 and b.puzzle.rules.at[3] != null, "niet door het venster heen tikken")
	await button(in_panel()[3])
	await wait(90)
	await shot("9_filmpje")
	check(hud._film.size == root.get_visible_rect().size, "filmpje vult het scherm")
	await wait(130)
	check(w.stock[Wallet.SURF] == 1 and not hud.is_open(), "filmpje geeft er eentje bij")

	# Tijd om
	b.puzzle._started = true
	b.puzzle._left = .2
	await wait(110)
	check(in_panel().size() == 4, "tijd om: munten, filmpje of opnieuw")
	await shot("a_tijd_om")
	await button(in_panel()[0])
	check(hud.is_open() and w.coins == 0, "zonder munten kan je niet kopen")
	await wait(20)
	await button(in_panel()[1])
	await wait(200)
	check(b.accept_input and b.puzzle._left > 28.0, "filmpje geeft 30 seconden")
	b.puzzle._left = .2
	w.coins = Wallet.EXTRA_PRICE + 20
	await wait(110)
	check(in_panel().size() == 3, "tweede keer geen filmpje meer")
	await button(in_panel()[0])
	await wait(20)
	check(b.accept_input and w.coins == 20, "met munten verder")

	# Winnen met alleen hulpjes: iedereen moet op tijd bij het podium zijn
	w.coins = 5000
	while b.puzzle.done < b.puzzle.total:
		await button(hud._boosts[Wallet.ARTIST])
		await group(range(b.puzzle.rules.at.size()).filter(func(n: int) -> bool: return b.puzzle.rules.at[n] != null)[0])
		await wait(40)
	var coins := w.coins
	await wait(300)
	check(w.coins == coins + 10 and m._cards.have.size() == 1, "10 munten en een kaart verdiend")
	check(b.crowd.people.all(func(p: Person) -> bool: return p.pos.z < -17.0), "iedereen is bij het podium")
	await shot("b_gewonnen")
	m._wins = 3
	await button(find(hud._panel, "x2"))
	await wait(240)
	check(w.coins == coins + 20 and m._wins == 0 and hud.is_open(), "filmpje verdubbelt de winst, daarna geen reclame")
	check(find(hud._panel, "x2") == null or not find(hud._panel, "x2").is_visible_in_tree(), "maar één keer")
	await shot("b_verdubbeld")
	await level(8)
	check(m._done.has(8) and Wallet.reward(8, false) == 2 and Wallet.reward(15, true) == 25 and Wallet.reward(20, true) == 50, "moeilijk level geeft meer, nog eens spelen bijna niets")

	# Pijl: dwars trekken doet niets
	await level(21)
	check(hud._tip != "", "uitleg bij het eerste level met pijlen")
	var r := b.puzzle.rules
	var tied: int = range(r.at.size()).filter(func(n: int) -> bool: return r.axes[n] > 0)[0]
	var was: Vector2i = r.at[tied]
	b.puzzle._held = tied
	b.puzzle._spot = Vector2(was)
	b.puzzle._want = Vector2(was) + (Vector2(0, 3) if r.axes[tied] == 1 else Vector2(3, 0))
	await wait(30)
	check(b.puzzle._spot == Vector2(was), "groep met pijl schuift niet dwars")
	b.lift()

	# Dubbele groep: optillen haalt alleen de bovenste weg
	await level(31)
	r = b.puzzle.rules
	var double: int = range(r.at.size()).filter(func(n: int) -> bool: return r.under[n] >= 0)[0]
	var next_kind := r.under[double]
	w.stock[Wallet.SURF] = 1
	await button(hud._boosts[Wallet.SURF])
	await group(double)
	await wait(20)
	await shot("c_dubbel")
	await wait(60)
	check(r.at[double] != null and r.kinds[double] == next_kind and b.puzzle._mats[double].people.size() == r.shapes[double].size(), "de onderste groep staat er")
	check(b.puzzle.done == 1 and hud._tip == "", "telt als één groep, uitleg is weg")

	# Dichte poort
	await level(41)
	r = b.puzzle.rules
	var shut := range(r.gates.size()).filter(func(n: int) -> bool: return r.closed(n))
	check(not shut.is_empty() and b.puzzle._gates[shut[0]]._bar != null, "poort begint dicht")
	w.coins = 1000
	while r.gone() < r.gate_waits.max():
		await button(hud._boosts[Wallet.SURF])
		await group(range(r.at.size()).filter(func(n: int) -> bool: return r.at[n] != null)[0])
		await wait(60)
	check(not r.closed(shut[0]) and b.puzzle._gates[shut[0]]._bar == null, "en gaat open")

	# Om een hoekje: de groep schuift er zelf omheen, en nooit door een ander heen
	await level(1)
	r = b.puzzle.rules
	b.puzzle._held = 1
	b.puzzle._spot = Vector2(r.at[1])
	b.puzzle._want = Vector2(0, 0)
	await wait(40)
	b.puzzle._want = Vector2(2, 3.4)
	await wait(40)
	check(b.puzzle._held < 0 or b.puzzle._spot.distance_to(b.puzzle._want) < .5, "groep komt waar je vinger is")
	b.lift()

	# Poort zuigt pas als je loslaat, en alleen van dichtbij
	await level(1)
	r = b.puzzle.rules
	var step := r.easy_step()
	var g := r.way_out(step[0], step[1], r.grid(step[0]))
	var out := Vector2(Rules.DIRS[r.gates[g][0]])
	b.puzzle._held = step[0]
	b.puzzle._spot = Vector2(step[1]) - out * 2.0
	b.puzzle._want = b.puzzle._spot
	await wait(20)
	check(not b.puzzle._gates[g]._near, "twee vakken weg: poort wacht nog")
	b.puzzle._want = Vector2(step[1]) - out * .8
	await wait(20)
	check(b.puzzle._held == step[0] and b.puzzle._gates[g]._near, "vlakbij en nog vast: poort licht op, groep blijft")
	await shot("d_poort_wacht")
	b.lift()
	await wait(20)
	check(r.at[step[0]] == null and not b.puzzle._gates[g]._near, "losgelaten: de poort zuigt hem naar binnen")

	# Beginscherm
	m._done = {1: true, 2: true, 3: true, 4: true}
	m._level_id = 5
	b.puzzle._started = false
	m._go_home()
	await wait(40)
	check(hud.at_home and b.puzzle == null and not hud._top.visible and b.crowd.people.size() == 34, "beginscherm met publiek")
	check(m._rivals.began > 0, "ranglijst is begonnen")
	await shot("e_begin")
	await tab(Home.Tab.RANKING)
	await shot("f_slot_ranglijst")
	check(hud.is_open() and hud._home.locked(Home.Tab.RANKING) == 6, "ranglijst op slot opent met uitleg")
	hud._home.update(1, 1, 0, 0, 0)
	await tab(Home.Tab.CARDS)
	await shot("f_slot_kaarten")
	check(hud._home.tab == Home.Tab.CARDS and hud._home.locked(Home.Tab.CARDS) == 4, "collectie op slot opent met uitleg")
	m._done[5] = true
	m._refresh()
	await tab(Home.Tab.RANKING)
	check(hud.is_open() and hud._home.tab == Home.Tab.RANKING, "ranglijst opent vanaf level 6")
	await tab(Home.Tab.CARDS)
	check(hud._home.tab == Home.Tab.CARDS, "van blad naar blad")
	await tab(Home.Tab.HOME)
	check(not hud.is_open(), "terug naar huis")
	await tab(Home.Tab.SHOP)
	await shot("g_winkel")
	var had := w.coins
	await button(find(hud._panel, "€ 1,99"))
	await wait(30)
	await shot("h_test")
	check(w.coins == had, "eerst bevestigen")
	await button(in_panel()[1])
	await wait(35)
	check(w.coins == had + 1500 and w.owned.has("starter") and w.endless(m._now()), "startpakket gekregen, met oneindig levens")
	await button(in_panel()[0])
	await wait(30)
	var all := w.coins
	for n in Wallet.FILMS_A_DAY + 1:
		await button(in_panel()[-1])
		await wait(215)
	check(w.coins == all + Wallet.FILM_COINS * Wallet.FILMS_A_DAY, "hooguit %d filmpjes per dag" % Wallet.FILMS_A_DAY)
	w.bought("festival", m._now())
	check(w.no_ads, "geen reclame bij het festivalpakket")
	w.no_ads = false
	await tab(Home.Tab.HOME)

	# Profiel
	await touch(hud._home._face.get_global_rect().get_center())
	await wait(30)
	check(hud.is_open(), "profiel opent")
	var looks: int = m._stats.face
	await button(in_panel()[2])
	check(m._stats.face == looks + 1, "ander gezicht gekozen")
	await button(in_panel()[0])
	await wait(20)

	# Levens
	w.endless_until = 0
	w.lives = Wallet.LIVES
	await level(7)              # nog zonder startvoordelen
	hud.retry.emit()
	await wait(40)
	check(w.lives == Wallet.LIVES and not hud.is_open(), "nog niet begonnen: opnieuw kost niets")
	b.puzzle._started = true
	hud.retry.emit()
	await wait(30)
	check(hud.is_open() and w.lives == Wallet.LIVES, "halverwege: eerst vragen")
	await shot("k_stoppen")
	await button(in_panel()[1])
	await wait(60)
	check(w.lives == Wallet.LIVES - 1 and not hud.is_open(), "stoppen kost een leven")
	w.lives = 1
	b.puzzle._started = true
	b.puzzle._left = .1
	await wait(110)
	hud.retry.emit()
	await wait(70)
	check(w.lives == 0 and hud.at_home and hud.is_open(), "levens op: thuis, met de keuze")
	await shot("l_levens")
	await button(in_panel()[1])
	await wait(230)
	check(w.lives == 1 and not hud.is_open(), "filmpje geeft een leven")
	check(w.lives_price() == 4 * Wallet.LIFE_PRICE, "je betaalt per hartje dat je mist")
	w.life_from = m._now() - Wallet.LIFE_TIME * 2 - 5
	w.refresh_lives(m._now())
	check(w.lives == 3 and w.life_left(m._now()) == Wallet.LIFE_TIME - 5, "levens komen vanzelf terug")

	# Startvoordelen kiezen: los van de hulpjes voor tijdens het spel
	w.stock = [1, 1, 1]
	w.boons = [1, 0, 1]
	w.coins = Wallet.BOON_PRICE[1]
	m._level_id = 12
	m._done.erase(12)
	m._refresh()
	await button(hud._home._play)
	await wait(35)
	await shot("m_kiezen")
	await button(in_panel()[1])
	await button(in_panel()[2])
	await button(in_panel()[3])
	await button(in_panel()[-1])
	await wait(150)
	check(not hud.at_home and w.boons == [0, 0, 0] and w.stock == [1, 1, 1] and w.coins == 0, "drie gekozen, een met munten gekocht, hulpjes blijven")
	check(b.puzzle.done >= Wallet.BOON_GROUPS and absf(b.puzzle._left + b.puzzle._ran - b.puzzle.rules.time - Wallet.BOON_TIME) < .01, "meteen voorsprong")
	check(b.accept_input and m._double, "en je kunt spelen, voor dubbele munten")
	var worth: int = m._reward(12) * 2
	var cash := w.coins
	while b.puzzle.done < b.puzzle.total:
		b.puzzle.head_start()
		await wait(30)
	await wait(300)
	check(m._won == worth and w.coins - cash in [worth, worth + Cards.DOUBLE], "winst telt dubbel")
	await level(12)
	check(not m._double, "maar een keer")

	b.puzzle._left = .1
	await wait(110)
	hud.retry.emit()
	await wait(40)
	check(hud.is_open() and not hud.at_home and in_panel().size() == 5, "verloren: opnieuw begint met kiezen")
	await button(in_panel()[0])
	await wait(60)
	check(hud.at_home, "kiezen sluiten na verlies: naar huis")
	await level(12)

	# Kaarten
	var cards := Cards.new()
	for n in 400:
		cards.draw()
	check(cards.have.size() == Cards.total() and cards.full_sets() == 4, "alle kaarten zijn te krijgen")

	# Festival uitbouwen
	b.puzzle._started = false
	w.coins = 350
	m._go_home()
	await wait(40)
	check(hud._home._can_build, "je kunt iets bouwen")
	await shot("n_thuis")
	await tab(Home.Tab.FESTIVAL)
	await wait(35)
	await shot("n_bouwen")
	await button(in_panel()[3])
	check(w.coins == 350 and hud.is_open(), "te duur: gebeurt niets")
	await wait(20)
	await button(in_panel()[0])
	await wait(120)
	check(w.coins == 250 and b.festival.built.has(0) and b.festival._nodes.has(0) and not hud.is_open(), "lampjes gekocht en ze hangen er")
	hud.build.emit(0)
	check(w.coins == 250, "niet twee keer betalen")
	for which in range(1, Festival.ITEMS.size()):
		b.festival.build(which)
	m._refresh()
	check(not hud._home._can_build, "alles gebouwd: bolletje weg")
	await wait(200)
	m._done.erase(9)
	await level(9)
	check(not b.festival.visible, "tijdens het spelen niet getekend")
	had = w.coins
	while b.puzzle.done < b.puzzle.total:
		b.puzzle.head_start()
		await wait(30)
	await wait(300)
	check(w.coins >= had + 10 + Festival.PER_WIN * Festival.ITEMS.size(), "attracties leveren munten op")

	# Cadeau per tien levels, en prijs als de ranglijst om is
	for n in range(1, 11):
		m._done[n] = true
	had = w.coins
	w.stock.fill(0)
	m._go_home()
	await wait(40)
	check(w.coins == had + Wallet.GIFT_COINS and w.gifts == 1 and w.stock[0] == 1 and w.stock[1] == 0, "cadeau na tien levels")
	hud.hide_overlay()
	await wait(20)
	m._rivals.began -= Rivals.ROUND
	m._rivals.points = 99999
	had = w.coins
	m._go_home()
	await wait(40)
	check(w.coins == had + Rivals.PRIZES[0] and m._rivals.points == 0, "nummer 1 krijgt munten, daarna begint een nieuwe")
	hud.hide_overlay()
	await wait(20)
	var t: Rivals = m._rivals
	var fine := true
	for who in Rivals.NAMES.size():
		var last := 0
		for h in 73:
			var now := t.rival(who, t.began + h * 3600)
			fine = fine and now >= last
			last = now
	check(fine, "punten van rivalen lopen alleen op")

	# Spelen en weer naar huis
	await button(hud._home._play)
	await wait(30)
	await button(in_panel()[-1])
	await wait(40)
	check(not hud.at_home and b.puzzle != null and hud._top.visible, "speelknop start het level")
	# Reclame tussen levels, behalve als je die hebt weggekocht
	m._level_id = 12
	m._wins = 3
	m._last_ad = -9999999
	m._on_next()
	check(hud._film != null, "reclame na drie levels")
	await wait(230)
	check(m._level_id == 12 and hud.is_open(), "daarna kiezen voor het volgende level")
	hud.begin.emit(13, [])
	await wait(40)
	check(m._level_id == 13 and not hud.is_open(), "en dan begint het")
	w.no_ads = true
	m._wins = 3
	m._last_ad = -9999999
	m._on_next()
	check(hud._film == null, "zonder reclame als je die weg hebt")
	await wait(40)

	# Bewaren
	m._write_progress()
	var again: Variant = load("res://game/main.gd").new()
	again._save = m._save
	again._count = m._count
	again._read_progress()
	check(again._wallet.coins == w.coins and again._done.has(8) and again._cards.have.size() == m._cards.have.size() and again._stats == m._stats and again._board.festival.built.size() == Festival.ITEMS.size(), "munten en levels blijven bewaard")
	again.free()
	for end in ["", ".oud", ".nieuw"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(m._save + end))
	print("hulpjestest klaar, %d fouten" % errors)
	quit(1 if errors else 0)
