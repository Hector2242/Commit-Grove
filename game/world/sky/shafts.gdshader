shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_add;
// Sunbeams between the firs, low in the morning and evening. Drifting cloud opens and closes them.
#include "res://world/shaders/daylight.gdshaderinc"
#include "res://world/shaders/noise.gdshaderinc"
#include "res://world/shaders/clouds.gdshaderinc"
global uniform float world_time;
varying vec3 at;
varying float own;

void vertex() {
	own = INSTANCE_CUSTOM.x;
	// The foot stays where it is and the top leans toward the sun.
	vec3 foot = MODEL_MATRIX[3].xyz;
	float lean = clamp(grove_orbit.x, -0.85, 0.85) * 0.95;
	float share = VERTEX.y + 0.5;
	at = foot + vec3(VERTEX.x * INSTANCE_CUSTOM.y * (1.5 + 1.5 * share) + lean * share * INSTANCE_CUSTOM.z, share * INSTANCE_CUSTOM.z, 0.0);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at, 1.0);
}

void fragment() {
	float across = pow(1.0 - pow(abs(UV.x * 2.0 - 1.0), 2.0), 1.6);
	float height = 1.0 - UV.y;
	float dust = 0.55 + 0.45 * value_noise(vec2(UV.x * 5.0 + own * 40.0, height * 3.0 - world_time * 0.06));
	float strands = 0.5 + 0.5 * value_noise(vec2(UV.x * 9.0 + own * 17.0 + world_time * 0.035, own * 5.0));
	float breathing = 0.55 + 0.45 * sin(world_time * (0.11 + 0.06 * own) + own * 30.0);
	float low_sun = max(grove_phase.y, grove_phase.z);
	float strength = grove_orbit.z * grove_orbit.w * (0.14 + 0.86 * low_sun) * (1.0 - grove_weather.x);
	vec3 tint = mix(vec3(0.95,0.93,0.72), mix(vec3(1.0,0.66,0.50), vec3(1.0,0.62,0.30), grove_phase.z), low_sun);
	float fade = smoothstep(0.0, 0.22, height) * (1.0 - smoothstep(0.62, 1.0, height));
	ALBEDO = tint * across * dust * strands * breathing * fade * strength * 0.155 * open_sky(vec3(at.x, 0.0, at.z));
	FOG = vec4(0.0);
}
