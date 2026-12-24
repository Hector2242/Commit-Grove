shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix;
#include "res://world/shaders/palette.gdshaderinc"
#include "res://world/shaders/daylight.gdshaderinc"
#include "res://world/water/moonwater.gdshaderinc"
#include "res://world/shaders/noise.gdshaderinc"
global uniform float world_time;

// The brook slides through its pools and runs white over the steps between them.
// Red in the vertex color marks a step, green the pool it falls into.
void fragment() {
	float t = world_time;
	float pour = COLOR.r;
	float pool = COLOR.g;
	float middle = 1.0 - abs(2.0 * UV.x - 1.0);
	// Quicker in the middle than along the stones, and quicker over a step than in a pool.
	float run = UV.y + t * mix(0.20, 0.30, smoothstep(0.0, 0.5, middle));
	vec2 lane = vec2(UV.x + 0.05 * sin(run * 5.0) * middle, run);
	float folds = value_noise(lane * vec2(5.0, 5.4));
	float strands = value_noise(lane * vec2(13.0, 7.0) + 4.0);
	float bubbles = value_noise(vec2(UV.x * 17.0, (UV.y + t * 0.34) * 17.0));
	float tone = 0.20 + 0.42 * folds + 0.16 * strands;
	tone = mix(tone, 0.50 + 0.52 * strands + 0.12 * folds, pour * 0.9);
	tone += 0.42 * pool * smoothstep(0.42, 0.72, bubbles);
	float shore = smoothstep(0.20, 0.03, middle + 0.13 * (bubbles - 0.5));
	tone = mix(tone, 0.80, shore * 0.55);
	vec3 water = mix(pal(WATER, 2) * vec3(0.92,1.06,1.10), pal(WATER, 3), smoothstep(0.22, 0.42, tone));
	water = mix(water, pal(WATER, 5), smoothstep(0.42, 0.66, tone));
	water = mix(water, vec3(0.935,0.985,0.975), smoothstep(0.66, 0.92, tone));
	// Winter takes the green out of it and lets ice grow in from the stones. Between white banks the open
	// water is dark, or nobody would find it.
	float frost = grove_weather.z;
	vec3 cold = mix(vec3(0.105,0.235,0.345), vec3(0.300,0.500,0.620), smoothstep(0.25, 0.62, tone));
	cold = mix(cold, vec3(0.860,0.930,0.965), smoothstep(0.80, 1.06, tone));
	water = mix(water, cold, 0.92 * frost);
	float rim = middle + 0.22 * (strands - 0.5) - 0.30 * frost;
	water = mix(water, vec3(0.80,0.90,0.96), step(rim, 0.0) * step(0.01, frost));
	water *= 1.0 - 0.45 * frost * step(0.0, rim) * smoothstep(0.16, 0.0, rim);
	vec3 night = moonwater(0.10 + 0.85 * tone, smoothstep(0.55, 0.95, tone) * 0.75);
	vec3 day = water * mix(vec3(1.0), vec3(1.02,0.80,0.68), grove_phase.z * 0.8);
	day += vec3(0.10,0.02,0.035) * grove_phase.y;
	ALBEDO = under_cloud(mix(night, day, grove_phase.x));
	ALPHA = mix(0.80, 0.97, max(smoothstep(0.35, 0.7, tone), smoothstep(0.0, 0.35, middle)));
}
