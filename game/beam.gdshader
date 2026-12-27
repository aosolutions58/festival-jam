shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

uniform vec3 tint : source_color = vec3(1.0);
uniform float power = 0.0;

void fragment() {
	float side = 1.0 - abs(UV.x * 2.0 - 1.0);
	ALBEDO = tint;
	ALPHA = power * 0.5 * smoothstep(0.0, 0.6, side) * pow(1.0 - UV.y, 1.4);
}
