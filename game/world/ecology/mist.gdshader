shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
// Soft puffs of water in the air: the cloud that hangs around the foot of the falls, and the
// sheets of mist that lie over the pond at dawn and after rain.
#include "res://world/shaders/daylight.gdshaderinc"
#include "res://world/shaders/noise.gdshaderinc"
#include "res://world/shaders/dice.gdshaderinc"
#include "res://world/plants/wind.gdshaderinc"
global uniform float world_time;
uniform bool sheets = false;
uniform float thickness = 1.0;
varying float shown;
varying vec2 own_place;

void vertex() {
	float t = world_time;
	vec4 own = dice(INSTANCE_ID, sheets ? 9001 : 8009);
	float period = sheets ? mix(26.0, 44.0, own.x) : mix(2.6, 4.8, own.x);
	float beat = t / period + own.y * 31.0;
	float u = fract(beat);
	vec4 roll = dice(INSTANCE_ID, int(floor(beat)));
	vec3 at;
	vec2 size;
	if (sheets) {
		at = vec3(mix(-11.0, 6.0, roll.x), 0.30 + 0.75 * roll.z, mix(-10.0, 1.5, roll.y));
		at.xz += wind_direction * (u - 0.5) * period * 0.13;
		size = vec2(mix(5.0, 9.0, roll.w), mix(0.8, 1.5, roll.z));
		shown = sin(3.1416 * u) * 0.30;
	} else {
		at = vec3(-8.6 + (roll.x - 0.5) * 2.7, 0.15 + 0.3 * roll.z, -11.75 + 0.8 * roll.y);
		float rise = 1.0 - (1.0 - u) * (1.0 - u);
		at.y += rise * mix(0.6, 3.3, roll.w * roll.w);
		at.x += (roll.x - 0.5) * 2.4 * rise;
		at.xz += wind_direction * u * period * (0.12 + 0.34 * wind_strength * gust(at.xz, t));
		size = vec2(mix(0.55, 2.1, rise)) * mix(0.8, 1.25, roll.z);
		shown = smoothstep(0.0, 0.16, u) * (1.0 - u) * 0.50;
	}
	shown *= thickness;
	own_place = roll.xy * 50.0;
	vec4 middle = VIEW_MATRIX * vec4(at, 1.0);
	middle.xy += VERTEX.xy * size;
	POSITION = shown > 0.004 ? PROJECTION_MATRIX * middle : vec4(2.0, 2.0, 2.0, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float soft = max(0.0, 1.0 - dot(p, p));
	float torn = value_noise(own_place + UV * (sheets ? vec2(5.0, 1.6) : vec2(2.6)) + vec2(world_time * 0.10, world_time * -0.14));
	vec3 light = mix(vec3(0.30,0.42,0.62), vec3(0.93,0.98,1.0), grove_phase.x);
	light = mix(light, vec3(1.0,0.80,0.78), grove_phase.y * 0.75);
	light = mix(light, vec3(1.0,0.76,0.58), grove_phase.z * 0.75);
	ALBEDO = light * mix(1.0, 0.82, grove_weather.x);
	ALPHA = shown * soft * soft * smoothstep(0.12, 0.72, torn + 0.25 * soft);
}
