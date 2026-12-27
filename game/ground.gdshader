shader_type spatial;
render_mode unshaded;

uniform sampler2D picture : filter_linear_mipmap, repeat_disable;

varying vec2 at;

void vertex() {
	at = VERTEX.xz;
}

// Buiten het doorgerekende stuk loopt het gras door in één kleur.
void fragment() {
	vec2 uv = at / vec2(20.0, 40.0) + 0.5;
	vec2 edge = smoothstep(vec2(0.0), vec2(0.06, 0.03), uv) * smoothstep(vec2(0.0), vec2(0.06, 0.03), 1.0 - uv);
	ALBEDO = mix(vec3(0.549, 0.863, 0.502), texture(picture, uv).rgb, edge.x * edge.y);
}
