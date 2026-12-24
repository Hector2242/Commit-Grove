shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;
// Rain far off is not drops any more but gray curtains that the wind drags across the valley. They
// hang at three depths, and between them the firs and the cliff come and go.
#include "res://world/shaders/daylight.gdshaderinc"
#include "res://world/shaders/noise.gdshaderinc"
global uniform float world_time;
global uniform vec2 wind_direction;
uniform float amount = 0.0;
uniform float gale = 0.0;

varying vec2 place;
varying flat float back;

void vertex() {
	back = INSTANCE_ID == 0 ? -24.0 : (INSTANCE_ID == 1 ? -12.8 : -3.0);
	float half_width = (30.65 - back) * 0.62 * max(1.0, VIEWPORT_SIZE.x / VIEWPORT_SIZE.y / 1.7778);
	place = vec2(VERTEX.x * 2.0 * half_width, mix(-0.8, 18.0, VERTEX.y + 0.5));
	POSITION = amount > 0.01 ? PROJECTION_MATRIX * VIEW_MATRIX * vec4(place, back, 1.0) : vec4(2.0, 2.0, 2.0, 1.0);
}

void fragment() {
	float t = world_time;
	// Slanted like the drops, and carried the same way.
	float downwind = wind_direction.x;
	float across = place.x + place.y * downwind * (0.10 + 0.41 * gale) + back * 3.7;
	float band = 0.62 * value_noise(vec2(across * 0.125 - t * downwind * (0.34 + 0.52 * gale), back)) + 0.38 * value_noise(vec2(across * 0.36 - t * downwind * (0.62 + 0.85 * gale), back + 9.0));
	// Thicker here and thinner there on the way down, with soft sides. An even, straight one would pass
	// for a sunbeam.
	float uneven = value_noise(vec2(across * 0.21 + 40.0, place.y * 0.17 + t * 0.34 + back));
	float sheet = smoothstep(0.38, 0.92, band * (0.62 + 0.72 * uneven));
	// Inside a curtain finer threads run down it, faster than the eye can follow one of them.
	float thread = 0.6 * value_noise(vec2(across * 2.4, place.y * 0.20 + t * 4.4)) + 0.4 * value_noise(vec2(across * 6.1, place.y * 0.30 + t * 6.6));
	float ends = smoothstep(-0.8, 1.8, place.y) * smoothstep(18.0, 10.0, place.y);
	// Darker than the cloud it hangs from.
	ALBEDO = mix(vec3(0.13,0.18,0.28), vec3(0.330,0.395,0.465), grove_phase.x) + vec3(0.42) * grove_weather.w;
	ALPHA = amount * sheet * (0.16 + 0.17 * smoothstep(0.34, 0.76, thread)) * ends * (0.75 + 0.45 * gale) * (back > -5.0 ? 0.45 : 1.0);
}
