shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix;
#include "res://world/shaders/palette.gdshaderinc"
#include "res://world/shaders/noise.gdshaderinc"
#include "res://world/shaders/daylight.gdshaderinc"
#include "res://world/water/moonwater.gdshaderinc"
global uniform float world_time;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// UV.y follows travel time along the stream, so water that falls faster also streams faster here.
// The crest is zero. Three sheets slide over each other: broad folds, the ropes that twist down
// through them, and fine bright threads in front.
void fragment() {
	float t = world_time;
	float y = UV.y;
	float x = UV.x;
	float side = min(x, 1.0 - x);
	float drop = y - t * 0.40;
	// The ropes wander sideways as they fall and never quite line up again.
	float sway = (value_noise(vec2(x * 3.0, drop * 2.2)) - 0.5) * 0.16 * smoothstep(-0.05, 0.5, y);
	float lane = x + sway;
	float folds = value_noise(vec2(lane * 5.5, drop * 3.4 + 3.0));
	float ropes = value_noise(vec2(lane * 15.0, (y - t * 0.46) * 5.2));
	float threads = value_noise(vec2(lane * 37.0, (y - t * 0.54) * 9.0));
	float clots = value_noise(vec2(lane * 9.0, (y - t * 0.50) * 19.0));
	float tone = 0.40 * folds + 0.34 * ropes + 0.26 * threads;
	// It leaves the lip as a clear green curtain and turns white as the air gets into it.
	float air = smoothstep(0.02, 0.85, y);
	tone += 0.07 * air + 0.20 * smoothstep(0.58, 0.80, clots) * smoothstep(0.25, 0.8, y);
	// Gaps open between the ropes on the way down and race along with them.
	tone -= 0.30 * smoothstep(0.60, 0.80, value_noise(vec2(lane * 11.0 + 9.0, (y - t * 0.48) * 3.1))) * smoothstep(0.18, 0.55, y);
	float lip = exp(-pow((y - 0.03) * 15.0, 2.0)) * (0.55 + 0.45 * ropes);
	tone = max(tone, lip * 0.86);
	if (y < 0.0) tone *= mix(0.72, 1.0, smoothstep(-0.14, 0.0, y));
	tone = mix(tone, 1.0, smoothstep(0.90, 1.0, y + 0.10 * (clots - 0.5)) * 0.85);
	// The edges are thin and torn.
	float torn = (1.0 + 1.3 * air) * (0.012 + 0.052 * value_noise(vec2(drop * 9.0 + step(0.5, x) * 40.0, 3.0)) + 0.030 * value_noise(vec2(drop * 27.0, x * 4.0)));
	float edge = smoothstep(torn * 0.45, torn + 0.030, side);
	if (edge < 0.04) discard;
	vec3 deep = mix(pal(WATER, 2), vec3(0.330,0.600,0.720), air);
	vec3 clear = mix(pal(WATER, 4), vec3(0.560,0.800,0.870), air);
	vec3 pale = mix(pal(WATER, 5) * vec3(1.05,1.04,1.02), vec3(0.770,0.915,0.945), air);
	vec3 white = vec3(0.945,0.990,0.985);
	vec3 water = mix(deep, clear, smoothstep(0.16, 0.42, tone));
	water = mix(water, pale, smoothstep(0.42, 0.62, tone));
	water = mix(water, white, smoothstep(0.60, 0.80, tone));
	water = mix(water, white, (1.0 - edge) * 0.5);
	float frost = grove_weather.z;
	if (frost > 0.0) {
		// Winter takes the green out of it, and ice builds out from both sides.
		water = mix(water, mix(vec3(0.50,0.66,0.79), vec3(0.94,0.975,0.995), smoothstep(0.18, 0.72, tone)), 0.80 * frost);
		float reach = (0.045 + 0.17 * value_noise(vec2(step(0.5, x) * 30.0 + 2.0, y * 7.0))) * frost * smoothstep(0.0, 0.10, y);
		float rib = value_noise(vec2(x * 46.0, y * 1.4)) * 0.7 + 0.3 * value_noise(vec2(x * 90.0, y * 4.0));
		if (side < reach) water = mix(vec3(0.55,0.73,0.86), vec3(0.96,0.985,1.0), smoothstep(0.25, 0.75, rib));
	}
	float glow = smoothstep(0.3, 1.0, x + 0.12 * sin(y * 9.7 - t * 1.48));
	vec3 silver = moonwater(clamp(tone, 0.0, 1.0) * 0.95, (0.15 + 0.85 * glow) * smoothstep(0.55, 0.9, tone));
	vec3 sunlight = water * mix(vec3(1.0), vec3(1.02,0.815,0.675), grove_phase.z);
	sunlight += vec3(0.142,0.032,0.047) * grove_phase.y;
	ALBEDO = under_cloud(mix(silver, sunlight, grove_phase.x));
	ALPHA = mix(0.86, 0.985, smoothstep(0.3, 0.7, tone)) * edge * smoothstep(1.0, 0.965, y);
}
