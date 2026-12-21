shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix;
#include "res://world/shaders/palette.gdshaderinc"
#include "res://world/shaders/noise.gdshaderinc"
global uniform float world_time;

// UV.y follows travel time along the stream. The crest is zero.
// Several small arcs break up the hard edge where the stream hits the pond.
bool spray(float x, float y, float t) {
	float side = step(0.5, x);
	vec2 p = vec2(abs(x - 0.5) - 0.5, (1.0 - y) * 8.0);
	for (int i = 0; i < 7; i++) {
		float id = float(i) + side * 7.0;
		float seed = hash(vec2(id, 1.0));
		float phase = fract(t * (1.8 - seed * 0.6) + id * 0.37);
		float height = (0.12 + seed * 0.42) * 4.0 * phase * (1.0 - phase);
		float reach = phase * (0.19 + 0.42 * hash(vec2(id, 2.0)));
		vec2 delta = abs(p - vec2(reach - 0.08, height));
		if (delta.x < 0.032 && delta.y < 0.043) return true;
	}
	return false;
}

void fragment() {
	float t = floor(world_time * 12.0) / 12.0;
	float y = UV.y;
	float x = UV.x;
	float side = min(x, 1.0 - x);
	float lane = floor(x * 13.0);
	float seed = hash(vec2(lane, 0.0));
	float flow = fract(3.1 * y - t * (0.94 + seed * 0.52) + seed * 3.0);
	float flicker = hash(vec2(lane, floor(30.0 * y - 8.0 * t)));
	float fringe = 0.015 + 0.034 * flicker;
	if (side < fringe && (y < 0.92 || !spray(x, y, t))) discard;
	int shade = flow < 0.27 ? 6 : (flow < 0.7 ? 5 : 4);
	if (y < 0.0) {
		// The banks occlude this section, making the channel widen naturally.
		shade = flow < 0.21 ? 5 : 3;
		if (y < -0.10) shade = max(2, shade - 1);
	}
	if (abs(y + 0.006) < 0.024 + seed * 0.058) shade = flow < 0.65 ? 7 : 6;
	if (side < 0.13) shade = min(shade, 3);
	if (y > 0.89 && flicker < (y - 0.89) * 8.0) shade = 7;
	ALBEDO = pal(WATER, side < fringe ? 7 : shade);
	ALPHA = 0.97;
}
