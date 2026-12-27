shader_type spatial;
render_mode unshaded, skip_vertex_transform, cull_disabled;

#include "light.gdshaderinc"

uniform vec3 tint : source_color = vec3(1.0);
uniform float glow = 0.0;   // lampjes
uniform float flash = 0.0;
uniform float fade = 0.0;    // bordjes achterin iets lichter

varying vec3 view_normal;
varying float lamp;

void vertex() {
	int mat = int(UV.y + 0.5);
	if (mat == 1) COLOR.rgb = tint;
	else if (mat == 4) COLOR.rgb = mix(tint, vec3(1.0, 0.96, 0.88), 0.72);
	else if (mat == 6) COLOR.rgb = tint * vec3(0.72, 0.68, 0.8);
	lamp = 0.0;
	if (mat == 3) lamp = glow * (0.55 + 0.45 * sin(TIME * 9.0 + VERTEX.x * 7.0));
	VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	view_normal = (MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	NORMAL = view_normal;
}

void fragment() {
	vec3 col = lit(COLOR.rgb, FRONT_FACING ? view_normal : -view_normal, COLOR.a, 0.38);
	col = mix(col, vec3(1.0, 0.89, 0.7), fade);
	ALBEDO = mix(col, vec3(1.0, 0.97, 0.75), lamp) + flash;
}
