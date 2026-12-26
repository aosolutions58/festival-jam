shader_type spatial;
// Alle bezoekers van één kleur in één tekenopdracht; armen en benen bewegen hier.
// INSTANCE_CUSTOM: x = fase, y = lopen, z = armen omhoog, w = huidskleur
render_mode unshaded, skip_vertex_transform;

uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 skins[5] : source_color;

const vec3 LIGHT_DIR = vec3(-0.36, 0.78, 0.51);

vec2 turn(vec2 v, float a) {
	float s = sin(a), c = cos(a);
	return vec2(c * v.x - s * v.y, s * v.x + c * v.y);
}

void vertex() {
	int limb = int(UV.x + 0.5);
	int mat = int(UV.y + 0.5);
	float phase = INSTANCE_CUSTOM.x;
	float walk = INSTANCE_CUSTOM.y;
	float cheer = INSTANCE_CUSTOM.z;
	float stride = sin(TIME * 19.0 + phase);
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	if (limb == 3 || limb == 4) {
		float a = stride * walk * (limb == 3 ? 0.9 : -0.9);
		v.y -= 0.26; v.yz = turn(v.yz, a); v.y += 0.26;
		n.yz = turn(n.yz, a);
	} else if (limb > 0) {
		float side = limb == 1 ? -1.0 : 1.0;
		float swing = stride * walk * side * 0.9;
		float up = cheer * (2.35 + 0.35 * sin(TIME * 13.0 + phase + side));
		vec3 pivot = vec3(0.21 * side, 0.62, 0.0);
		v -= pivot;
		v.yz = turn(v.yz, swing); n.yz = turn(n.yz, swing);
		v.xy = turn(v.xy, up * side); n.xy = turn(n.xy, up * side);
		v += pivot;
	} else {
		// Ademen, zodat stilstaan niet doods oogt.
		v.y *= 1.0 + 0.018 * sin(TIME * 3.2 + phase);
	}
	vec3 base = COLOR.rgb;
	if (mat == 1) base = tint;
	else if (mat == 2) base = skins[int(INSTANCE_CUSTOM.w + 0.5)];
	vec3 wn = normalize((MODEL_MATRIX * vec4(n, 0.0)).xyz);
	float l = smoothstep(0.1, 0.95, dot(wn, LIGHT_DIR) * 0.5 + 0.5);
	COLOR.rgb = base * mix(vec3(0.5, 0.42, 0.68), vec3(1.08), l);
	VERTEX = (MODELVIEW_MATRIX * vec4(v, 1.0)).xyz;
	NORMAL = (MODELVIEW_MATRIX * vec4(n, 0.0)).xyz;
}

void fragment() {
	ALBEDO = COLOR.rgb;
}
