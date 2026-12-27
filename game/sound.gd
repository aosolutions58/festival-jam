class_name Sound
extends Node
## Muziek, geluidjes en trillen. Overal te gebruiken: Sound.play("pick").

const EFFECTS := ["pick", "drop", "slide", "go", "steps", "pop", "button", "locked", "unlock", "tick", "win", "lose"]
const LOUD := {"slide": -13.0, "steps": -15.0, "pop": -13.0, "drop": -5.0, "pick": -7.0, "go": -7.0, "tick": -8.0, "button": -7.0, "win": -4.0}
const SILENT := -60.0

static var it: Sound

var music_on := true
var effects_on := true
var buzz_on := true

var _tik := false
var _streams := {}
var _voices: Array[AudioStreamPlayer] = []
var _next := 0
var _music := AudioStreamPlayer.new()
var _party := AudioStreamPlayer.new()
var _party_level := 0.0
var _party_want := 0.0


func _ready() -> void:
	it = self
	_tik = OS.has_feature("web") and bool(JavaScriptBridge.eval("!!window.tik"))
	for n: String in EFFECTS:
		_streams[n] = load("res://game/sound/%s.wav" % n)
	for i in 10:
		var v := AudioStreamPlayer.new()
		add_child(v)
		_voices.append(v)
	# Twee lagen die tegelijk lopen; de feestlaag staat zacht tot het podium in beeld komt.
	for p: Array in [[_music, "music"], [_party, "party"]]:
		var s: AudioStreamOggVorbis = load("res://game/sound/%s.ogg" % p[1])
		s.loop = true
		p[0].stream = s
		p[0].volume_db = SILENT
		add_child(p[0])
	_music.play()
	_party.play()
	_mix()


static func play(what: String, pitch := 1.0) -> void:
	if it == null or not it.effects_on:
		return
	var v := it._voices[it._next]
	it._next = (it._next + 1) % it._voices.size()
	v.stream = it._streams[what]
	v.volume_db = LOUD.get(what, -6.0)
	v.pitch_scale = pitch
	v.play()


## Trillen in milliseconden. Safari op de iPhone kent dat niet; daar proberen we het tikje
## van een schakelaar (web/shell.src.html, `tik`).
static func buzz(ms: int) -> void:
	if it == null or not it.buzz_on:
		return
	if it._tik:
		JavaScriptBridge.eval("tik()")
	else:
		Input.vibrate_handheld(ms)


static func can_buzz() -> bool:
	if OS.has_feature("web"):
		return it._tik or bool(JavaScriptBridge.eval("'vibrate' in navigator && navigator.maxTouchPoints > 0"))
	return OS.has_feature("mobile")


static func party(on: bool) -> void:
	if it:
		it._party_want = 1.0 if on else 0.0


func set_music(on: bool) -> void:
	music_on = on
	_mix()


func _mix() -> void:
	_music.volume_db = lerpf(-4.0, -8.0, _party_level) if music_on else SILENT
	_party.volume_db = linear_to_db(maxf(_party_level * .7, .001)) if music_on else SILENT


func _process(delta: float) -> void:
	if _party_level != _party_want:
		_party_level = move_toward(_party_level, _party_want, minf(delta, .05) * (1.6 if _party_want > 0.0 else .9))
		_mix()


func _notification(what: int) -> void:
	# Ander tabblad of andere app: stil.
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		AudioServer.set_bus_mute(0, true)
	elif what in [NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED]:
		AudioServer.set_bus_mute(0, false)
