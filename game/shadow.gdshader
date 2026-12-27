shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

uniform sampler2D shape : filter_linear, repeat_disable;

void fragment() {
	ALBEDO = vec3(0.07, 0.09, 0.18);
	ALPHA = texture(shape, UV).a * 0.85;
}
