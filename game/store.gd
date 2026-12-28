class_name Store
extends Node
## Reclame en aankopen. Op Android via Google (android_plugin/); in de webversie en tijdens het bouwen
## doen we alsof, met TEST in beeld. Is er niets beschikbaar, dan zegt `film_ready` eerlijk nee.

signal film_closed(seen: bool)
signal between_closed
signal prices_known
signal bought(id: String, token: String, before: bool)   # before = al eerder afgehandeld: alleen terugzetten
signal buy_stopped(pending: bool)

const ADS_AFTER := 3                     # pas na dit level toestemming vragen en reclame ophalen
var fake := true                         # testversie: nepfilmpjes en nepaankopen
var prices := {}
var _google: Object


func _ready() -> void:
	fake = not OS.has_feature("android")
	if not Engine.has_singleton("Winkel"):
		return
	_google = Engine.get_singleton("Winkel")
	_google.connect("film_closed", func(seen: bool) -> void: film_closed.emit(seen))
	_google.connect("between_closed", func() -> void: between_closed.emit())
	_google.connect("bought", func(id: String, token: String, before: bool) -> void: bought.emit(id, token, before))
	_google.connect("buy_stopped", func(pending: bool) -> void: buy_stopped.emit(pending))
	_google.connect("prices", func(text: String) -> void:
		var found: Variant = JSON.parse_string(text)
		if found is Dictionary:
			prices = found
			prices_known.emit())


func start_shop() -> void:
	if _google:
		var ids := PackedStringArray(Wallet.SHOP.map(func(i: Dictionary) -> String: return i.id))
		_google.startShop(ids, str(ProjectSettings.get_setting("winkel/play_key", "")))


func start_ads() -> void:
	if _google:
		_google.startAds(str(ProjectSettings.get_setting("winkel/admob_film")), str(ProjectSettings.get_setting("winkel/admob_between")))


## Kun je nu een filmpje kijken?
func film_ready() -> bool:
	return fake or (_google != null and _google.isFilmReady())


func between_ready() -> bool:
	return fake or (_google != null and _google.isBetweenReady())


func show_film() -> void:
	_google.showFilm()


func show_between() -> void:
	_google.showBetween()


## Prijs zoals Google hem geeft, in de munt van de speler. Leeg = nu niet te koop.
func price(item: Dictionary) -> String:
	return item.price if fake else str(prices.get(item.id, ""))


func buy(id: String) -> void:
	if _google:
		_google.buy(id)
	else:
		buy_stopped.emit(false)


func finish(token: String, again: bool) -> void:
	if _google:
		_google.finish(token, again)


func has_privacy() -> bool:
	return _google != null and _google.needsPrivacyButton()


func show_privacy() -> void:
	if _google:
		_google.showPrivacy()
