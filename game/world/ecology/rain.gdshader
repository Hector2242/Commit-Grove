shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;
// Rain in the air and where it lands. A drop picks a new spot, speed and length every time it
// falls. Squalls cross the valley as thicker curtains, and gusts tilt the drops under them.
#include "res://world/shaders/daylight.gdshaderinc"
#include "res://world/shaders/noise.gdshaderinc"
#include "res://world/shaders/dice.gdshaderinc"
global uniform float world_time;
global uniform vec2 wind_direction;
uniform float amount = 0.0;
uniform float gale = 0.0;
// True for the small crowns where the drops hit the ground.
uniform bool landed = false;
uniform sampler2D ground_height : filter_linear, repeat_disable;
uniform vec4 ground_area;
const float TOP = 14.0;

varying float shown;
varying float age;
// 0 at the head of a drop, 1 at the end of its streak.
varying float thin;
// How blurred this drop is, and how far across it we are. The ones right in front are out of focus.
varying flat float blurred;
varying float across;
// What this one splash looks like. No two in a row are the same.
varying flat vec4 fate;

float ground_y(vec2 xz) {
	return textureLod(ground_height, (xz - ground_area.xy) / ground_area.zw, 0.0).r;
}

void vertex() {
	vec4 own = dice(INSTANCE_ID, 7919);
	float speed = mix(12.5, 19.0, own.x);
	float period = TOP / speed * mix(1.02, 1.5, own.y);
	float beat = world_time / period + own.z * 61.0;
	int turn = int(floor(beat));
	float u = fract(beat) * period / (TOP / speed);
	if (landed) turn -= 1;
	vec4 roll = dice(INSTANCE_ID, turn);
	fate = fract(roll.wxyz * vec4(1.0, 17.31, 31.73, 53.17) + own.xyzw);
	// Spread over the view, not over the map: far drops need more ground to look as dense.
	// Three kinds of rain: a few long blurred streaks right in front, the drops one can follow in
	// the middle, and fine curtains far off.
	float layer = own.w < 0.040 ? 0.0 : (own.w < 0.40 ? 1.0 : 2.0);
	blurred = 0.0;
	across = 0.0;
	float away = layer < 0.5 ? mix(4.0, 9.0, roll.y) : (layer < 1.5 ? mix(9.0, 26.0, roll.y) : mix(22.0, 47.0, roll.y));
	float half_width = away * 0.60 * max(1.0, VIEWPORT_SIZE.x / VIEWPORT_SIZE.y / 1.7778);
	vec2 spot = vec2((roll.x * 2.0 - 1.0) * half_width, 30.65 - away);
	float squall = value_noise(spot * vec2(0.085, 0.05) + world_time * vec2(0.85, 0.12));
	float push = 0.10 + gale * (0.20 + 0.42 * value_noise(spot * 0.07 + world_time * vec2(0.5, 0.0) + 9.0));
	float curtain = smoothstep(0.26, 0.74, squall);
	shown = step(roll.z, amount * (0.22 + 0.30 * gale + (0.95 + 0.4 * gale) * curtain)) * smoothstep(0.0, 0.05, amount);
	float base = max(ground_y(spot), 0.0);
	vec4 clip;
	if (landed) {
		age = fract(beat) * period / 0.24;
		if (age > 1.0 || base < 0.02 || away < 9.0) shown = 0.0;
		vec4 middle = VIEW_MATRIX * vec4(spot.x, base + 0.05, spot.y, 1.0);
		float pixel = 2.0 * -middle.z / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
		thin = 0.0;
		float size = mix(0.65, 1.45, fate.x * fate.x);
		middle.xy += VERTEX.xy * vec2(max(0.42, 9.0 * pixel), max(0.36, 7.0 * pixel)) * size + vec2(0.0, 0.13 * size);
		clip = PROJECTION_MATRIX * middle;
	} else {
		age = 0.0;
		if (u > 1.0) shown = 0.0;
		// No two fall quite the same way.
		vec3 way = normalize(vec3(wind_direction.x * push + (own.y - 0.5) * 0.17, -1.0, wind_direction.y * push));
		vec3 head = vec3(spot.x, base, spot.y) - way * (1.0 - u) * (TOP - base) / -way.y;
		float long = layer < 0.5 ? mix(0.35, 1.0, roll.w) : (layer < 1.5 ? mix(0.11, 1.45, roll.w * roll.w * roll.w) : mix(0.3, 1.2, roll.w));
		vec3 tail = head - way * long * (1.0 + 0.35 * gale);
		vec4 a = PROJECTION_MATRIX * VIEW_MATRIX * vec4(head, 1.0);
		vec4 b = PROJECTION_MATRIX * VIEW_MATRIX * vec4(tail, 1.0);
		vec2 along = normalize((b.xy / b.w - a.xy / a.w) * VIEWPORT_SIZE + vec2(0.0001, 0.0));
		// One pixel wide far away, a little more up close.
		blurred = step(layer, 0.5);
		across = VERTEX.x * 2.0;
		float wide = (layer < 0.5 ? mix(1.8, 3.4, own.y * own.y) : (layer < 1.5 && roll.w < 0.35 ? 1.5 : 1.0)) * max(1.0, VIEWPORT_SIZE.y / 720.0);
		clip = mix(a, b, VERTEX.y + 0.5);
		clip.xy += vec2(-along.y, along.x) * VERTEX.x * 2.0 * wide / VIEWPORT_SIZE * clip.w;
		float faint = layer < 0.5 ? mix(0.13, 0.27, own.x) : (layer < 1.5 ? mix(0.07, 0.46, own.z * own.z) * (roll.w < 0.35 ? 1.25 : 1.0) : (0.05 + 0.15 * curtain) * mix(0.5, 1.3, own.z));
		shown *= faint;
		thin = VERTEX.y + 0.5;
	}
	if (shown <= 0.0) clip = vec4(2.0, 2.0, 2.0, 1.0);
	POSITION = clip;
}

void fragment() {
	vec3 wet = mix(vec3(0.36,0.48,0.68), vec3(0.80,0.90,0.97), grove_phase.x);
	ALBEDO = wet + vec3(0.5) * grove_weather.w;
	ALPHA = shown * (1.0 - 0.75 * thin);
	ALPHA *= mix(1.0, (1.0 - across * across) * smoothstep(0.0, 0.12, thin), blurred);
	if (landed) {
		// Drops fly off to whichever side they like. Only a fat one opens a crown, and only some leave
		// a ring in the wet.
		vec2 p = (UV - 0.5) * 2.0;
		p.y = -p.y;
		float lean = (fate.y - 0.5) * 0.7;
		float thrown = 0.0;
		for (int k = 0; k < 4; k++) {
			vec2 toss = fract(fate.zw * vec2(7.13, 11.71) * float(k + 1) + fate.yx * float(k) * 0.37);
			if (toss.x + 0.25 * float(k) > 1.25) continue;
			float reach = (toss.x - 0.5) * 1.5 + lean;
			float hop = (1.7 + 2.6 * toss.y) * age * (1.0 - age * 1.08) - 0.80;
			thrown = max(thrown, step(max(abs(p.x - reach * age), abs(p.y - hop) * 0.8), 0.075 + 0.045 * toss.y));
		}
		float up = (p.y + 0.86) / 1.1;
		float open = 0.10 + 0.30 * age + 0.22 * up;
		float wall = step(0.62, fate.x) * step(0.0, up) * step(up, (0.30 + 0.32 * fate.z) * sin(3.1416 * min(age * 1.5, 1.0))) * step(abs(abs(p.x - lean * up) - open), 0.09);
		float round = step(0.55, fate.w) * step(abs(length(vec2(p.x, (p.y + 0.84) * 3.0)) - 0.16 - 0.62 * age), 0.11);
		ALBEDO *= vec3(0.80, 0.88, 0.94);
		ALPHA = max(max(wall, thrown) * mix(0.38, 0.74, fate.z), round * 0.30) * shown * (1.0 - age * age);
	}
}

