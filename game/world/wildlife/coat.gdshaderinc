// Two scales of tapered locks, in the coat's rest space. Suppress small
// tips when a pixel spans the whole lock, especially on the far bank.
#include "res://world/shaders/noise.gdshaderinc"

uniform float emergence = 1.0;

// Fan out the guard hairs at each card tip. UV2 travels with the
// skin. Merge subpixel splits into a single tapered lock in the distance.
float strands(vec2 uv, float tone) {
	float x = uv.x + (tone - 0.5) * uv.y * 0.22;
	float taper = abs(2.0 * x - 1.0);
	float width = fwidth(uv.x);
	float split = 1.0 - smoothstep(0.09, 0.37, width);
	float barb = sin(x * 28.0 + tone * 9.0) + 0.48 * sin(x * 52.0 - tone * 17.0);
	return 1.0 - 0.55 * taper * taper - uv.y + (0.128 * barb - 0.12) * split;
}

vec3 guard_hair(vec3 base, vec4 tint, vec2 uv, float strength) {
	if (tint.a > 0.98) return base;
	float brush = sin(uv.x * 28.0 + tint.b * 9.0) * (1.0 - smoothstep(0.09, 0.33, fwidth(uv.x)));
	float value = ((tint.b - 0.5) * 0.63 + (uv.y - 0.42) * 0.48 + 0.105 * brush) * strength;
	return base * (1.0 + value) + vec3(0.125, 0.082, 0.04) * max(0.0, value);
}

float locks(vec2 uv) {
	vec2 cell = floor(uv);
	vec2 local = fract(uv);
	float tone = hash(cell);
	float tip = abs(local.x - 0.5 - (tone - 0.5) * 0.4 * local.y);
	float tuft = 1.0 - smoothstep(0.16, 0.46, tip + (1.0 - local.y) * 0.26);
	return (tone - 0.5) * (0.55 + 1.35 * tuft);
}

vec3 groom(vec3 base, vec2 p, float lay, float strength) {
	// Angle the guard hairs towards the rump. Shorter underfur shows
	// between the larger clusters at the shoulders.
	vec2 grain = vec2(p.x - lay * p.y, p.y + 0.19 * p.x);
	grain.x += 0.22 * sin(1.4 * p.y + 0.8 * p.x);
	vec2 coarse = grain * vec2(1.74, 0.98);
	float footprint = length(fwidth(coarse));
	float group = value_noise(grain * 0.57) - 0.5;
	float streak = locks(coarse) * (1.0 - smoothstep(0.6, 1.6, footprint));
	float fleck = locks(2.25 * coarse + 0.37) * (1.0 - smoothstep(0.28, 0.83, footprint));
	float light = (group * 0.37 + streak * 0.26 + fleck * 0.12) * strength;
	return base * (1.0 + light) + vec3(0.21, 0.125, 0.043) * max(light, 0.0);
}
