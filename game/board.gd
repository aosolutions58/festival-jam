class_name Board
extends Node3D
## Toont één level en vertaalt de gebeurtenissen uit GameState naar beweging.
## De spelregels zijn meteen klaar na een tik; de beelden volgen in een wachtrij.
## Daardoor kun je al een volgend vak kiezen terwijl er nog gelopen wordt.

signal finished(won: bool)
signal progress(done: int, total: int)

const SPOT_Z := -0.75
const GATE := Vector3(0, 0, 2.95)   # gelijk aan LANE in art/build_art.py
const VISIBLE_DEPTH := 3
const SIGN_Y := 0.5
const STEP := 0.06                  # tijd tussen twee mensen uit de rij
const PARTY := 0.42                 # dansen voordat een vol vak vertrekt

var level: LevelData
var state: GameState
var solver: Solver
var crowd := Crowd.new()
var camera := Camera3D.new()
var now := 0.0
var accept_input := false

var _stacks: Array = []             # per kolom een rij ZoneViews, voorste eerst
var _logical: Array = []            # per plek het vak volgens de spelregels, of null
var _shown: Array = []              # per plek het vak dat er nu nog te zien is, of null
var _coming: Array = []             # per plek de vakken die er nog heen moeten
var _zone_root := Node3D.new()
var _spot_mats: Array[ShaderMaterial] = []
var _spot_root := Node3D.new()
var _steps: Array = []              # wachtrij: [persoon-index, vak, stoel]; persoon -1 = vastgelopen
var _next_step := 0.0
var _timeline: Array = []           # [tijd, Callable], op volgorde van tijd
var _seated := 0
var _over := false
var _warn := 0.0
var _arrow := MeshInstance3D.new()
var _last_tap := 0.0
var _shake := 0.0
var _cam_home := Vector3.ZERO


func _ready() -> void:
	add_child(camera)
	camera.fov = 14.0
	camera.near = 20.0
	camera.far = 160.0
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	get_viewport().size_changed.connect(_fit_camera)
	_fit_camera()
	crowd.build_path(GATE, 4.25, 1.62, 9)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(120, 90)
	ground.mesh = plane
	ground.position.z = -2.0
	var gm := ShaderMaterial.new()
	gm.shader = preload("res://game/ground.gdshader")
	gm.set_shader_parameter("picture", preload("res://game/art/ground.png"))
	ground.material_override = gm
	add_child(ground)
	var decor := MeshInstance3D.new()
	decor.mesh = Art.mesh("decor")
	var dm := Art.toy()
	dm.set_shader_parameter("glow", .8)
	decor.material_override = dm
	add_child(decor)
	add_child(_spot_root)
	add_child(_zone_root)
	add_child(crowd)
	_arrow.mesh = MeshKit.arrow()
	_arrow.material_override = Art.toy()
	_arrow.hide()
	add_child(_arrow)


## De breedte is leidend. De achterste bordjes blijven altijd net onder de knoppen.
func _fit_camera() -> void:
	var size := get_viewport().get_visible_rect().size
	var aspect := size.x / size.y
	var width := maxf(10.5, 19.2 * aspect)
	var height := width / aspect
	var pitch := deg_to_rad(remap(clampf(height, 18.6, 23.5), 18.6, 23.5, 50.0, 54.0))
	var dist := width / 2.0 / tan(deg_to_rad(camera.fov / 2.0))
	var back := _sign_z(VISIBLE_DEPTH - 1) - .3
	var top := -back * sin(pitch) + 1.7 * cos(pitch)
	var hud := 190.0 / 1920.0 * height * minf(1.0, 1920.0 / size.y)
	var slack := maxf(0.0, height - 18.6) * 0.42
	var middle := -(top + hud + slack - height / 2.0) / sin(pitch)
	camera.transform = Transform3D(Basis(Vector3.RIGHT, -pitch), Vector3(0, sin(pitch), cos(pitch)) * dist + Vector3(0, 0, middle))
	_cam_home = camera.position
	# Wie onder de schermrand staat hoeft niet getekend te worden.
	crowd.max_z = middle + height / 2.0 / sin(pitch) + 2.4


func load_level(data: LevelData) -> void:
	level = data
	state = GameState.new(data)
	solver = Solver.new(data)
	_timeline.clear()
	_steps.clear()
	for n in _zone_root.get_children() + _spot_root.get_children():
		n.queue_free()
	_stacks.clear()
	_spot_mats.clear()
	_logical = []
	_logical.resize(data.spots)
	_shown = _logical.duplicate()
	_coming = _logical.map(func(_n: Variant) -> Array: return [])
	_seated = 0
	_over = false
	_warn = 0.0
	_last_tap = now
	_arrow.hide()
	for c in data.columns.size():
		var views: Array = []
		for i in data.columns[c].size():
			var v := ZoneView.new()
			_zone_root.add_child(v)
			v.setup(data.columns[c][i])
			v.visible = i < VISIBLE_DEPTH
			if v.visible:
				v.queue_at(_sign_pos(c, i), i, .06 * c + .07 * i, true)
			views.append(v)
		_stacks.append(views)
	for s in data.spots:
		_add_spot(s)
	crowd.fill(data.queue, data.id)
	progress.emit(0, data.queue.size())
	accept_input = true


func _add_spot(s: int) -> void:
	var node := MeshInstance3D.new()
	node.mesh = ZoneView.cached("spot", func() -> Mesh: return MeshKit.new().use(MeshKit.Mat.TINT).prism(
		Palette.round_rect(2.85, 2.3, .4), .04, .02, MeshKit.flat()).build())
	var m := Art.toy(Palette.SPOT)
	node.material_override = m
	node.position = _spot_pos(s) + Vector3(0, .05, 0)
	node.scale = Vector3.ONE * .001
	_spot_root.add_child(node)
	_spot_mats.append(m)
	var tw := node.create_tween()
	tw.tween_property(node, "scale", Vector3.ONE, .35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(.1 + .05 * s)


func _spot_pos(s: int) -> Vector3:
	return Vector3((s - (level.spots - 1) / 2.0) * (3.35 if level.spots < 4 else 2.6), 0, SPOT_Z)


func _sign_pos(col: int, depth: int) -> Vector3:
	var n := level.columns.size()
	return Vector3((col - (n - 1) / 2.0) * (2.95 if n < 4 else 2.42), SIGN_Y, _sign_z(depth))


static func _sign_z(depth: int) -> float:
	return -4.35 - depth * 1.75


func _at(time: float, what: Callable) -> void:
	var i := _timeline.size()
	while i > 0 and _timeline[i - 1][0] > time:
		i -= 1
	_timeline.insert(i, [time, what])


## Een tik op het scherm. Geeft terug of er een vak geraakt is.
func tap(screen: Vector2) -> bool:
	if not accept_input:
		return false
	var origin := camera.project_ray_origin(screen)
	var dir := camera.project_ray_normal(screen)
	var hit := origin + dir * ((1.1 - origin.y) / dir.y)
	if hit.z > _sign_z(0) + 1.3 or hit.z < _sign_z(VISIBLE_DEPTH):
		return false
	var best := 0
	for c in _stacks.size():
		if absf(hit.x - _sign_pos(c, 0).x) < absf(hit.x - _sign_pos(best, 0).x):
			best = c
	if absf(hit.x - _sign_pos(best, 0).x) > 1.6 or _stacks[best].is_empty():
		return false
	if hit.z < _sign_z(0) - 1.1:
		# Een bordje erachter kan nog niet: laat zien dat de voorste eerst moet.
		var depth := 1 if hit.z > _sign_z(1) - .9 else 2
		if _stacks[best].size() > depth:
			_stacks[best][depth].refuse()
		return true
	choose(best)
	return true


func choose(col: int) -> void:
	if not accept_input or not state.can_play(col):
		return
	_last_tap = now
	_arrow.hide()
	# Liefst een plek die ook in beeld al leeg is, het dichtst bij de kolom.
	var from := _sign_pos(col, 0)
	var spot := -1
	var best := INF
	for s in level.spots:
		if _logical[s] != null:
			continue
		var cost: float = absf(_spot_pos(s).x - from.x) + (0.0 if _shown[s] == null else 50.0) + 50.0 * _coming[s].size()
		if cost < best:
			best = cost
			spot = s
	var zone: ZoneView = _stacks[col].pop_front()
	_logical[spot] = zone
	for e: Array in state.play(col, spot):
		match e[0]:
			GameState.Ev.ENTER:
				_steps.append([e[1], _logical[e[2]], e[3]])
			GameState.Ev.FULL:
				_logical[e[2]] = null
			GameState.Ev.STUCK:
				_steps.append([-1, zone, 0])
				accept_input = false
	if state.is_won():
		accept_input = false
	zone.press()
	# Danst er nog een vol vak op die plek, dan schuift dit erin zodra dat opstijgt.
	_coming[spot].append(zone)
	_place_next(spot)
	for i in mini(VISIBLE_DEPTH, _stacks[col].size()):
		var v: ZoneView = _stacks[col][i]
		var fresh := not v.visible
		v.show()
		v.queue_at(_sign_pos(col, i), i, .05 + .04 * i, fresh)


func _place_next(spot: int) -> void:
	if _shown[spot] != null or _coming[spot].is_empty():
		return
	var zone: ZoneView = _coming[spot].pop_front()
	_shown[spot] = zone
	zone.left.connect(func() -> void:
		_shown[spot] = null
		_place_next(spot))
	zone.unfold(_spot_pos(spot))


## Laat de volgende persoon uit de rij gaan zodra zijn vak openstaat.
func _run_steps() -> void:
	while not _steps.is_empty() and now >= _next_step:
		var step: Array = _steps[0]
		var zone: ZoneView = step[1]
		if not zone.ready_for_people:
			return
		_steps.pop_front()
		_next_step = maxf(now - .03, _next_step) + STEP
		if step[0] < 0:
			_stuck()
			return
		var p := crowd.take_head()
		p.seat = zone.seats[step[2]]
		var to: Vector3 = zone.base + p.seat
		p.travel(p.pos + Vector3(0, 0, -1.2), Vector3(to.x, 0, zone.base.z + 2.3), to, .6, 15.0, _arrive.bind(p, zone))


func _arrive(p: Person, zone: ZoneView) -> void:
	p.zone = zone
	p.pos = p.seat
	p.want_cheer = .3
	zone.land()
	_seated += 1
	progress.emit(_seated, level.queue.size())
	if not zone.is_full():
		return
	for other in crowd.people:
		if other.zone == zone:
			other.want_cheer = 1.0
	_confetti(zone)
	_at(now + PARTY, zone.fly_away)
	if _seated == level.queue.size() and not _over:
		_over = true
		_at(now + PARTY + .75, finished.emit.bind(true))


## Alles bezet en de voorste past nergens: hij stampvoet, de open vakken schudden nee.
func _stuck() -> void:
	_over = true
	_shake = 1.0
	for i in 5:
		if crowd.head + i < crowd.people.size():
			crowd.people[crowd.head + i].angry = 1.3 - i * .15
	for zone: Variant in _logical:
		if zone != null:
			(zone as ZoneView).refuse()
	_at(now + 1.0, finished.emit.bind(false))


func _confetti(zone: ZoneView) -> void:
	for side: float in [-1.0, 1.0]:
		var p := CPUParticles3D.new()
		p.mesh = ZoneView.cached("flake", _flake)
		p.one_shot = true
		p.explosiveness = .95
		p.amount = 28
		p.lifetime = 1.4
		p.direction = Vector3(-side * .35, 1, .25)
		p.spread = 26.0
		p.initial_velocity_min = 8.0
		p.initial_velocity_max = 14.0
		p.gravity = Vector3(0, -14, 0)
		p.damping_min = .5
		p.damping_max = 2.0
		p.particle_flag_rotate_y = true
		p.angular_velocity_min = -500.0
		p.angular_velocity_max = 500.0
		p.angle_max = 360.0
		var g := Gradient.new()
		g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
		g.offsets = PackedFloat32Array([0, .17, .34, .5, .67, .84])
		g.colors = PackedColorArray(Palette.KINDS)
		p.color_initial_ramp = g
		var c := Curve.new()
		c.add_point(Vector2(0, 1))
		c.add_point(Vector2(.75, 1))
		c.add_point(Vector2(1, 0))
		p.scale_amount_curve = c
		p.position = zone.base + Vector3(1.3 * side, .7, .3)
		add_child(p)
		p.emitting = true
		p.finished.connect(p.queue_free)


static func _flake() -> Mesh:
	var flake := QuadMesh.new()
	flake.size = Vector2(.24, .15)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	flake.material = m
	return flake


func _process(delta: float) -> void:
	# Na een hapering vertragen we liever even dan dat er iets verspringt.
	delta = minf(delta, .05)
	now += delta
	while not _timeline.is_empty() and _timeline[0][0] <= now:
		var next: Array = _timeline.pop_front()
		next[1].call()
	_run_steps()
	crowd.update(delta, now)
	if level == null:
		return
	_update_spots(delta)
	_update_hint()
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta * 2.5)
		camera.position = _cam_home + camera.basis.x * sin(now * 50.0) * .13 * _shake * _shake


## Nog maar één plek vrij? Dan klopt die plek rood: hier moet je goed kiezen.
func _update_spots(delta: float) -> void:
	var last := accept_input and state.free_spots() == 1 and _steps.is_empty()
	var want := 1.0 if last or (_over and state.lost) else 0.0
	if want == 0.0 and _warn < .01:
		return
	_warn = lerpf(_warn, want, 1.0 - exp(-8.0 * delta))
	var tint := Palette.SPOT.lerp(Palette.DANGER, _warn * (.55 + .35 * sin(now * 7.0)))
	for m in _spot_mats:
		m.set_shader_parameter("tint", tint)


## Alleen in level 1 en bij de eerste tik van level 2: een pijl boven een goede keuze.
func _update_hint() -> void:
	var fresh: bool = state.head == 0 and state.free_spots() == level.spots
	if not accept_input or not (level.id == 1 or (level.id == 2 and fresh)) or now - _last_tap < .9 or not _steps.is_empty():
		_arrow.hide()
		return
	if not _arrow.visible:
		var front := level.queue[state.head]
		var pick := -1
		for col: int in solver.good_moves(state):
			if pick < 0 or level.columns[col][state.tops[col]].x == front:
				pick = col
		if pick < 0:
			return
		_arrow.position = _sign_pos(pick, 0)
		_arrow.show()
	_arrow.position.y = 3.0 + absf(sin(now * 4.2)) * .5
	_arrow.position.z = _sign_z(0) + .75
	_arrow.scale = Vector3.ONE * minf(1.0, (now - _last_tap - .9) * 5.0 + .01)
