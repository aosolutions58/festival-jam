class_name Crowd
extends Node3D
## Tekent en beweegt alle bezoekers. Eén MultiMesh per kleur plus één voor de schaduwen.

const SPACING := 1.12
const VISIBLE_S := 62.0      # verder in de rij valt altijd buiten beeld
const CAPACITY := 128

var people: Array[Person] = []
var max_z := 99.0           # onder de schermrand: niet tekenen
var head := 0                # voorste in de rij, zoals nu te zien
var path := PackedVector3Array()
const PATH_STEP := 0.1

var _meshes: Array[MultiMesh] = []
var _shadows: MultiMesh


func _ready() -> void:
	var shader: Shader = preload("res://game/person.gdshader")
	for k in Palette.KINDS.size():
		var m := ShaderMaterial.new()
		m.shader = shader
		m.set_shader_parameter("tint", Palette.KINDS[k])
		m.set_shader_parameter("skins", PackedColorArray(Palette.SKIN))
		m.set_shader_parameter("hairs", PackedColorArray(Palette.HAIR))
		m.set_shader_parameter("light", preload("res://game/art/light.png"))
		_meshes.append(_multimesh(Art.mesh("person_%d" % k), m, true))
	_shadows = _multimesh(Art.shadow_mesh(2.4 * Person.SIZE),
		Art.shadow_material(preload("res://game/art/shadow_person.png")), false)


func _multimesh(mesh: Mesh, material: Material, custom: bool) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = custom
	# In de webversie zijn hoekpuntkleuren zwart als een MultiMesh geen eigen kleur heeft.
	mm.use_colors = custom
	mm.mesh = mesh
	mm.instance_count = CAPACITY
	if custom:
		for i in CAPACITY:
			mm.set_instance_color(i, Color.WHITE)
	mm.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = material
	node.custom_aabb = AABB(Vector3(-50, -5, -50), Vector3(100, 60, 100))
	add_child(node)
	return mm


## Slingerpad: van de poort recht naar beneden en dan heen en weer over de breedte.
func build_path(start: Vector3, half_width: float, row_gap: float, rows: int) -> void:
	var raw := PackedVector3Array()
	var r := row_gap / 2.0
	var z := start.z
	var x := 0.0
	raw.append(Vector3(0, 0, z))
	_arc(raw, Vector3(r, 0, z + 0.25), r, PI, PI / 2)
	z += 0.25 + r
	var side := 1.0
	for i in rows:
		x = side * (half_width - r)
		raw.append(Vector3(x, 0, z))
		if side > 0:
			_arc(raw, Vector3(x, 0, z + r), r, -PI / 2, PI / 2)
		else:
			_arc(raw, Vector3(x, 0, z + r), r, -PI / 2, -PI * 1.5)
		z += row_gap
		side = -side
	# Omzetten naar punten op gelijke afstand.
	path = PackedVector3Array([raw[0]])
	var carry := 0.0
	for i in range(1, raw.size()):
		var seg := raw[i] - raw[i - 1]
		var length := seg.length()
		var at := PATH_STEP - carry
		while at <= length:
			path.append(raw[i - 1] + seg * (at / length))
			at += PATH_STEP
		carry = length - (at - PATH_STEP)


func _arc(out: PackedVector3Array, centre: Vector3, r: float, from: float, to: float) -> void:
	for i in 13:
		var a := lerpf(from, to, i / 12.0)
		out.append(centre + Vector3(cos(a), 0, sin(a)) * r)


func path_at(s: float) -> Vector3:
	var f := clampf(s / PATH_STEP, 0.0, path.size() - 1.001)
	var i := int(f)
	return path[i].lerp(path[i + 1], f - i) + Vector3(0, Art.GROUND_Y, 0)


func fill(queue: PackedInt32Array, seed_value: int) -> void:
	people.clear()
	head = 0
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in queue.size():
		var p := Person.new()
		p.index = i
		p.kind = queue[i]
		p.skin = rng.randi_range(0, Palette.SKIN.size() - 1) + 8 * rng.randi_range(0, Palette.HAIR.size() - 1)
		p.phase = rng.randf() * TAU
		p.s = i * SPACING + 9.0      # komt aanlopen bij het begin van een level
		p.pos = path_at(p.s)
		people.append(p)


func take_head() -> Person:
	head += 1
	return people[head - 1]


func update(delta: float, now: float) -> void:
	# Kleine tijdstappen houden de veren stabiel, ook na een hapering.
	var steps := maxi(1, ceili(delta / 0.0125))
	var h := delta / steps
	for i in range(head, people.size()):
		var p := people[i]
		var target := (i - head) * SPACING
		if p.s > VISIBLE_S + 4.0 and target > VISIBLE_S + 4.0:
			p.s = target
			continue
		for n in steps:
			p.s_vel += ((target - p.s) * 300.0 - p.s_vel * 27.0) * h
			p.s_vel = clampf(p.s_vel, -28.0, 28.0)
			p.s += p.s_vel * h
		var before := p.pos
		p.pos = path_at(maxf(p.s, 0.0))
		var speed := absf(p.s_vel)
		p.walk = lerpf(p.walk, clampf(speed / 3.0, 0.0, 1.0), 1.0 - exp(-16.0 * delta))
		if speed > 0.6:
			var dir := p.pos - before
			if dir.length_squared() > 0.000001:
				# Half gedraaid: je ziet waar ze heen lopen én wie het zijn.
				p.want_yaw = atan2(dir.x, dir.z) * .5
		else:
			p.want_yaw = 0.0
	var counts := PackedInt32Array()
	counts.resize(_meshes.size())
	var shade := 0
	for p in people:
		if p.mode == Person.Mode.QUEUE and p.s > VISIBLE_S:
			continue
		if p.zone != null and p.zone.gone and p.mode == Person.Mode.STAND:
			continue
		if p.pos.z > max_z and p.mode == Person.Mode.QUEUE:
			continue
		for n in steps:
			p.update(h, now)
		var n := counts[p.kind]
		if n >= CAPACITY or shade >= CAPACITY:
			continue
		var x := p.transform(now)
		_meshes[p.kind].set_instance_transform(n, x)
		_meshes[p.kind].set_instance_custom_data(n, Color(p.phase, p.walk, p.cheer, p.skin))
		counts[p.kind] = n + 1
		# Schaduw blijft op de grond en krimpt als iemand springt.
		var seated := p.zone != null and p.mode == Person.Mode.STAND
		var floor_y := Art.DECK_Y + 0.02 if seated else Art.GROUND_Y + 0.02
		var at := p.pos
		if seated:
			at = p.zone.transform * Vector3(p.pos.x, 0, p.pos.z)
			floor_y += p.zone.position.y
		var height := maxf(0.0, x.origin.y - floor_y)
		var size := maxf(0.4, 1.0 - height * 0.25) * (p.zone.scale.x if seated else 1.0)
		_shadows.set_instance_transform(shade, Transform3D(Basis.from_scale(Vector3(size, 1, size)), Vector3(at.x + height * .5, floor_y, at.z - height * .36)))
		shade += 1
	for k in _meshes.size():
		_meshes[k].visible_instance_count = counts[k]
	_shadows.visible_instance_count = shade
