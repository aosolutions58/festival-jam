// Licht dat Blender op een bol heeft uitgerekend: rgb = zacht licht, a = glans.
// Camera en zon staan vast, dus één keer opzoeken per pixel is genoeg.
uniform sampler2D light : filter_linear, repeat_disable;

vec3 lit(vec3 base, vec3 normal, float ao, float gloss) {
	vec3 n = normalize(normal);
	vec4 l = texture(light, vec2(n.x, -n.y) * 0.475 + 0.5);
	vec3 col = base * (l.rgb * 1.8 - 0.46);
	col *= mix(vec3(0.4, 0.42, 0.55), vec3(1.0), ao);
	float rim = pow(1.0 - clamp(n.z, 0.0, 1.0), 3.0);
	col += (base * 0.5 + 0.12) * rim * 0.45 * ao;
	return col + l.a * gloss;
}
