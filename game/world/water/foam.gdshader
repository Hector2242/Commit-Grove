shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix;
#include "res://world/shaders/palette.gdshaderinc"
#include "res://world/shaders/noise.gdshaderinc"
#include "res://world/shaders/daylight.gdshaderinc"
global uniform float world_time;

// The main impact is opaque. Short crescents of white water move out into the pool.
void fragment() {
	float t = world_time;
	vec2 p = (UV - 0.5) * 2.0;
	float radius = length(p * vec2(1.0, 1.12));
	vec2 cell = floor(p * vec2(26.0, 12.0));
	float foam = hash(cell + floor(t * 4.0));
	float swirl = radius + 0.07 * sin(8.0 * p.x + 5.0 * p.y + t * 4.0) + (foam - 0.5) * 0.14;
	float pulse = fract(t * 0.64);
	float wave = abs(radius - (0.5 + pulse * 0.47));
	if (swirl < 0.53) {
		ALBEDO = pal(WATER, swirl < 0.3 || foam > 0.45 ? 7 : 6);
		ALPHA = 0.97;
	} else if (swirl < 0.7 && foam > 0.38) {
		ALBEDO = pal(WATER, 6);
		ALPHA = 0.82;
	} else if (wave < 0.068 && p.y > -0.14 && hash(floor(p * 7.0)) > 0.22) {
		ALBEDO = pal(WATER, 6);
		ALPHA = (1.0 - pulse) * 0.85;
	} else {
		discard;
	}
	ALBEDO *= sky_fill() + (1.0-grove_phase.x) * vec3(0.164,0.195,0.16);
}
