class_name Board
extends Node3D
## Toont één level en vertaalt de gebeurtenissen uit GameState naar beweging.
## De spelregels zijn meteen klaar na een tik; de beelden volgen in een wachtrij.
## Daardoor kun je al een volgende kaart kiezen terwijl er nog gelopen wordt.

signal finished(won: bool)
signal progress(done: int, total: int)

# Plekken zijn gelijk aan die in art/build_art.py.
const GATE_Z := -2.7
const GATE_GAP := 3.2
const HEAD := Vector3.ZERO           # hier staat de voorste van de rij
const FIELD := Rect2(-4.35, -8.95, 8.7, 4.0)
const VISIBLE_DEPTH := 3
const STEP := 0.06                   # tijd tussen twee mensen uit de rij
const TRAY := 4.75                   # hoogte van de kaartenbak, in schermeenheden

var level: LevelData
var state: GameState
var solver: Solver
var crowd := Crowd.new()
var camera := Camera3D.new()
var now := 0.0
var accept_input := false

var _stacks: Array = []             # per kolom een rij kaarten, voorste eerst
var _logical: Array = []            # per plek het vak volgens de spelregels, of null
var _shown: Array = []              # per plek het vak dat er nu nog te zien is, of null
var _coming: Array = []             # per plek de vakken die er nog heen moeten
var _zone_root := Node3D.new()
var _gates: Array[Gate] = []
var _stage := ShowStage.new()
var _field: Array[Vector3] = []     # dansplekken, van voor naar achter
var _tray := MeshInstance3D.new()
var _more: Array[Label3D] = []      # per kolom: zoveel kaarten zijn nog niet te zien
var _steps: Array = []              # wachtrij: [persoon-index, kaart]; persoon -1 = vastgelopen
var _next_step := 0.0
var _timeline: Array = []           # [tijd, Callable], op volgorde van tijd
var _seated := 0                    # door een poortje
var _landed := 0                    # op zijn dansplek
var _over := false
var _warn := 0.0
var _arrow := MeshInstance3D.new()
var _bubble := MeshInstance3D.new()  # laat zien op wie de rij wacht
var _bubble_size := 0.0
var _bubble_speed := 0.0
var _last_tap := 0.0
var _hint_col := 0
var _shake := 0.0
var _cam_home := Vector3.ZERO
var _view := Vector2(10.5, 22.0)    # zichtbare breedte en hoogte, in eenheden
var _tray_dist := 30.0


func _ready() -> void:
	add_child(camera)
	camera.fov = 14.0
	camera.near = 20.0
	camera.far = 160.0
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	get_viewport().size_changed.connect(_fit_camera)
	crowd.build_path(HEAD, 4.25, 1.5, 3)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(120, 90)
	ground.mesh = plane
	ground.position.z = -1.0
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
	add_child(_stage)
	for i in 3:
		var g := Gate.new()
		g.position = Vector3((i - 1) * GATE_GAP, 0, GATE_Z)
		add_child(g)
		_gates.append(g)
	var tm := Art.toy()
	_tray.material_override = tm
	add_child(_tray)
	add_child(_zone_root)
	add_child(crowd)
	_arrow.mesh = MeshKit.arrow()
	_arrow.material_override = Art.toy()
	_arrow.hide()
	add_child(_arrow)
	_bubble.material_override = Art.toy()
	_bubble.scale = Vector3.ONE * .001
	add_child(_bubble)
	_fit_camera()


## Podium onder de knoppen, kaartenbak tegen de onderrand, de rest ertussen.
func _fit_camera() -> void:
	var screen := get_viewport().get_visible_rect().size
	var aspect := screen.x / screen.y
	var width := maxf(10.6, 22.9 * aspect)
	var height := width / aspect
	_view = Vector2(width, height)
	var pitch := deg_to_rad(52.0)
	var dist := width / 2.0 / tan(deg_to_rad(camera.fov / 2.0))
	var top := 11.6 * sin(pitch) + 4.3 * cos(pitch)      # bovenkant van de podiumboog
	var bottom := -4.7 * sin(pitch)                      # onderkant van de rij
	var hud := 170.0 / screen.x * width
	var slack := maxf(0.0, height - hud - TRAY - (top - bottom))
	var middle := -(top + hud + slack * .5 - height / 2.0) / sin(pitch)
	camera.transform = Transform3D(Basis(Vector3.RIGHT, -pitch), Vector3(0, sin(pitch), cos(pitch)) * dist + Vector3(0, 0, middle))
	_cam_home = camera.position
	crowd.max_x = width / 2.0 + 1.2
	_tray_dist = dist * .72
	var w := minf(width - .5, 11.4)
	_tray.mesh = MeshKit.new().use(MeshKit.Mat.FIXED, Color("4b3a86")).prism(Palette.round_rect(w + .24, TRAY + 1.24, .74), .1, .05) \
		.use(MeshKit.Mat.FIXED, Color("6a55b4")).prism(Palette.round_rect(w, TRAY + 1.0, .62), .16, .05).build()
	_tray.transform = _on_screen(Vector2(0, (TRAY - 1.0) / 2.0), -1.1)
	if level != null:
		for c in _stacks.size():
			_place_stack(c, false)


## Plek vlak voor de camera. at.x vanaf het midden, at.y vanaf de onderrand van het scherm.
func _on_screen(at: Vector2, toward := 0.0) -> Transform3D:
	var k := _tray_dist / (_view.x / 2.0 / tan(deg_to_rad(camera.fov / 2.0)))
	var b := camera.basis
	var p := _cam_home + b * (Vector3(at.x, at.y - _view.y / 2.0, toward) * k + Vector3(0, 0, -_tray_dist))
	return Transform3D(b.scaled_local(Vector3.ONE * k), p)


func load_level(data: LevelData) -> void:
	level = data
	state = GameState.new(data)
	solver = Solver.new(data)
	_timeline.clear()
	_steps.clear()
	for n in _zone_root.get_children():
		n.queue_free()
	_stacks.clear()
	_more.clear()
	for g in _gates:
		g.close()
		g.set_warn(0.0)
	_logical = []
	_logical.resize(data.spots)
	_shown = _logical.duplicate()
	_coming = _logical.map(func(_n: Variant) -> Array: return [])
	_seated = 0
	_landed = 0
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
			v.hide()
			views.append(v)
		_stacks.append(views)
		_more.append(_make_more())
		_place_stack(c, true)
	_stage.reset()
	_make_field(data.queue.size(), data.id)
	crowd.fill(data.queue, data.id)
	progress.emit(0, data.queue.size())
	accept_input = true


## Dansplekken in rijen, de voorste rij eerst en elke rij vanuit het midden.
func _make_field(count: int, seed_value: int) -> void:
	_field.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var rows := ceili(count / 9.5)
	var dz := minf(1.0, FIELD.size.y / maxf(rows - 1, 1))
	for row in rows:
		var n := 10 - row % 2
		var line: Array[Vector3] = []
		for i in n:
			line.append(Vector3((i - (n - 1) / 2.0) * FIELD.size.x / 9.0 + rng.randf_range(-.1, .1), Art.GROUND_Y,
				FIELD.position.y + row * dz + rng.randf_range(-.06, .06)))
		line.sort_custom(func(a: Vector3, b: Vector3) -> bool: return absf(a.x) < absf(b.x))
		_field.append_array(line)


## Schaal van een kaart in de bak en afstand tussen de kolommen.
func _card_gap() -> float:
	return minf(3.45, (minf(_view.x, 11.9) - .9) / level.columns.size())


func _card_at(col: int, depth: int) -> Vector2:
	var x := (col - (level.columns.size() - 1) / 2.0) * _card_gap()
	return Vector2(x, TRAY - 1.27 - depth * .8)


func _place_stack(col: int, fresh: bool) -> void:
	var cards: Array = _stacks[col]
	var fit := _card_gap() / 2.72
	for i in cards.size():
		var v: ZoneView = cards[i]
		if i >= VISIBLE_DEPTH:
			v.hide()
			continue
		var spot := _on_screen(_card_at(col, i), -.34 * i)
		var k := spot.basis.get_scale().x * fit * (1.0 - .05 * i)
		var new_here := not v.visible
		v.show()
		v.queue_at(spot.orthonormalized(), k, i, .06 * col + .06 * i if fresh else .03 + .04 * i, new_here)
	var hidden := maxi(0, cards.size() - VISIBLE_DEPTH)
	var label := _more[col]
	label.visible = hidden > 0
	if hidden > 0:
		var at := _on_screen(Vector2(_card_at(col, 0).x, .5), .2)
		label.transform = at
		if label.text != "+%d" % hidden:
			label.text = "+%d" % hidden
			var tw := label.create_tween()
			tw.tween_property(label, "scale", at.basis.get_scale() * 1.3, .07)
			tw.tween_property(label, "scale", at.basis.get_scale(), .2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Rondje onder de stapel: zoveel kaarten komen er nog.
func _make_more() -> Label3D:
	var l := Label3D.new()
	l.font = preload("res://game/baloo2.ttf")
	l.font_size = 96
	l.pixel_size = .0062
	l.outline_size = 0
	l.modulate = Palette.INK
	l.render_priority = 2
	var pill := MeshInstance3D.new()
	pill.mesh = ZoneView.cached("pill", func() -> Mesh: return MeshKit.new().use(MeshKit.Mat.FIXED, Palette.CREAM).prism(
		Palette.round_rect(1.15, .62, .3), .1, .04).build())
	pill.material_override = Art.toy()
	pill.position.z = -.12
	l.add_child(pill)
	_zone_root.add_child(l)
	return l


func _at(time: float, what: Callable) -> void:
	var i := _timeline.size()
	while i > 0 and _timeline[i - 1][0] > time:
		i -= 1
	_timeline.insert(i, [time, what])


## Een tik op het scherm. Geeft terug of er een kaart geraakt is.
func tap(screen: Vector2) -> bool:
	if not accept_input:
		return false
	var full := get_viewport().get_visible_rect().size
	var at := Vector2(screen.x - full.x / 2.0, full.y - screen.y) * _view.x / full.x
	if at.y > TRAY + .5:
		return false
	var col := roundi(at.x / _card_gap() + (_stacks.size() - 1) / 2.0)
	if col < 0 or col >= _stacks.size() or _stacks[col].is_empty():
		return false
	var depth := maxi(0, ceili((_card_at(col, 0).y - .95 - at.y) / .8))
	if depth == 0 or _stacks[col].size() <= depth:
		choose(col)
	else:
		# Een kaart eronder kan nog niet: laat zien dat de voorste eerst moet.
		_stacks[col][mini(depth, VISIBLE_DEPTH - 1)].refuse()
		_stacks[col][0].refuse()
	return true


func choose(col: int) -> void:
	if not accept_input or not state.can_play(col):
		return
	_last_tap = now
	_arrow.hide()
	# Liefst een poortje dat ook in beeld al vrij is, het dichtst bij de kolom.
	var from := _card_at(col, 0)
	var spot := -1
	var best := INF
	for s in level.spots:
		if _logical[s] != null:
			continue
		var cost: float = absf(_gates[s].position.x - from.x) + (0.0 if _shown[s] == null else 50.0) + 50.0 * _coming[s].size()
		if cost < best:
			best = cost
			spot = s
	var zone: ZoneView = _stacks[col].pop_front()
	_logical[spot] = zone
	for e: Array in state.play(col, spot):
		match e[0]:
			GameState.Ev.ENTER:
				_steps.append([e[1], _logical[e[2]]])
			GameState.Ev.FULL:
				_logical[e[2]] = null
			GameState.Ev.STUCK:
				_steps.append([-1, zone])
				accept_input = false
	if state.is_won():
		accept_input = false
	zone.press()
	# Is het poortje in beeld nog bezet, dan wacht de kaart tot het vrijkomt.
	_coming[spot].append(zone)
	_place_next(spot)
	_place_stack(col, false)


func _place_next(spot: int) -> void:
	if _shown[spot] != null or _coming[spot].is_empty():
		return
	var zone: ZoneView = _coming[spot].pop_front()
	_shown[spot] = zone
	zone.left.connect(func() -> void:
		_shown[spot] = null
		_place_next(spot))
	zone.fly_to(_gates[spot])


## Laat de volgende persoon uit de rij gaan zodra zijn poortje openstaat.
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
		var x := zone.gate_x
		p.travel(p.pos + Vector3(0, 0, -.9), Vector3(x, 0, GATE_Z + 1.3), Vector3(x, Art.GROUND_Y, GATE_Z), 0.0, 15.0, .75, .0,
			_pass.bind(p, zone))


## Door het poortje: tel af en ren door naar een plek op het veld.
func _pass(p: Person, zone: ZoneView) -> void:
	p.spot = _field[_seated]
	_seated += 1
	progress.emit(_seated, level.queue.size())
	_stage.set_energy(_seated / float(level.queue.size()))
	zone.pass_one()
	p.want_size = Person.FIELD_SIZE
	p.travel(p.pos + Vector3(0, 0, -1.2), p.spot + Vector3(0, 0, 1.2), p.spot, .5, 13.0, .0, .75, _land.bind(p))
	if zone.is_full():
		zone.finish()
		_confetti(Vector3(zone.gate_x, 1.6, GATE_Z), 1.15, 16)
		# Iedereen op het veld springt even mee.
		_cheer(1.0)
		_at(now + .9, func() -> void:
			if not _over:
				_cheer(.45))


func _land(p: Person) -> void:
	_landed += 1
	p.want_cheer = 1.0
	_at(now + .7, func() -> void:
		if not _over:
			p.want_cheer = .45)
	if _landed == level.queue.size() and not _over:
		_over = true
		_finale()


func _cheer(amount: float) -> void:
	for p in crowd.people:
		if p.mode == Person.Mode.STAND:
			p.want_cheer = amount


## Iedereen binnen: de show barst los.
func _finale() -> void:
	_cheer(1.0)
	for i in 5:
		var at := Vector3([-3.4, 3.4, 0.0, -2.0, 2.0][i], 1.4, ShowStage.AT.z + 1.2)
		_at(now + .13 * i, _confetti.bind(at, .5, 22))
	_at(now + 1.15, finished.emit.bind(true))


## Alle poortjes bezet en de voorste past nergens: hij stampvoet, de borden schudden nee.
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


func _confetti(at: Vector3, wide: float, amount: int) -> void:
	for side: float in [-1.0, 1.0]:
		var p := CPUParticles3D.new()
		p.mesh = ZoneView.cached("flake", _flake)
		p.one_shot = true
		p.explosiveness = .95
		p.amount = amount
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
		p.position = at + Vector3(wide * side, 0, 0)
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
	_update_bubble(delta)
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta * 2.5)
		camera.position = _cam_home + camera.basis.x * sin(now * 50.0) * .13 * _shake * _shake


## Nog maar één poortje vrij? Dan klopt dat rood: hier moet je goed kiezen.
func _update_spots(delta: float) -> void:
	var last := accept_input and state.free_spots() == 1 and _steps.is_empty()
	var want := 1.0 if last or (_over and state.lost) else 0.0
	if want == 0.0 and _warn < .01:
		return
	_warn = lerpf(_warn, want, 1.0 - exp(-8.0 * delta))
	for i in _gates.size():
		var here := _logical[i] == null if not _over else state.lost
		_gates[i].set_warn(_warn * (.55 + .35 * sin(now * 7.0)) if here else 0.0)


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
		_hint_col = pick
		_arrow.show()
	var grow := minf(1.0, (now - _last_tap - .9) * 5.0 + .01)
	var at := _on_screen(_card_at(_hint_col, 0) + Vector2(0, 1.75 + absf(sin(now * 4.2)) * .4), 1.0)
	_arrow.transform = Transform3D(at.basis.scaled_local(Vector3.ONE * grow), at.origin)


## Staat de rij stil, dan zegt de voorste met een wolkje welke kaart hij zoekt.
func _update_bubble(delta: float) -> void:
	var waiting := accept_input and _steps.is_empty() and state.head < level.queue.size() \
		and now - _last_tap > .5 and crowd.head == state.head
	if waiting:
		var kind := level.queue[state.head]
		_bubble.mesh = ZoneView.cached("bubble%d" % kind, _make_bubble.bind(kind))
		(_bubble.material_override as ShaderMaterial).set_shader_parameter("tint", Palette.KINDS[kind])
		_bubble.position = crowd.people[crowd.head].pos + Vector3(-.95, 1.75 + sin(now * 2.6) * .05, 0)
	_bubble_speed += (((1.0 if waiting else 0.0) - _bubble_size) * 320.0 - _bubble_speed * 21.0) * minf(delta, .02)
	_bubble_size += _bubble_speed * minf(delta, .02)
	_bubble.visible = _bubble_size > .02
	_bubble.scale = Vector3.ONE * maxf(_bubble_size, .001)


static func _make_bubble(kind: int) -> Mesh:
	var k := MeshKit.new()
	var tail := PackedVector2Array([Vector2(.2, -.3), Vector2(.78, -.5), Vector2(.42, .05)])
	k.use(MeshKit.Mat.FIXED, Color.WHITE).prism(Palette.round_rect(1.15, 1.0, .42), .12, .05, MeshKit.tilted(Vector3.ZERO, 38))
	k.prism(tail, .1, .03, MeshKit.tilted(Vector3.ZERO, 38))
	k.use(MeshKit.Mat.TINT).prism(Palette.shape(kind), .5, .1, MeshKit.tilted(Vector3.ZERO, 38, .36))
	return k.build()
