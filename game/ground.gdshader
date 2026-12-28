shader_type spatial;
render_mode unshaded;

uniform sampler2D picture : filter_linear_mipmap, repeat_disable;

uniform vec2 area = vec2(16.0, 32.0);
uniform vec3 grass = vec3(0.302, 0.537, 0.400);

const vec3 MEADOW = vec3(0.302, 0.537, 0.400);

varying vec2 at;

void vertex() {
	at = VERTEX.xz;
}

// Buiten het doorgerekende stuk loopt het gras door in één kleur. Op een andere plek (strand, sneeuw)
// krijgt alleen wat groen is een andere kleur; schaduwen en de weg blijven zoals ze zijn.
void fragment() {
	vec2 uv = at / area + 0.5;
	vec2 edge = smoothstep(vec2(0.0), 0.95 / area, uv) * smoothstep(vec2(0.0), 0.95 / area, 1.0 - uv);
	vec3 c = mix(MEADOW, texture(picture, uv).rgb, edge.x * edge.y);
	float green = clamp((c.g - max(c.r, c.b)) * 14.0, 0.0, 1.0);
	ALBEDO = mix(c, grass * dot(c, vec3(0.3, 0.6, 0.1)) / dot(MEADOW, vec3(0.3, 0.6, 0.1)), green);
}
