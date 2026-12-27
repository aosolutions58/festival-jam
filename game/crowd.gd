class_name Crowd
extends Node3D
## Tekent en beweegt alle bezoekers. Eén MultiMesh per kleur plus één voor de schaduwen.

const CAPACITY := 128

var people: Array[Person] = []
var min_z := -999.0          # voorbij de bovenrand: wel bewegen, niet tekenen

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


func update(delta: float, now: float) -> void:
	# Kleine tijdstappen houden de veren stabiel, ook na een hapering.
	var steps := maxi(1, ceili(delta / 0.0125))
	var h := delta / steps
	var counts := PackedInt32Array()
	counts.resize(_meshes.size())
	var shade := 0
	for p in people:
		for n in steps:
			p.update(h, now)
		if p.pos.z < min_z:
			continue
		var n := counts[p.kind]
		if n >= CAPACITY or shade >= CAPACITY:
			continue
		var x := p.transform(now)
		_meshes[p.kind].set_instance_transform(n, x)
		_meshes[p.kind].set_instance_color(n, Color(1, 1, 1, 1.0 - p.dim))
		_meshes[p.kind].set_instance_custom_data(n, Color(p.phase, p.walk, p.cheer, p.skin))
		counts[p.kind] = n + 1
		# Schaduw blijft op de grond en krimpt als iemand springt.
		var floor_y := Art.GROUND_Y + 0.02
		var height := maxf(0.0, x.origin.y - floor_y)
		var size := maxf(0.4, 1.0 - height * 0.25) * p.size / Person.SIZE
		_shadows.set_instance_transform(shade, Transform3D(Basis.from_scale(Vector3(size, 1, size)), Vector3(p.pos.x + height * .5, floor_y, p.pos.z - height * .36)))
		shade += 1
	for k in _meshes.size():
		_meshes[k].visible_instance_count = counts[k]
	_shadows.visible_instance_count = shade
