shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

uniform sampler2D shape : filter_linear, repeat_disable;

void fragment() {
	ALBEDO = vec3(0.24, 0.1, 0.34);
	ALPHA = texture(shape, UV).a * 0.85;
}
