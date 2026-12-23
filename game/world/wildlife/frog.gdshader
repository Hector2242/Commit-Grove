shader_type spatial;
render_mode specular_disabled;
#include "res://world/shaders/palette.gdshaderinc"
#include "res://world/shaders/pixel_light.gdshaderinc"

uniform float kick;
uniform bool limbs;
uniform float reach;
uniform float squash;
uniform float breath;
uniform float look;
uniform float blink;
uniform float gulp;
uniform float snap;
uniform float thrust;
varying vec3 rest;

void vertex() {
	rest = VERTEX;
	float side = abs(rest.x);
	float toes = 1.0 - smoothstep(0.04, 0.37, rest.y);
	float hind = smoothstep(0.12, 0.32, side) * (1.0 - smoothstep(0.04, 0.27, rest.z));
	float fore = smoothstep(0.12, 0.28, side) * smoothstep(0.11, 0.28, rest.z);
	// The heel follows the thigh. Toes trail behind and separate in silhouette.
	float leg = hind * toes * kick;
	VERTEX.z -= leg * 0.21;
	VERTEX.y += leg * 0.14;
	VERTEX.x *= 1.0 - leg * 0.27;
	VERTEX.z += fore * toes * (0.22 * reach - 0.16 * kick - 0.11);
	VERTEX.x *= 1.0 - 0.24 * fore * toes;
	VERTEX.y += fore * toes * (0.14 * kick - 0.09 * reach);
	// Fold the limbs under the pelvis; keep the eyes and skull full-sized.
	float body = smoothstep(0.015, 0.44, rest.y);
	VERTEX.y += body * (0.024 * breath - 0.246 * squash);
	VERTEX.x *= 1.0 + hind * (0.15 + 0.22 * squash - 0.12 * kick);
	VERTEX.z += body * (0.018 * breath - 0.127 * squash + 0.09 * kick);
	VERTEX.z += thrust * body * smoothstep(-0.34, 0.21, rest.z);
	float throat = smoothstep(0.05, 0.28, rest.z) * (1.0 - smoothstep(0.26, 0.48, rest.y));
	VERTEX.y -= throat * (0.118 * gulp + 0.075 * snap);
	VERTEX.z += throat * (0.226 * gulp + 0.031 * breath);
	VERTEX.x *= 1.0 + 0.51 * gulp * throat;
	float angle = look * smoothstep(0.17, 0.52, rest.y);
	VERTEX.xz = mat2(vec2(cos(angle), -sin(angle)), vec2(sin(angle), cos(angle))) * VERTEX.xz;
}

void fragment() {
	vec3 n = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float side = dot(n, vec3(-0.46, 0.87, 0.22));
	int band = side < -0.16 ? 0 : (side < 0.18 ? 1 : (side < 0.52 ? 2 : 3));
	vec3 coat = pal(GRASS, 3 + band);
	if (rest.y > 0.35) coat = mix(pal(GRASS, 4 + min(band, 2)), pal(ACCENT, 0), 0.13);
	if (rest.z > 0.28 && rest.y < 0.49) coat = pal(EARTH, 4 + min(band, 2));
	if (rest.z > 0.12 && rest.y < 0.405 && abs(rest.x) < 0.23)
		coat = mix(coat, pal(EARTH, 6), 0.91 * gulp);
	if (rest.z > 0.34 && abs(rest.y - 0.39) < 0.045 * snap) coat = vec3(0.46, 0.105, 0.08);
	if (rest.z < 0.15 && abs(rest.x) > 0.21) coat = pal(GRASS, 1 + band);
	// Paired dorsolateral folds keep the tucked thighs distinct from the back.
	float fold = abs(rest.x) + 0.14 * rest.z;
	if (rest.z < 0.03 && rest.y > 0.19 && fold > 0.105 && fold < 0.174)
		coat = mix(pal(GRASS, 5), pal(ACCENT, 0), 0.28);
	if (rest.y < 0.098 && abs(rest.x) > 0.12) coat = pal(FOREST, 1);
	if (rest.y > 0.018 && rest.y < 0.083 && abs(rest.x) > 0.23 && rest.z > 0.17) coat = pal(EARTH, 6);
	vec3 eye = vec3(abs(rest.x), rest.yz) - vec3(0.148, 0.636, 0.303);
	if (length(eye) < 0.126 && eye.y < 0.14 - blink * 0.20) {
		coat = eye.x + eye.z > 0.025 ? vec3(0.065, 0.095, 0.08) : pal(ACCENT, 0);
		if (eye.y > 0.088) coat = pal(ACCENT, 1);
	}
	if (limbs) {
		coat = COLOR.g > 0.5 ? pal(GRASS, 3 + min(2, band)) : pal(FOREST, 2);
		if (COLOR.b > 0.5) coat = COLOR.g > 0.5 ? pal(GRASS, 5) : pal(GRASS, 3);
		if (COLOR.r > 0.5) coat = pal(EARTH, 5);
	}
	ALBEDO = coat * 0.60;
	EMISSION = coat * 0.57 * sky_fill();
	float night = 1.0 - grove_phase.x;
	float night_rim = smoothstep(0.16,0.78, dot(NORMAL, normalize(vec3(0.32,0.91,-0.36))));
	EMISSION += night * (vec3(0.026,0.034,0.066) + vec3(0.093,0.15,0.245) * night_rim * grove_orbit.w);
}
