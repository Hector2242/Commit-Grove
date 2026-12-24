shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix;
#include "res://world/shaders/palette.gdshaderinc"
#include "res://world/shaders/noise.gdshaderinc"
#include "res://world/shaders/daylight.gdshaderinc"
global uniform float world_time;

// Where the fall lands. A boiling core throws tongues of white water outward. They thin into lace
// as they slide, and lake.gdshader carries the last of it across the pond.
void fragment() {
	float t = world_time;
	vec2 p = (UV - 0.5) * 2.0 * vec2(1.0, 1.12);
	// A torn outline that never holds still. The curtain is wider than it is deep, and so is its foam.
	float rag = value_noise(p * 2.6 + vec2(t * 0.21, -t * 0.17)) * 0.62 + value_noise(p * 6.1 - vec2(t * 0.33, t * 0.12)) * 0.38;
	float radius = length(p * vec2(0.92, 1.16)) + 0.52 * (rag - 0.46);
	vec2 out_way = p / max(radius, 0.02);
	// Two copies of the same pattern run outward and take turns, so it streams without stretching.
	float cover = 0.0;
	float shade = 0.0;
	float veins = 0.0;
	for (int k = 0; k < 2; k++) {
		float beat = t * 0.46 + float(k) * 0.5;
		float u = fract(beat);
		vec2 q = p - out_way * u * 0.52 + floor(beat) * vec2(3.7, 1.9) + float(k) * 11.0;
		float cells = value_noise(q * 6.5) * 0.58 + value_noise(q * 14.0 + 5.0) * 0.42;
		float weight = 1.0 - abs(u * 2.0 - 1.0);
		cover += cells * weight;
		shade += value_noise(q * 9.0 + 2.0) * weight;
		veins += (1.0 - abs(2.0 * value_noise(q * vec2(4.6, 7.2) + 20.0) - 1.0)) * weight;
	}
	float boil = 0.5 + 0.5 * value_noise(p * 7.0 + vec2(sin(t * 2.1), -t * 1.7));
	float limit = mix(0.26, 0.98, smoothstep(0.12, 0.86, radius));
	float foam = smoothstep(limit, limit + 0.20, cover + 0.34 * (1.0 - smoothstep(0.10, 0.36, radius)) * boil);
	foam *= 1.0 - smoothstep(0.82, 1.0, radius);
	// Water that has just been let go of rolls under it all, and dark gaps open and close in the white.
	foam *= smoothstep(0.40, 0.72, veins + 0.42 * (1.0 - smoothstep(0.04, 0.26, radius)));
	if (foam < 0.02) discard;
	ALPHA = foam * 0.95;
	// Heaps of it catch the light and the hollows between them stay the color of the pond.
	float heap = smoothstep(0.26, 0.78, 0.50 * shade + 0.30 * boil + 0.26 * veins);
	heap = floor(heap * 5.0 + 0.5) / 5.0;
	vec3 white = mix(vec3(0.360,0.640,0.700), vec3(0.965,0.995,0.990), heap);
	ALBEDO = white * (sky_fill() + (1.0 - grove_phase.x) * vec3(0.040,0.052,0.060));
	ALBEDO *= mix(1.0, 0.86, grove_weather.x);
}
