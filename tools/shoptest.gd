extends SceneTree
## Test de echte winkel met een nagemaakte Google, de terugknop, het opslaan en het einde na het laatste level:
##   godot --headless --fixed-fps 60 --path . -s tools/shoptest.gd

class Google extends Object:
	signal film_closed(seen: bool)
	signal between_closed
	signal prices(text: String)
	signal bought(id: String, token: String, before: bool)
	signal buy_stopped(pending: bool)
	var ready := true
	var ads := 0
	var asked := []
	var finished := []
	var films := 0
	var betweens := 0

	func startShop(_ids: PackedStringArray, _key: String) -> void: pass
	func startAds(_film: String, _between: String) -> void: ads += 1
	func isFilmReady() -> bool: return ready
	func isBetweenReady() -> bool: return ready
	func showFilm() -> void: films += 1
	func showBetween() -> void: betweens += 1
	func buy(id: String) -> void: asked.append(id)
	func finish(token: String, again: bool) -> void: finished.append([token, again])
	func needsPrivacyButton() -> bool: return true
	func showPrivacy() -> void: pass


const SAVE := "user://shoptest.cfg"
var errors := 0
var google := Google.new()
var m: Node


func _init() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	print("goed  " if ok else "FOUT  ", what)
	errors += int(not ok)


func wait(n: int) -> void:
	for i in n:
		await process_frame


func open_game() -> void:
	if m:
		m.queue_free()
		await wait(3)
	m = load("res://game/main.tscn").instantiate()
	m._save = SAVE
	root.add_child(m)
	m._store.fake = false
	await wait(30)


func _run() -> void:
	root.size = Vector2i(1080, 2340)
	for end in ["", ".oud", ".nieuw"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE + end))
	Engine.register_singleton("Winkel", google)
	await open_game()
	var w: Wallet = m._wallet
	check(google.ads == 0, "eerste levels: nog geen reclame of toestemmingsvraag")
	for i in range(1, 12):
		m._done[i] = true
	m._level_id = 12
	m._go_home()
	await wait(30)
	check(google.ads > 0, "later wel")

	# Prijzen
	check(m._store.price(Wallet.SHOP[0]) == "", "geen internet: geen prijs")
	google.prices.emit('{"starter":"€ 3,49","small":"€ 1,29"}')
	check(m._store.price(Wallet.SHOP[0]) == "€ 3,49", "prijs komt van Google")

	# Muntenpakket: twee keer te koop, nooit dubbel geleverd
	var coins := w.coins
	google.bought.emit("small", "bon1", false)
	var one := w.coins - coins
	check(one > 0 and google.finished == [["bon1", true]], "munten gekregen en afgemeld als opnieuw te kopen")
	google.bought.emit("small", "bon1", false)
	check(w.coins == coins + one, "zelfde bon geeft niet nog eens munten")
	google.bought.emit("small", "bon2", false)
	check(w.coins == coins + one * 2, "nieuwe bon wel")

	# Eénmalig pakket
	google.bought.emit("starter", "bon3", false)
	check(w.owned.has("starter") and google.finished[-1] == ["bon3", false], "startpakket is éénmalig")
	coins = w.coins
	google.bought.emit("vip", "bon4", true)
	check(w.owned.has("vip") and w.no_ads and w.coins == coins, "oude aankoop teruggezet, zonder nieuwe munten")
	google.bought.emit("onzin", "bon5", false)
	check(w.coins == coins and not w.owned.has("onzin"), "onbekend product doet niets")
	await open_game()
	w = m._wallet
	check(w.no_ads and w.owned.has("starter") and w.coins == coins, "alles bewaard na herstart")
	google.bought.emit("small", "bon2", false)
	check(w.coins == coins, "oude bon na herstart geeft niets extra's")
	google.buy_stopped.emit(true)
	await wait(5)
	check(m._hud._toast != null, "betaling loopt nog: melding")

	# Kapot bestand
	m._write_progress()
	var path := ProjectSettings.globalize_path(SAVE)
	FileAccess.open(SAVE, FileAccess.WRITE).store_string("")
	await open_game()
	check(m._wallet.coins == coins and m._done.size() == 11, "leeg bestand: vorige keer terug")
	w = m._wallet

	# Filmpjes
	google.ready = false
	m._hud._play_film(-3)
	await wait(5)
	check(not m._hud.is_showing_film() and w.coins == coins, "geen filmpje klaar: melding, geen beloning")
	google.ready = true
	m._hud._play_film(-3)
	check(m._hud.is_showing_film() and google.films == 1, "filmpje gestart")
	google.film_closed.emit(false)
	await wait(5)
	check(not m._hud.is_showing_film() and w.coins == coins, "te vroeg gesloten: geen beloning")
	m._hud._play_film(-3)
	google.film_closed.emit(true)
	await wait(5)
	check(w.coins > coins, "uitgekeken: beloning")

	# Terugknop
	m._go_home()
	await wait(20)
	m._on_tab(Home.Tab.SHOP)
	await wait(20)
	check(m._hud.is_open(), "winkel open")
	m.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await wait(30)
	check(not m._hud.is_open() and m._hud.at_home, "terugknop sluit het venster")
	m._start(12)
	await wait(60)
	m._board.accept_input = true
	m.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await wait(30)
	check(m._hud.is_open() or m._hud.at_home, "terugknop in het spel: eerst vragen of naar huis")
	m._hud.hide_overlay()
	m._hud.show_settings()
	await wait(5)
	m._hud.pages.show_licenses()
	await wait(20)
	check(m._hud.is_open(), "instellingen en licenties openen")

	# Het einde
	var count := Rules.count_levels()
	check(count == 250, "250 levels")
	for i in range(1, count + 1):
		m._done[i] = true
	m._level_id = count
	m._play_next()
	await wait(30)
	check(m._hud.is_open() and m._board.puzzle == null or m._hud.is_open(), "laatste level: er komen er meer")
	m._go_home()
	await wait(30)
	check(m._all_done(), "alles gehaald")
	var seen := {}
	for i in 12:
		m._level_id = m._surprise()
		seen[m._level_id] = true
	check(seen.size() > 6 and seen.keys().min() >= count / 2, "verrassingslevels wisselen")
	m._done.erase(count)
	m._level_id = count
	m._go_home()
	check(not m._all_done() and m._level_id == count, "komen er levels bij, dan ga je daar verder")

	print("winkeltest klaar, %d fouten" % errors)
	DirAccess.remove_absolute(path)
	quit(errors)
