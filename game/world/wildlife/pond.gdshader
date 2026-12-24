shader_type spatial;
#include "res://world/shaders/daylight.gdshaderinc"
render_mode unshaded, cull_disabled, blend_mix;
#include "res://world/shaders/palette.gdshaderinc"

// The pad, its rim, veins and the spreading ring share the plane of the water.
uniform float wave = 1.0;
uniform bool flower;
uniform bool distant;
uniform float shade;
uniform float submerged;

void fragment() {
	vec2 p = (UV - 0.5) * 3.95;
	float radius = length(p * vec2(1.0, 1.11));
	float angle = atan(p.y, p.x);
	vec2 petal = p + vec2(0.64, 0.34);
	float outline = 0.36 + 0.09 * cos(5.0 * atan(petal.y, petal.x));
	if (flower && length(petal) < outline) {
		ALBEDO = length(petal) < 0.13 ? pal(ACCENT, 0) : pal(BLOSSOM, 5);
		ALPHA = 1.0;
	} else if (radius < 1.0 - 0.04 * submerged && abs(angle - 0.62) > 0.19) {
		float vein = cos(angle * 7.0);
		bool rim = radius > 0.82 - 0.03 * submerged;
		ALBEDO = mix(pal(GRASS, rim ? 2 : 4), pal(WATER, 1), 0.38);
		if (p.y < -0.35 || vein > 0.96) ALBEDO = mix(pal(GRASS, rim ? 2 : 4), pal(WATER, 2), 0.32);
		if (distant) ALBEDO = mix(ALBEDO, pal(WATER, 2), 0.52);
		if (!distant && !rim && abs(p.y - 0.07) < 0.09) ALBEDO = pal(GRASS, 5);
		// The lip of the pad dips below the surface just after contact.
		if (rim) ALBEDO = mix(ALBEDO, pal(WATER, 5), submerged * 0.54);
		ALBEDO *= 1.0 - shade * (1.0 - smoothstep(0.42, 0.77, radius));
		ALPHA = 1.0;
	} else if (wave < 1.0 && abs(radius - (1.12 + wave * 0.84)) < 0.10 && sin(5.0 * angle) > -0.45) {
		ALBEDO = pal(WATER, 6);
		ALPHA = (1.0 - wave) * 0.61;
	} else {
		discard;
	}
	// Rime takes the pads with the ice around them.
	ALBEDO = mix(ALBEDO, vec3(0.72,0.83,0.90), 0.72 * grove_weather.z);
	ALBEDO *= sky_fill();
}
