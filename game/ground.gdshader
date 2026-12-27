shader_type spatial;
render_mode unshaded;

uniform sampler2D picture : filter_linear_mipmap, repeat_disable;

uniform vec2 area = vec2(16.0, 32.0);

varying vec2 at;

void vertex() {
	at = VERTEX.xz;
}

// Buiten het doorgerekende stuk loopt het gras door in één kleur.
void fragment() {
	vec2 uv = at / area + 0.5;
	vec2 edge = smoothstep(vec2(0.0), 0.95 / area, uv) * smoothstep(vec2(0.0), 0.95 / area, 1.0 - uv);
	ALBEDO = mix(vec3(0.302, 0.537, 0.400), texture(picture, uv).rgb, edge.x * edge.y);
}
