class_name Board
extends Node3D
## Toont één level en vertaalt de gebeurtenissen uit GameState naar beweging.
## De spelregels zijn meteen klaar na een tik; de beelden volgen op een tijdlijn.
## Daardoor kun je al een volgend vak kiezen terwijl er nog gelopen wordt.

signal finished(won: bool)
signal progress(done: int, total: int)

const FRONT_Z := -2.3
const WAIT_Z := 0.95
const GATE := Vector3(0, 0, 2.95)   # gelijk aan LANE in art/build_art.py
const VISIBLE_DEPTH := 3
const SIGN_Y := 0.5
const STEP := 0.1            # tijd tussen twee mensen uit de rij

var level: LevelData
var state: GameState
var solver: Solver
var crowd := Crowd.new()
var camera := Camera3D.new()
var now := 0.0
var accept_input := false

var _zones: Array = []           # per kolom een rij ZoneViews, voorste eerst
var _zone_root := Node3D.new()
var _slot_root := Node3D.new()
var _slot_mats: Array[ShaderMaterial] = []
var _slot_pos: Array[Vector3] = []
var _timeline: Array = []        # [tijd, Callable], op volgorde van tijd
var _release_free := 0.0
var _pending := -1               # kolom waar al vooruit getikt is
var _seated := 0
var _shown_wait := 0
var _danger := 0.0
var _over := false
var _arrow := MeshInstance3D.new()
var _last_tap := 0.0
var _shake := 0.0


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
	add_child(_zone_root)
	add_child(_slot_root)
	add_child(crowd)
	_arrow.mesh = MeshKit.arrow()
	_arrow.material_override = Art.toy()
	_arrow.hide()
	add_child(_arrow)


## De breedte is leidend; op hoge telefoons kijken we steiler, zodat het veld het
## scherm vult. De achterste vakken blijven altijd net onder de knoppen.
func _fit_camera() -> void:
	var size := get_viewport().get_visible_rect().size
	var aspect := size.x / size.y
	var width := maxf(10.5, 19.2 * aspect)
	var height := width / aspect
	var pitch := deg_to_rad(remap(clampf(height, 18.6, 23.5), 18.6, 23.5, 50.0, 54.0))
	var dist := width / 2.0 / tan(deg_to_rad(camera.fov / 2.0))
	var back := _sign_z(2) - .3
	var top := -back * sin(pitch) + 1.5 * cos(pitch)
	var hud := 190.0 / 1920.0 * height * minf(1.0, 1920.0 / size.y)
	var slack := maxf(0.0, height - 18.6) * 0.42
	var look := Vector3(0, 0, -(top + hud + slack - height / 2.0) / sin(pitch))
	camera.transform = Transform3D(Basis(Vector3.RIGHT, -pitch), look + Vector3(0, sin(pitch), cos(pitch)) * dist)
	_cam_home = camera.position


var _cam_home := Vector3.ZERO


func load_level(data: LevelData) -> void:
	level = data
	state = GameState.new(data)
	solver = Solver.new(data)
	_timeline.clear()
	for n in _zone_root.get_children() + _slot_root.get_children():
		n.queue_free()
	_zones.clear()
	_slot_mats.clear()
	_slot_pos.clear()
	_seated = 0
	_shown_wait = 0
	_over = false
	_release_free = 0.0
	_pending = -1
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
				v.move_to(_zone_pos(c, i), i, .08 * c + .1 * i, true)
			views.append(v)
		_zones.append(views)
	for s in data.wait:
		_add_slot(s)
	crowd.fill(data.queue, data.id)
	progress.emit(0, data.queue.size())
	accept_input = true


func _add_slot(s: int) -> void:
	# Helft links, helft rechts; het midden blijft vrij als looppad.
	var half := ceili(level.wait / 2.0)
	var x := -(half - s - 1) * 1.2 - 1.35 if s < half else (s - half) * 1.2 + 1.35
	var p := Vector3(x, .05, WAIT_Z)
	_slot_pos.append(p)
	var node := MeshInstance3D.new()
	node.mesh = ZoneView._mesh("slot", MeshKit.disc.bind(.5))
	var m := Art.toy()
	node.material_override = m
	node.position = p
	node.scale = Vector3.ONE * .001
	_slot_root.add_child(node)
	_slot_mats.append(m)
	var tw := node.create_tween()
	tw.tween_property(node, "scale", Vector3.ONE, .4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(.25 + .04 * s)


func _zone_pos(col: int, depth: int) -> Vector3:
	var n := level.columns.size()
	return Vector3((col - (n - 1) / 2.0) * (3.35 if n < 4 else 2.6), 0.0 if depth == 0 else SIGN_Y, FRONT_Z if depth == 0 else _sign_z(depth))


static func _sign_z(depth: int) -> float:
	return -4.2 - depth * 1.6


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
	var hit := origin + dir * ((.5 - origin.y) / dir.y)
	if hit.z > FRONT_Z + 2.2:
		return false
	var best := 0
	for c in _zones.size():
		if absf(hit.x - _zone_pos(c, 0).x) < absf(hit.x - _zone_pos(best, 0).x):
			best = c
	if absf(hit.x - _zone_pos(best, 0).x) > 1.75 or _zones[best].is_empty():
		return false
	var depth := 0 if hit.z > FRONT_Z - 1.75 else 1
	if depth > 0:
		if _zones[best].size() > 1:
			_zones[best][1].refuse()
		return true
	choose(best)
	return true


func choose(col: int) -> void:
	if not accept_input or _zones[col].is_empty():
		return
	var zone: ZoneView = _zones[col][0]
	if zone.busy:
		if zone.is_full() and _zones[col].size() > 1:
			_pending = col          # feest is al bezig: onthoud de keuze voor het volgende vak
			_zones[col][1].refuse()
		else:
			zone.refuse()
		return
	_pending = -1
	zone.busy = true
	zone.press()
	_last_tap = now
	_arrow.hide()
	var events := state.play(col)
	var t := maxf(now + .04, _release_free)
	_at(t, zone.open)
	t += .1
	for e: Array in events:
		match e[0]:
			GameState.Ev.FROM_WAIT:
				_at(t, _wait_to_zone.bind(crowd.people[e[1]], zone, e[2]))
				t += .07
			GameState.Ev.FROM_QUEUE:
				_at(t, _queue_to_zone.bind(zone, e[2]))
				t += STEP
			GameState.Ev.TO_WAIT:
				_at(t, _queue_to_wait.bind(e[2]))
				t += STEP
			GameState.Ev.OVERFLOW:
				accept_input = false
				_at(t, _overflow)
	_release_free = t
	if state.is_won():
		accept_input = false


func _enter(p: Person, zone: ZoneView, seat: int) -> void:
	p.seat = zone.seats[seat]
	var to: Vector3 = zone.base + p.seat
	var ahead := p.pos + Vector3(0, 0, -1.3)
	p.travel(ahead, Vector3(to.x, 0, zone.base.z + 2.6), to, .62, 9.5, _arrive.bind(p, zone))


func _queue_to_zone(zone: ZoneView, seat: int) -> void:
	_enter(crowd.take_head(), zone, seat)


func _wait_to_zone(p: Person, zone: ZoneView, seat: int) -> void:
	_shown_wait -= 1
	p.bump(5.0)
	_enter(p, zone, seat)


func _queue_to_wait(slot: int) -> void:
	_shown_wait += 1
	var p := crowd.take_head()
	var to := _slot_pos[slot] + Vector3(0, .06, 0)
	p.travel(p.pos + Vector3(0, 0, -1.0), Vector3(to.x * .55, 0, WAIT_Z + .45), to, .22, 8.0, Callable())


func _arrive(p: Person, zone: ZoneView) -> void:
	p.zone = zone
	p.pos = p.seat
	p.want_cheer = .35
	zone.land()
	_seated += 1
	progress.emit(_seated, level.queue.size())
	if zone.is_full():
		_celebrate(zone)


func _celebrate(zone: ZoneView) -> void:
	for p in crowd.people:
		if p.zone == zone:
			p.want_cheer = 1.0
	_confetti(zone)
	_at(now + 1.0, zone.fly_away)
	zone.left.connect(_advance.bind(zone), CONNECT_ONE_SHOT)


func _confetti(zone: ZoneView) -> void:
	for side: float in [-1.0, 1.0]:
		var p := CPUParticles3D.new()
		var flake := QuadMesh.new()
		flake.size = Vector2(.24, .15)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.vertex_color_use_as_albedo = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		flake.material = m
		p.mesh = flake
		p.one_shot = true
		p.explosiveness = .93
		p.amount = 40
		p.lifetime = 1.7
		p.direction = Vector3(-side * .35, 1, .25)
		p.spread = 24.0
		p.initial_velocity_min = 8.0
		p.initial_velocity_max = 14.0
		p.gravity = Vector3(0, -11, 0)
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


func _advance(zone: ZoneView) -> void:
	for c in _zones.size():
		if _zones[c].is_empty() or _zones[c][0] != zone:
			continue
		_zones[c].pop_front()
		for i in mini(VISIBLE_DEPTH, _zones[c].size()):
			var v: ZoneView = _zones[c][i]
			var fresh := not v.visible
			v.show()
			v.move_to(_zone_pos(c, i), i, .1 + .06 * i, fresh)
		if _pending == c:
			_at(now + .3, choose.bind(c))
	if _seated == level.queue.size() and not _over:
		_over = true
		_at(now + .75, finished.emit.bind(true))


func _overflow() -> void:
	_over = true
	_shake = 1.0
	var p := crowd.take_head()
	p.travel(p.pos + Vector3(0, 0, -.5), Vector3(0, 0, WAIT_Z + .5), Vector3(0, Art.GROUND_Y, WAIT_Z), .1, 7.0, func() -> void:
		p.angry = 1.4)
	for other in crowd.people:
		if other.mode != Person.Mode.QUEUE and other.zone == null and other != p:
			other.angry = 1.5
	_at(now + 1.25, finished.emit.bind(false))


func _process(delta: float) -> void:
	# Na een hapering vertragen we liever even dan dat er iets verspringt.
	delta = minf(delta, .05)
	now += delta
	while not _timeline.is_empty() and _timeline[0][0] <= now:
		var next: Array = _timeline.pop_front()
		next[1].call()
	crowd.update(delta, now)
	_update_slots(delta)
	_update_hint()
	_shake = move_toward(_shake, 0.0, delta * 2.5)
	camera.position = _cam_home + camera.basis.x * sin(now * 50.0) * .13 * _shake * _shake


func _update_slots(delta: float) -> void:
	if level == null:
		return
	# Laatste plek(ken): de wachtplek kleurt rood en klopt.
	var want := 1.0 if _over and state.lost else clampf(_shown_wait - level.wait + 2, 0, 2) * .5
	_danger = lerpf(_danger, want, 1.0 - exp(-8.0 * delta))
	var beat := _danger * (.72 + .28 * sin(now * 8.0))
	var tint := Color("c9b3f2").lerp(Palette.DANGER, beat)
	for m in _slot_mats:
		m.set_shader_parameter("tint", tint)


## Alleen in level 1 en bij de eerste tik van level 2: een pijl boven een goede keuze.
func _update_hint() -> void:
	if level == null or not accept_input:
		_arrow.hide()
		return
	var fresh: bool = state.head == 0
	if not (level.id == 1 or (level.id == 2 and fresh)) or now - _last_tap < 1.1 or now < _release_free:
		return
	if not _arrow.visible:
		for col: int in solver.good_moves(state.tops):
			if _zones[col].is_empty() or _zones[col][0].busy:
				continue
			_arrow.position = _zone_pos(col, 0)
			_arrow.show()
			break
	_arrow.position.y = 1.9 + absf(sin(now * 4.2)) * .5
	_arrow.position.z = FRONT_Z + .75
	_arrow.scale = Vector3.ONE * minf(1.0, (now - _last_tap - 1.1) * 5.0 + .01)
