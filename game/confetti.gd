class_name Confetti
extends Node3D
## Vaste voorraad confettikanonnen: vooraf gemaakt, zodat een knal nooit hapert.

var _pool: Array[CPUParticles3D] = []
var _next := 0


func _ready() -> void:
	var flake := QuadMesh.new()
	flake.size = Vector2(.24, .15)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	flake.material = m
	var g := Gradient.new()
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	g.offsets = PackedFloat32Array([0, .17, .34, .5, .67, .84])
	g.colors = PackedColorArray(Palette.KINDS)
	var c := Curve.new()
	c.add_point(Vector2(0, 1))
	c.add_point(Vector2(.75, 1))
	c.add_point(Vector2(1, 0))
	for i in 8:
		var p := CPUParticles3D.new()
		p.mesh = flake
		p.emitting = false
		p.one_shot = true
		p.explosiveness = .95
		p.amount = 22
		p.lifetime = 1.4
		p.spread = 30.0
		p.direction = Vector3(0, 1, .25)
		p.initial_velocity_min = 7.0
		p.initial_velocity_max = 13.0
		p.gravity = Vector3(0, -14, 0)
		p.particle_flag_rotate_y = true
		p.angular_velocity_min = -500.0
		p.angular_velocity_max = 500.0
		p.angle_max = 360.0
		p.color_initial_ramp = g
		p.scale_amount_curve = c
		add_child(p)
		_pool.append(p)


func burst(at: Vector3) -> void:
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.position = at
	p.restart()
