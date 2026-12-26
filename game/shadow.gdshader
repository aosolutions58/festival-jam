shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

uniform float softness = 0.75;

void fragment() {
	float d = length(UV * 2.0 - 1.0);
	ALBEDO = vec3(0.13, 0.06, 0.2);
	ALPHA = 0.3 * (1.0 - smoothstep(1.0 - softness, 1.0, d));
}
