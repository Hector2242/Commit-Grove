shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
// Snowflakes. Each one starts somewhere new every time and wanders on eddies of the same wind
// that moves the trees.
#include "res://world/shaders/daylight.gdshaderinc"
#include "res://world/shaders/noise.gdshaderinc"
#include "res://world/shaders/dice.gdshaderinc"
#include "res://world/plants/wind.gdshaderinc"
global uniform float world_time;
uniform float amount = 0.0;
uniform float gale = 0.0;
const float TOP = 14.0;
varying float shown;

void vertex() {
	vec4 own = dice(INSTANCE_ID, 3571);
	float speed = mix(0.75, 1.65, own.x);
	float beat = world_time * speed / TOP + own.z * 61.0;
	float u = fract(beat);
	vec4 roll = dice(INSTANCE_ID, int(floor(beat)));
	float away = mix(6.5, 47.0, pow(roll.y, 0.85));
	float half_width = away * 0.62 * max(1.0, VIEWPORT_SIZE.x / VIEWPORT_SIZE.y / 1.7778);
	vec3 at = vec3((roll.x * 2.0 - 1.0) * half_width, TOP * (1.0 - u) - 0.4, 30.65 - away);
	float t = world_time;
	vec2 eddy = vec2(value_noise(at.xy * 0.45 + vec2(t * 0.21, own.w * 9.0)), value_noise(at.zy * 0.45 + vec2(t * 0.18, own.y * 9.0))) - 0.5;
	at.xz += eddy * 2.1 + 0.16 * vec2(sin(t * (1.1 + own.y) + own.w * 6.0), cos(t * (0.9 + own.x) + own.y * 6.0));
	at.xz += wind_direction * (0.5 - u) * TOP * (0.16 + gale * 1.1 + 0.35 * gust(at.xz, t));
	shown = step(roll.z, amount) * (0.55 + 0.45 * own.w);
	vec4 middle = VIEW_MATRIX * vec4(at, 1.0);
	float pixel = 2.0 * -middle.z / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	middle.xy += VERTEX.xy * max(0.034 + 0.034 * own.y, pixel * 1.35);
	POSITION = shown > 0.0 ? PROJECTION_MATRIX * middle : vec4(2.0, 2.0, 2.0, 1.0);
}

void fragment() {
	ALBEDO = mix(vec3(0.50,0.60,0.80), vec3(0.95,0.98,1.0), grove_phase.x);
	// Flakes near the viewer are soft and round, distant ones a single pixel.
	ALPHA = shown * smoothstep(1.0, 0.62, length(UV - 0.5) * 2.0);
}
