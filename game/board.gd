class_name Board
extends Node3D
## Alles rond de puzzel: camera, omgeving, mensen, en het podium na de winst.

signal finished(won: bool)
signal helped(kind: int)                 # een hulpje is echt gebruikt
signal progress(done: int, total: int)

const SHOW_Z := -35.0                    # gelijk aan art/build_art.py
const TOP := -8.6                        # speelveld van boven tot onder
const BOTTOM := 10.2
const PITCH := 52.0

var crowd := Crowd.new()
var camera := Camera3D.new()
var confetti := Confetti.new()
var puzzle: Puzzle
var now := 0.0
var accept_input := false
var paused := false
var teaching := false                    # uitleg van een hulpje: het veld en de klok wachten
var _busy_until := 0.0
var arrow := MeshInstance3D.new()        # uitleg zonder tekst, tot de eerste tik

var _stage := ShowStage.new()
var _timeline: Array = []
var _view := Vector2(11, 20)
var _play_z := 0.0
var _show_z := 0.0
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
	var gm := ShaderMaterial.new()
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
	teaching = false
	_big = id % 5 == 0
	Sound.party(false)
	arrow.hide()
	if _warm <= 0:
		_stage.hide()
	camera.position = _cam(_play_z)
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
	_warm = 0
	Sound.party(true)
	_fit_camera()
	stay_busy(20.0)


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
	var aspect := screen.x / screen.y
	var width := maxf(12.5, 20.0 * aspect)
	var height := width / aspect
	_view = Vector2(width, height)
	var tilt := deg_to_rad(PITCH)
	var hud := 175.0 / screen.x * width
	var bar := 262.0 / screen.x * width      # hulpjes onderin
	var slack := maxf(0.0, height - hud - bar - (BOTTOM - TOP) * sin(tilt))
	_play_z = -(-TOP * sin(tilt) + hud + slack * .5 - height / 2.0) / sin(tilt)
	_show_z = -((-SHOW_Z + 1.0) * sin(tilt) + 4.4 * cos(tilt) + hud - height / 2.0) / sin(tilt)
	camera.basis = Basis(Vector3.RIGHT, -tilt)
	camera.position = _cam(_show_z if _showing or _home else _play_z)
	crowd.min_z = -999.0 if _showing or _home else _top_z() - 1.0


func _cam(z: float) -> Vector3:
	return camera.basis.z * (_view.x / 2.0 / tan(deg_to_rad(camera.fov / 2.0))) + Vector3(0, 0, z)


func _top_z() -> float:
	return _play_z - _view.y / 2.0 / sin(deg_to_rad(PITCH))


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
		Sound.party(true)
		Sound.play("win")
		Sound.buzz(45)
		var tw := create_tween()
		tw.tween_property(camera, "position", _cam(_show_z), .85).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT))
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
