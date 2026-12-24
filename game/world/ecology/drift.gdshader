shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
// Small things the air carries: pollen that glitters in the sun, dandelion seeds, and leaves let
// go by the crowns. They ride the same gusts as the grass and never repeat a flight.
#include "res://world/shaders/daylight.gdshaderinc"
#include "res://world/shaders/noise.gdshaderinc"
#include "res://world/shaders/dice.gdshaderinc"
#include "res://world/plants/wind.gdshaderinc"
#include "res://world/shaders/clouds.gdshaderinc"
global uniform float world_time;
// 0 pollen, 1 seeds, 2 leaves, 3 whatever lies loose in the grass when a gust runs over it.
uniform int kind = 0;
uniform float amount = 1.0;
// Crowns that drop leaves, as x, y, z and radius, and what they drop.
uniform vec4 crowns[3];
uniform vec3 leaf_light = vec3(0.60, 0.68, 0.26);
uniform vec3 leaf_dark = vec3(0.30, 0.45, 0.17);
uniform sampler2D ground_height : filter_linear, repeat_disable;
uniform vec4 ground_area;
varying float shown;
varying float face;
varying float sort;
varying vec3 at;

void vertex() {
	vec4 own = dice(INSTANCE_ID, 104729 + kind);
	float t = world_time;
	float period = kind == 0 ? mix(9.0, 17.0, own.x) : (kind == 1 ? mix(13.0, 22.0, own.x) : mix(5.5, 10.0, own.x));
	float beat = t / period + own.z * 53.0;
	float u = fract(beat);
	float age = u * period;
	vec4 roll = dice(INSTANCE_ID, int(floor(beat)));
	vec4 more = dice(INSTANCE_ID, int(floor(beat)) + 65537);
	float size;
	face = 0.0;
	sort = 0.0;
	shown = step(more.w, amount);
	if (kind == 3) {
		// It lies somewhere until the front comes by, tumbles along behind it close to the ground and
		// drops out of the wind again two seconds later. Over snow it is loose snow that smokes.
		vec2 home = vec2(mix(-15.0, 19.5, own.x), mix(-15.0, 11.0, own.y));
		vec2 across = vec2(-wind_direction.y, wind_direction.x);
		float late = since_front(vec2(dot(home, wind_direction), dot(home, across)), t).x / SQUALL_SPEED;
		float whirl = own.z * 40.0;
		float flight = 1.5 + 0.9 * own.w;
		u = late / flight;
		at.xz = home + wind_direction * 3.7 * (1.0 - exp(-max(late, 0.0) * 1.1)) + across * 0.32 * sin(late * 3.1 + whirl);
		float ground = textureLod(ground_height, (at.xz - ground_area.xy) / ground_area.zw, 0.0).r;
		float bed = textureLod(ground_height, (home - ground_area.xy) / ground_area.zw, 0.0).r;
		at.y = max(ground, 0.0) + 0.10 + (0.35 + 0.75 * own.w) * sin(3.1416 * clamp(u, 0.0, 1.0)) * (0.75 + 0.25 * sin(late * 7.0 + whirl));
		face = sin(late * (9.0 + 5.0 * own.w) + whirl);
		shown = step(0.0, late) * step(late, flight) * smoothstep(0.0, 0.10, u) * (1.0 - smoothstep(0.75, 1.0, u)) * step(0.16, bed) * step(own.w, amount);
		sort = fract(own.z * 7.3);
		size = 0.026 + 0.022 * own.w;
	} else if (kind == 2) {
		vec4 crown = crowns[int(floor(more.x * 2.999))];
		shown *= step(0.1, crown.w);
		vec3 from = crown.xyz + (roll.xyz * 2.0 - 1.0) * crown.w * vec3(0.95, 0.35, 0.8);
		// It slides from side to side as it sinks, tipping at each turn.
		float swing = age * (2.1 + own.y);
		vec2 slide = vec2(sin(swing), 0.6 * cos(swing * 0.8 + 1.0)) * (0.30 + 0.35 * own.w);
		at = from + vec3(slide.x, -(0.72 + 0.35 * own.y) * age + 0.10 * abs(sin(swing)), slide.y);
		at.xz += wind_direction * age * (0.20 + 0.75 * wind_strength * (0.35 + 0.65 * gust(from.xz, t)));
		float rest = max(textureLod(ground_height, (at.xz - ground_area.xy) / ground_area.zw, 0.0).r, 0.0) + 0.05;
		float down = step(at.y, rest);
		at.y = max(at.y, rest);
		face = mix(sin(swing * 1.3 + own.w * 6.0), 0.4, down);
		size = 0.052 + 0.026 * own.w;
		shown *= smoothstep(0.0, 0.06, u) * (1.0 - smoothstep(0.90, 1.0, u));
	} else {
		float away = mix(5.0, 36.0, roll.y);
		float half_width = away * 0.60 * max(1.0, VIEWPORT_SIZE.x / VIEWPORT_SIZE.y / 1.7778);
		vec2 spot = vec2((roll.x * 2.0 - 1.0) * half_width, 30.65 - away);
		float ground = max(textureLod(ground_height, (spot - ground_area.xy) / ground_area.zw, 0.0).r, 0.0);
		at = vec3(spot.x, ground + 0.35 + 4.2 * roll.z * roll.z, spot.y);
		vec3 eddy = vec3(value_noise(at.xy * 0.6 + vec2(t * 0.17, own.w * 7.0)), value_noise(at.zx * 0.7 + vec2(own.y * 7.0, t * 0.21)), value_noise(at.yz * 0.6 + vec2(t * 0.15, own.x * 7.0))) - 0.5;
		at += eddy * vec3(1.6, 1.1, 1.2);
		float carried = kind == 0 ? 0.16 : 0.62;
		at.xz += wind_direction * (age - 0.5 * period) * carried * (0.45 + 0.75 * wind_strength * gust(spot, t));
		if (kind == 1) at.y += 0.35 * sin(t * 0.7 + own.w * 6.0) + 0.9 * gust(spot, t) - 0.25;
		float glitter = 0.35 + 0.65 * smoothstep(0.1, 0.9, 0.5 + 0.5 * sin(t * (1.7 + 2.0 * own.y) + own.w * 40.0));
		shown *= smoothstep(0.0, 0.12, u) * (1.0 - smoothstep(0.85, 1.0, u)) * (kind == 0 ? glitter * open_sky(at) : 0.92);
		shown *= grove_phase.x * (1.0 - grove_weather.x) * (1.0 - grove_weather.z);
		size = kind == 0 ? 0.030 + 0.022 * own.w : 0.060;
	}
	vec4 middle = VIEW_MATRIX * vec4(at, 1.0);
	float pixel = 2.0 * -middle.z / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	vec2 corner = VERTEX.xy * max(size * (kind == 2 ? 2.4 : (kind == 3 ? 1.9 : 1.0)), pixel * (kind == 1 ? 3.05 : (kind == 2 ? 2.6 : (kind == 3 ? 3.1 : 1.05))));
	if (kind == 2 || kind == 3) {
		float tilt = 0.7 * face + own.y * 6.28;
		corner *= vec2(1.0, 0.40 + 0.6 * abs(face));
		corner = mat2(vec2(cos(tilt), sin(tilt)), vec2(-sin(tilt), cos(tilt))) * corner;
	}
	middle.xy += corner;
	POSITION = shown > 0.004 ? PROJECTION_MATRIX * middle : vec4(2.0, 2.0, 2.0, 1.0);
}

void fragment() {
	vec3 warm = mix(vec3(1.0,0.97,0.80), vec3(1.0,0.80,0.52), max(grove_phase.y, grove_phase.z));
	if (kind == 2) {
		// A pointed leaf with a pale rib.
		vec2 p = UV * 2.0 - 1.0;
		float half_width = 0.66 * (1.0 - p.x * p.x) * (1.0 - 0.28 * p.x);
		if (abs(p.y) > half_width) discard;
		ALBEDO = mix(leaf_dark, leaf_light, 0.5 + 0.5 * face) * sky_fill() * (abs(p.y) < 0.09 ? 1.25 : (p.y > 0.0 ? 1.08 : 0.92));
		ALPHA = shown;
	} else if (kind == 3) {
		// Petals, straw and old leaves, a few pixels each, turning over as they go.
		vec2 p = UV * 2.0 - 1.0;
		// A petal is broad at one end, a leaf pointed at both, a straw is only a line.
		float half_width = sort < 0.20 ? 0.80 * sqrt(max(0.0, 1.0 - p.x * p.x)) * (0.72 + 0.28 * p.x) : (sort < 0.52 ? 0.34 : 0.66 * (1.0 - p.x * p.x));
		if (abs(p.y) > half_width) discard;
		vec3 loose = sort < 0.20 ? vec3(0.95,0.86,0.86) : (sort < 0.52 ? vec3(0.80,0.71,0.44) : mix(leaf_dark, leaf_light, 0.62 + 0.38 * face) * 1.12);
		loose = mix(loose, vec3(0.93,0.96,1.0), smoothstep(0.15, 0.5, grove_weather.z));
		ALBEDO = min(loose * sky_fill() * (0.98 + 0.34 * open_sky(at)) * (0.92 + 0.14 * face) * mix(0.55, 1.0, max(grove_phase.x, grove_weather.z)), vec3(1.0));
		ALPHA = shown * mix(0.94, 0.70, grove_weather.z);
	} else if (kind == 1) {
		// A tuft of white hairs with the seed hanging below it.
		vec2 p = abs(UV - 0.5) * 3.0;
		float tuft = step(p.y, 0.5) + step(p.x, 0.5);
		if (tuft < 0.5) discard;
		ALBEDO = UV.y > 0.67 ? vec3(0.45,0.36,0.26) : vec3(0.97,0.98,0.95) * mix(vec3(1.0), warm, 0.5);
		ALPHA = shown * (p.x < 0.5 && p.y < 0.5 ? 1.0 : 0.55);
	} else {
		ALBEDO = warm;
		ALPHA = shown * 0.62;
	}
}
