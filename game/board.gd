class_name Board
extends Node3D
## Alles rond de puzzel: camera, omgeving, mensen, en het podium na de winst.

signal finished(won: bool)
signal helped(kind: int)                 # een hulpje is echt gebruikt
signal progress(done: int, total: int)

const SHOW_Z := -35.0                    # gelijk aan art/build_art.py
const FIELD := Vector2(11.7, 14.4)       # speelveld met poorten en ruimte eromheen
# Elke twintig levels een andere plek: wei, strand, herfst, sneeuw, nacht.
const PLACES: Array[Color] = [Color(0.302, 0.537, 0.400), Color(0.80, 0.68, 0.47), Color(0.70, 0.50, 0.27), Color(0.76, 0.83, 0.90), Color(0.17, 0.25, 0.37)]
const PITCH := 68.0                      # spelen: bijna recht van boven
const SHOW_PITCH := 52.0                 # feest
const HOME_PITCH := 30.0                 # beginscherm: laag, voor het podium

var crowd := Crowd.new()
var camera := Camera3D.new()
var confetti := Confetti.new()
var puzzle: Puzzle
var now := 0.0
var accept_input := false
var paused := false
var teaching := false                    # uitleg van een hulpje: het veld en de klok wachten
var _busy_until := 0.0
var _ground := ShaderMaterial.new()
var arrow := MeshInstance3D.new()        # uitleg zonder tekst, tot de eerste tik

var festival := Festival.new()
var _stage := ShowStage.new()
var _timeline: Array = []
# Drie standen van de camera: hoek, plaats, breedte van het beeld.
var _play_cam := Vector3(PITCH, 0, 10)
var _show_cam := Vector3(SHOW_PITCH, 0, 12.5)
var _home_cam := Vector3(HOME_PITCH, 0, 12.5)
var _aspect := .5
var _swing: Tween
var _showing := false
var _home := false                       # beginscherm: publiek danst bij het podium
var _big := false                        # groot feest na dit level
var _warm := 8


func _ready() -> void:
	camera.fov = 14.0
	camera.near = 20.0
	camera.far = 160.0
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	add_child(camera)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(120, 120)
	ground.mesh = plane
	ground.position.z = -14.0
	var gm := _ground
	gm.shader = preload("res://game/ground.gdshader")
	gm.set_shader_parameter("picture", preload("res://game/art/ground.png"))
	gm.set_shader_parameter("area", Vector2(14, 54))
	ground.material_override = gm
	add_child(ground)
	var decor := MeshInstance3D.new()
	decor.mesh = Art.mesh("decor")
	decor.material_override = Art.toy()
	(decor.material_override as ShaderMaterial).set_shader_parameter("glow", .8)
	add_child(decor)
	add_child(_stage)
	festival.board = self
	festival.hide()
	add_child(festival)
	add_child(confetti)
	add_child(crowd)
	arrow.mesh = MeshKit.arrow()
	arrow.material_override = Art.toy()
	add_child(arrow)
	get_viewport().size_changed.connect(_fit_camera)
	_fit_camera()
	# Onder het laadscherm alles één keer tekenen, zodat later niets hapert.
	_stage.position = Vector3(0, 0, -5)
	_stage.set_energy(1.0)
	_stage._energy = 1.0
	confetti.burst(Vector3(0, 1, 0))


func load_level(id: int) -> void:
	if puzzle:
		puzzle.queue_free()
	_timeline.clear()
	crowd.people.clear()
	_showing = false
	_home = false
	_show_festival(false)
	teaching = false
	_big = id % 5 == 0
	set_place(id)
	Sound.party(false)
	arrow.hide()
	if _warm <= 0:
		_stage.hide()
	if _swing:
		_swing.kill()
	_look_from(_play_cam)
	crowd.min_z = _top_z() - 1.0
	puzzle = Puzzle.new()
	puzzle.board = self
	add_child(puzzle)
	puzzle.start(Rules.read(id), id <= 2)
	accept_input = true
	stay_busy(2.0)
	report()


## Beginscherm. Hoe meer levels gehaald, hoe voller het voor het podium staat.
func show_home(visitors: int) -> void:
	if puzzle:
		puzzle.queue_free()
		puzzle = null
	_timeline.clear()
	crowd.people.clear()
	accept_input = false
	teaching = false
	_showing = false
	_home = true
	arrow.hide()
	for i in visitors:
		var p := add_person((i * 5 + i / 6) % Palette.KINDS.size(), _dance_spot(i), 1.05)
		p.cheer = 1.0
		p.want_cheer = 1.0
	_stage.position = Vector3(0, 0, SHOW_Z)
	_stage.show()
	_stage.set_energy(1.0)
	_show_festival(true)
	_warm = 0
	Sound.party(true)
	_fit_camera()
	stay_busy(20.0)


func set_place(level: int) -> void:
	var place := PLACES[(level - 1) / 20 % PLACES.size()]
	_ground.set_shader_parameter("grass", place)
	RenderingServer.set_default_clear_color(place)


func _show_festival(on: bool) -> void:
	festival.visible = on
	festival.lively = on
	if on:
		festival.show_all()


func _dance_spot(i: int) -> Vector3:
	return Vector3((i % 8 - 3.5) * 1.12 + (.4 if i / 8 % 2 else -.1), Art.GROUND_Y, SHOW_Z + 3.6 + i / 8 * 1.35)


## Niets te zien dan ademende mensen? Dan mag het tekenen rustiger.
func is_calm() -> bool:
	return now > _busy_until


func stay_busy(time: float) -> void:
	_busy_until = maxf(_busy_until, now + time)


func report() -> void:
	progress.emit(puzzle.done, puzzle.total)


# --- camera ------------------------------------------------------------------------------

func _fit_camera() -> void:
	var screen := get_viewport().get_visible_rect().size
	_aspect = screen.x / screen.y
	# Spelen: zo groot als kan tussen de balk bovenin en de hulpjes onderin.
	const BAR := 185.0
	const LOW := 250.0
	var tall := FIELD.y * sin(deg_to_rad(PITCH))
	var width := maxf(FIELD.x, tall / (screen.y - BAR - LOW) * screen.x)
	var free := (screen.y - BAR - LOW) / screen.x * width - tall
	_play_cam = Vector3(PITCH, _place(width, PITCH, BAR / screen.x * width + free * .5, Vector3(0, 0, -FIELD.y / 2)), width)
	width = maxf(14.0, 22.0 * _aspect)
	_show_cam = Vector3(SHOW_PITCH, _place(width, SHOW_PITCH, 175.0 / screen.x * width, Vector3(0, 4.4, SHOW_Z - 1.0)), width)
	width = maxf(14.6, 24.0 * _aspect)
	_home_cam = Vector3(HOME_PITCH, _place(width, HOME_PITCH, width / _aspect * .11, Vector3(0, 7.6, SHOW_Z - 1.0)), width)
	if _swing:
		_swing.kill()
	_look_from(_home_cam if _home else _show_cam if _showing else _play_cam)
	crowd.min_z = -999.0 if _showing or _home else _top_z() - 1.0


## Waar de camera heen moet kijken zodat `at` op `down` onder de bovenrand staat.
func _place(width: float, pitch: float, down: float, at: Vector3) -> float:
	var tilt := deg_to_rad(pitch)
	return (at.z * sin(tilt) - at.y * cos(tilt) - down + width / _aspect / 2.0) / sin(tilt)


func _look_from(cam: Vector3) -> void:
	camera.basis = Basis(Vector3.RIGHT, -deg_to_rad(cam.x))
	camera.position = camera.basis.z * (cam.z / 2.0 / tan(deg_to_rad(camera.fov / 2.0))) + Vector3(0, 0, cam.y)


func _top_z() -> float:
	return _play_cam.y - _play_cam.z / _aspect / 2.0 / sin(deg_to_rad(PITCH))


## Punt op het veld (x, z) onder de vinger, op hoogte y.
func ground_at(screen: Vector2, y: float) -> Vector2:
	var from := camera.project_ray_origin(screen)
	var dir := camera.project_ray_normal(screen)
	var hit := from + dir * ((y - from.y) / dir.y)
	return Vector2(hit.x, hit.z)


# --- invoer ------------------------------------------------------------------------------

func tap(screen: Vector2) -> void:
	stay_busy(10.0 if _home else .6)
	if _showing:
		_finish()
	elif accept_input:
		puzzle.press(screen)


func drag(screen: Vector2) -> void:
	stay_busy(.6)
	if accept_input:
		puzzle.move(screen)


func lift() -> void:
	stay_busy(.6)
	if puzzle:
		puzzle.lift()


# --- gedeelde onderdelen -----------------------------------------------------------------

func add_person(kind: int, at: Vector3, size: float) -> Person:
	var p := Person.new()
	p.index = crowd.people.size()
	p.kind = kind
	p.skin = (p.index * 7 + 3) % Palette.SKIN.size() + 8 * ((p.index * 5 + 1) % Palette.HAIR.size())
	p.phase = p.index * 1.7
	p.pos = at
	p.size = .02
	p.want_size = size
	crowd.people.append(p)
	return p


## Loopt over het pad en dan door naar een eigen plek bij het podium.
func to_show(p: Person, path: PackedVector3Array) -> void:
	var spot := _dance_spot(p.index)
	path[0] = p.pos
	path.append(Vector3(path[-1].x, Art.GROUND_Y, -18.5))
	path.append(spot)
	p.want_size = 1.05
	stay_busy(3.0)
	p.follow(_rounded(path, .62), func() -> void: p.want_cheer = 1.0)


## Zelfde pad met vloeiende bochten.
static func _rounded(path: PackedVector3Array, radius: float) -> PackedVector3Array:
	var out := PackedVector3Array([path[0]])
	for i in range(1, path.size() - 1):
		var a := path[i - 1] - path[i]
		var b := path[i + 1] - path[i]
		var r := minf(radius, minf(a.length(), b.length()) * .5)
		if r < .02:
			continue
		var from := path[i] + a.normalized() * r
		var to := path[i] + b.normalized() * r
		for n in 7:
			var t := n / 6.0
			out.append(from.lerp(path[i], t).lerp(path[i].lerp(to, t), t))
	out.append(path[-1])
	return out


## Wijst van boven op een plek; `slide` laat hem die kant op bewegen.
func point_at(at: Vector3, slide := Vector3.ZERO) -> void:
	arrow.show()
	stay_busy(.1)
	var t := fmod(now, 1.5) / 1.5
	var b := Basis(Vector3.RIGHT, -deg_to_rad(PITCH))
	var bounce := absf(sin(now * 4.2)) * .35 if slide == Vector3.ZERO else 0.0
	var show := 1.0 if slide == Vector3.ZERO else clampf(sin(t * PI) * 3.0, .01, 1.0)
	arrow.transform = Transform3D(b.scaled_local(Vector3.ONE * show), at + slide * smoothstep(.15, .85, t) + b * Vector3(0, 1.1 + bounce, 2.0))


func after(time: float, what: Callable) -> void:
	_timeline.append([now + time, what])


# --- einde -------------------------------------------------------------------------------

func lose() -> void:
	if accept_input:
		puzzle.aim(-1)
		accept_input = false
		arrow.hide()
		after(1.0, func() -> void: finished.emit(false))


## Tijd was om, toch verder.
func go_on() -> void:
	puzzle.extra_time()
	accept_input = true
	stay_busy(1.0)


func win() -> void:
	if not accept_input:
		return
	# Kort feest na elk level; elk vijfde level pakt groot uit. Tikken slaat het over.
	var long := 2.2 if _big else 0.0
	stay_busy(3.4 + long)
	accept_input = false
	arrow.hide()
	for p in crowd.people:
		p.hurry = 1.7
	after(.45, func() -> void:
		_showing = true
		crowd.min_z = -999.0
		_stage.position = Vector3(0, 0, SHOW_Z)
		_stage.show()
		_stage.set_energy(1.0)
		_show_festival(true)
		Sound.party(true)
		Sound.play("win")
		Sound.buzz(45)
		_swing = create_tween()
		_swing.tween_method(_look_from, _play_cam, _show_cam, .85).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT))
	for i in (16 if _big else 5):
		after(1.25 + .16 * i, confetti.burst.bind(Vector3([-3.6, 3.6, -1.4, 1.4, 0.0][i % 5], 1.4, SHOW_Z + [1.6, 1.6, 6, 6, 9][i % 5])))
	after(2.7 + long, _finish)


func _finish() -> void:
	if _showing:
		_timeline.clear()
		_showing = false
		finished.emit(true)


func _process(delta: float) -> void:
	delta = minf(delta, .05)
	now += delta
	if _warm > 0:
		_warm -= 1
		if _warm == 0:
			_stage.hide()
			_stage.set_energy(0.0)
	var due := _timeline.filter(func(e: Array) -> bool: return e[0] <= now)
	for e: Array in due:
		_timeline.erase(e)
		e[1].call()
	if puzzle:
		puzzle.tick(delta)
	crowd.update(delta, now)
