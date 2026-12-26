shader_type spatial;
// Eigen goedkope belichting per hoekpunt: geen lampen of schaduwberekening nodig.
render_mode unshaded, skip_vertex_transform;

uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 ground : source_color = vec3(0.8, 0.94, 0.76);
uniform float fade = 0.0;   // 0 = helder, 1 = opgegaan in de grond
uniform float glow = 0.0;   // lampjes
uniform float flash = 0.0;

const vec3 LIGHT_DIR = vec3(-0.36, 0.78, 0.51);

void vertex() {
	int mat = int(UV.y + 0.5);
	vec3 base = COLOR.rgb;
	if (mat == 1) base = tint;
	else if (mat == 4) base = mix(tint, vec3(1.0, 0.96, 0.88), 0.72);
	vec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float l = smoothstep(0.1, 0.95, dot(n, LIGHT_DIR) * 0.5 + 0.5);
	vec3 lit = base * mix(vec3(0.5, 0.42, 0.68), vec3(1.06), l);
	if (mat == 3) {
		float on = 0.5 + 0.5 * sin(TIME * 9.0 + VERTEX.x * 9.0);
		lit = mix(vec3(1.0, 0.86, 0.6), mix(vec3(1.0, 0.62, 0.15), vec3(1.0, 1.0, 0.85), on), glow);
	}
	lit = mix(lit, ground, fade);
	COLOR.rgb = lit + flash;
	VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	NORMAL = (MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	ALBEDO = COLOR.rgb;
}
