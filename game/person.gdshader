shader_type spatial;
// Alle bezoekers van één kleur in één tekenopdracht; armen en benen bewegen hier.
// INSTANCE_CUSTOM: x = fase, y = lopen, z = armen omhoog, w = huid + 8 * haar
// UV.x = lichaamsdeel (heel getal) + hoeveel het meebuigt (0 t/m 0.9)
render_mode unshaded, skip_vertex_transform;

#include "light.gdshaderinc"

uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 skins[5] : source_color;
uniform vec3 hairs[5] : source_color;

varying vec3 view_normal;

vec2 turn(vec2 v, float a) {
	float s = sin(a), c = cos(a);
	return vec2(c * v.x - s * v.y, s * v.x + c * v.y);
}

void vertex() {
	int limb = int(UV.x + 0.02);
	float bend = clamp((UV.x - float(limb)) / 0.9, 0.0, 1.0);
	int mat = int(UV.y + 0.5);
	float phase = INSTANCE_CUSTOM.x;
	float walk = INSTANCE_CUSTOM.y;
	float cheer = INSTANCE_CUSTOM.z;
	float stride = sin(TIME * 17.0 + phase);
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	if (limb == 3 || limb == 4) {
		float a = stride * walk * (limb == 3 ? 0.95 : -0.95) * bend;
		v.y -= 0.32; v.yz = turn(v.yz, a); v.y += 0.32;
		n.yz = turn(n.yz, a);
	} else if (limb == 1 || limb == 2) {
		float side = limb == 1 ? -1.0 : 1.0;
		float swing = stride * walk * side * 0.9 * bend;
		float up = cheer * (2.3 + 0.35 * sin(TIME * 13.0 + phase + side)) * bend;
		vec3 pivot = vec3(0.2 * side, 0.6, 0.0);
		v -= pivot;
		v.yz = turn(v.yz, swing); n.yz = turn(n.yz, swing);
		v.xy = turn(v.xy, up * side); n.xy = turn(n.xy, up * side);
		v += pivot;
	} else {
		// Ademen, en het hoofd deint na op de stap: samen oogt dat veel levendiger.
		float h = smoothstep(0.6, 1.3, v.y);
		v.y *= 1.0 + 0.014 * sin(TIME * 3.2 + phase);
		v.x += h * (0.05 * stride * walk + 0.02 * sin(TIME * 1.7 + phase) + 0.05 * sin(TIME * 4.7 + phase) * cheer);
		v.z -= h * 0.05 * walk;
	}
	if (mat == 1) COLOR.rgb = tint;
	else if (mat == 2) COLOR.rgb = skins[int(mod(INSTANCE_CUSTOM.w + 0.5, 8.0))];
	else if (mat == 4) COLOR.rgb = mix(tint, vec3(1.0, 0.96, 0.88), 0.72);
	else if (mat == 5) COLOR.rgb = hairs[int((INSTANCE_CUSTOM.w + 0.5) / 8.0)];
	else if (mat == 6) COLOR.rgb = tint * vec3(0.72, 0.68, 0.8);
	VERTEX = (MODELVIEW_MATRIX * vec4(v, 1.0)).xyz;
	view_normal = (MODELVIEW_MATRIX * vec4(n, 0.0)).xyz;
	NORMAL = view_normal;
}

void fragment() {
	ALBEDO = lit(COLOR.rgb, view_normal, COLOR.a, 0.3);
}
