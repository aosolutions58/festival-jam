class_name Art
extends RefCounted
## Toegang tot de modellen uit Blender (art/build_art.py).

const GROUND_Y := 0.085

static var _meshes := {}


static func mesh(name: String) -> Mesh:
	if _meshes.is_empty():
		for scene: PackedScene in [preload("res://game/art/people.glb"), preload("res://game/art/stages.glb"),
				preload("res://game/art/decor.glb"), preload("res://game/art/fest.glb")]:
			var root := scene.instantiate()
			for node in root.find_children("*", "MeshInstance3D", true, false):
				_meshes[String(node.name)] = (node as MeshInstance3D).mesh
			root.free()
	return _meshes[name]


static func toy(tint := Color.WHITE) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://game/toy.gdshader")
	m.set_shader_parameter("light", preload("res://game/art/light.png"))
	m.set_shader_parameter("tint", tint)
	return m


static func shadow(texture: Texture2D, size: float) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.mesh = shadow_mesh(size)
	out.material_override = shadow_material(texture)
	return out


static func shadow_mesh(size: float) -> PlaneMesh:
	var quad := PlaneMesh.new()
	quad.size = Vector2(size, size)
	return quad


static func shadow_material(texture: Texture2D) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://game/shadow.gdshader")
	m.set_shader_parameter("shape", texture)
	return m
