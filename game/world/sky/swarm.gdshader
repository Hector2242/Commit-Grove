shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled, shadows_disabled;
// Fireflies all over the meadow. Each one wanders about its own patch of grass and glows now and
// then by itself. Every so often one of them starts and the others answer, so that a wave of short
// flashes runs through the whole valley, the way synchronous fireflies do it.
#include "res://world/shaders/dice.gdshaderinc"
global uniform float world_time;
global uniform vec4 grove_phase;
uniform float strength = 0.0;
varying float glow;

const float ROUND = 13.0;

void vertex() {
	vec3 home = MODEL_MATRIX[3].xyz;
	float own = INSTANCE_CUSTOM.r;
	float other = INSTANCE_CUSTOM.g;
	float t = world_time;
	// Two slow circles of uneven length never come round to the same path.
	vec3 roam = vec3(sin(t * (0.21 + 0.13 * own) + own * 40.0) + 0.5 * sin(t * (0.53 + 0.2 * other) + other * 31.0),
		0.42 * sin(t * (0.47 + 0.2 * other) + own * 17.0) + 0.16 * sin(t * 1.3 + other * 9.0),
		cos(t * (0.18 + 0.12 * other) + other * 25.0) + 0.5 * sin(t * (0.44 + 0.16 * own) + own * 12.0));
	vec3 at = home + roam * vec3(0.95, 0.55, 0.80);
	// A wave starts somewhere else every round and spreads from there.
	float beat = floor(t / ROUND);
	vec4 start = dice(77, int(beat));
	vec2 source = vec2(mix(-14.0, 16.0, start.x), mix(-8.0, 9.0, start.y));
	float since = t - beat * ROUND - 1.0 - 0.24 * distance(home.xz, source) - 0.16 * own;
	float flashes = 0.0;
	for (int i = 0; i < 4; i++) {
		float age = since - 0.86 * float(i);
		flashes = max(flashes, smoothstep(0.0, 0.13, age) * exp(-3.4 * max(0.0, age - 0.13)));
	}
	// In between a few keep glowing on their own account.
	float lone = smoothstep(0.55, 1.0, sin(t * (0.62 + 0.5 * other) + own * 60.0)) * step(0.62, other);
	glow = strength * max(flashes, 0.60 * lone);
	vec4 middle = VIEW_MATRIX * vec4(at, 1.0);
	middle.xy += VERTEX.xy * (0.62 + 0.22 * flashes);
	POSITION = glow > 0.01 ? PROJECTION_MATRIX * middle : vec4(2.0, 2.0, 2.0, 1.0);
}

void fragment() {
	float r = length((UV - 0.5) * 2.0);
	float core = 1.0 - smoothstep(0.10, 0.17, r);
	float halo = 1.0 - smoothstep(0.05, 1.0, r);
	ALBEDO = mix(vec3(0.78, 0.86, 0.16), vec3(1.0, 1.0, 0.74), core);
	ALPHA = (core + 0.34 * halo * halo) * glow;
}
