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
	float value = ((tint.b - 0.5) * 0.34 + (uv.y - 0.42) * 0.42 + 0.06 * brush) * strength;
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
	// Broad soft masses first. The single locks only roughen their edges.
	float light = (group * 0.52 + streak * 0.13 + fleck * 0.045) * strength;
	return base * (1.0 + light) + vec3(0.21, 0.125, 0.043) * max(light, 0.0);
}


// Winter coats are thicker, grayer and paler than summer ones. They come in with the snow.
vec3 winter_coat(vec3 paint) {
	float value = dot(paint, vec3(0.34, 0.50, 0.16));
	return mix(paint, vec3(value) * vec3(1.06, 0.99, 0.95) + 0.035, 0.62 * smoothstep(0.15, 0.9, grove_weather.z));
}

// Whoever stands among the firs stands in the same air as they do. Without it an animal on the far
// slope looks cut out and laid on top.
void distant_air(vec3 at, inout vec3 paint, inout vec3 glow) {
	float share = 0.50 * smoothstep(8.5, 24.0, -at.z);
	vec3 air = mix(vec3(0.040,0.070,0.140), vec3(0.165,0.300,0.265), grove_phase.x);
	air = mix(air, vec3(0.330,0.200,0.180) * (0.35 + 0.65 * grove_phase.x), 0.55 * max(grove_phase.y, grove_phase.z));
	air = mix(air, vec3(0.300,0.420,0.610) * (0.22 + 0.78 * grove_phase.x), 0.8 * grove_weather.z);
	air *= 1.0 - 0.30 * grove_weather.x * grove_phase.x * (1.0 - grove_weather.z);
	paint *= 1.0 - share;
	glow = mix(glow, air, share);
}

// A soft dark edge by day keeps a body apart from grass of the same brightness.
float ink(vec3 normal, vec3 view) {
	return mix(0.66, 1.0, smoothstep(0.02, 0.34, abs(dot(normal, view))));
}
