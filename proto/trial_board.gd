class_name TrialBoard
extends Node3D
## Gedeeld bord voor de drie proefpuzzels: camera, mensen, podium na de winst.
## Level 1 = kaartjesstapel, 2 = schuif naar je poort, 3 = wie kan eruit.

signal finished(won: bool)
signal progress(done: int, total: int)

const SHOW_Z := -35.0                    # gelijk aan art/build_art.py
const TOP := -11.0                       # speelveld van boven tot onder
const BOTTOM := 10.7
const PITCH := 52.0

var crowd := Crowd.new()
var camera := Camera3D.new()
var confetti := Confetti.new()
var mode: Node3D
var now := 0.0
var accept_input := false
var arrow := MeshInstance3D.new()        # uitleg zonder tekst, tot de eerste tik

var _stage := ShowStage.new()
var _timeline: Array = []
var _view := Vector2(11, 20)
var _play_z := 0.0
var _show_z := 0.0
var _showing := false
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
	gm.set_shader_parameter("picture", preload("res://proto/trial_ground.png"))
	gm.set_shader_parameter("area", Vector2(14, 54))
	ground.material_override = gm
	add_child(ground)
	var decor := (preload("res://proto/trial.glb") as PackedScene).instantiate()
	var paint := Art.toy()
	paint.set_shader_parameter("glow", .8)
	for m in decor.find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).material_override = paint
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
	if mode:
		mode.queue_free()
	_timeline.clear()
	crowd.people.clear()
	crowd.head = 0
	_showing = false
	arrow.hide()
	if _warm <= 0:
		_stage.hide()
	camera.position = _cam(_play_z)
	crowd.min_z = _top_z() - 1.0
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://proto/levels/t%d.json" % id))
	mode = [PileMode, BlockMode, ArrowMode][id - 1].new()
	mode.board = self
	add_child(mode)
	mode.start(data)
	accept_input = true
	report()


func report() -> void:
	progress.emit(mode.done, mode.total)


# --- camera ------------------------------------------------------------------------------

func _fit_camera() -> void:
	var screen := get_viewport().get_visible_rect().size
	var aspect := screen.x / screen.y
	var width := maxf(11.5, 21.0 * aspect)
	var height := width / aspect
	_view = Vector2(width, height)
	var tilt := deg_to_rad(PITCH)
	var hud := 175.0 / screen.x * width
	var slack := maxf(0.0, height - hud - (BOTTOM - TOP) * sin(tilt))
	_play_z = -(-TOP * sin(tilt) + hud + slack * .5 - height / 2.0) / sin(tilt)
	_show_z = -((-SHOW_Z + 1.0) * sin(tilt) + 4.4 * cos(tilt) + hud - height / 2.0) / sin(tilt)
	camera.basis = Basis(Vector3.RIGHT, -tilt)
	camera.position = _cam(_show_z if _showing else _play_z)
	crowd.max_x = width / 2.0 + 1.0
	crowd.min_z = -999.0 if _showing else _top_z() - 1.0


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
	if _showing:
		_finish()
	elif accept_input:
		mode.press(screen)


func drag(screen: Vector2) -> void:
	if accept_input:
		mode.move(screen)


func lift() -> void:
	if mode:
		mode.lift()


# --- gedeelde onderdelen -----------------------------------------------------------------

## Vlak op de grond met lichte rand.
func bed(parent: Node, at: Vector3, size: Vector2, color: Color, rim := Color("fff6ea"), radius := .7) -> void:
	var m := MeshInstance3D.new()
	m.mesh = MeshKit.new().use(MeshKit.Mat.FIXED, rim).prism(Palette.round_rect(size.x, size.y, radius), .06, .02, MeshKit.flat()) \
		.use(MeshKit.Mat.FIXED, color.darkened(.16)).prism(Palette.round_rect(size.x - .3, size.y - .3, radius - .1), .08, .01, MeshKit.flat()).build()
	m.material_override = Art.toy()
	m.position = at
	parent.add_child(m)


func add_person(kind: int, at: Vector3, size: float) -> Person:
	var p := Person.new()
	p.index = crowd.people.size()
	p.kind = kind
	p.skin = (p.index * 7 + 3) % Palette.SKIN.size() + 8 * ((p.index * 5 + 1) % Palette.HAIR.size())
	p.phase = p.index * 1.7
	p.mode = Person.Mode.STAND
	p.pos = at
	p.size = .02
	p.want_size = size
	crowd.people.append(p)
	crowd.head = crowd.people.size()
	return p


## Rent via `by` naar een eigen plek bij het podium.
func to_show(p: Person, by: Vector3) -> void:
	var spot := Vector3((p.index % 8 - 3.5) * 1.12 + (.4 if p.index / 8 % 2 else -.1), Art.GROUND_Y, SHOW_Z + 3.6 + p.index / 8 * 1.35)
	p.want_size = 1.05
	p.travel(by, Vector3(0, 0, -15), spot, .5, 21.0, 0.0, .75, func() -> void: p.want_cheer = 1.0)


## Wijst van boven op een plek; `slide` laat hem die kant op bewegen.
func point_at(at: Vector3, slide := Vector3.ZERO) -> void:
	arrow.show()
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
		accept_input = false
		arrow.hide()
		after(1.0, func() -> void: finished.emit(false))


func win() -> void:
	if not accept_input:
		return
	accept_input = false
	arrow.hide()
	after(.75, func() -> void:
		_showing = true
		crowd.min_z = -999.0
		_stage.position = Vector3(0, 0, SHOW_Z)
		_stage.show()
		_stage.set_energy(1.0)
		var tw := create_tween()
		tw.tween_property(camera, "position", _cam(_show_z), 1.1).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT))
	for i in 6:
		after(1.8 + .16 * i, confetti.burst.bind(Vector3([-3.6, 3.6, -1.4, 1.4, -2.6, 2.6][i], 1.4, SHOW_Z + [1.6, 1.6, 5, 5, 9, 9][i])))
	after(4.0, _finish)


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
	if mode:
		mode.tick(delta)
		crowd.update(delta, now)
