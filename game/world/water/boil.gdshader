shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
#include "res://world/shaders/noise.gdshaderinc"
#include "res://world/shaders/daylight.gdshaderinc"
global uniform float world_time;
// Water thrown back up where the fall lands. Every puff swells out of the pool, rolls outward,
// tears and is gone, and the next one is already behind it.
varying float age;
varying float above;
varying flat float seed;

void vertex() {
	seed = INSTANCE_CUSTOM.w;
	float beat = world_time * INSTANCE_CUSTOM.y + INSTANCE_CUSTOM.x;
	float life = fract(beat);
	float own = fract(sin(floor(beat) * 12.9898 + seed * 78.233) * 43758.5453);
	age = life;
	vec3 base = MODEL_MATRIX[3].xyz;
	vec2 out_way = normalize(vec2(INSTANCE_CUSTOM.z * 1.4 + 0.5 * (own - 0.5), 0.62));
	float push = 0.70 * (1.0 - pow(1.0 - life, 1.7)) * (0.6 + 0.7 * own);
	// Highest in the middle, where most of the water lands.
	float heap = 1.55 - 1.05 * abs(INSTANCE_CUSTOM.z);
	float size = length(MODEL_MATRIX[0].xyz) * (0.75 + 0.5 * own) * (0.34 + 0.86 * smoothstep(0.0, 0.42, life));
	vec3 at = base + vec3(out_way.x * push + (own - 0.5) * 0.5, 0.0, out_way.y * push * 0.7);
	at.y += size * 0.30 + heap * (0.40 + 1.15 * own * own) * 2.6 * life * (1.0 - 0.80 * life) * length(MODEL_MATRIX[0].xyz);
	vec4 middle = VIEW_MATRIX * vec4(at, 1.0);
	// Fresh from below it stands up like a jet. Later it is a rag of spray.
	vec2 shape = vec2(mix(0.62, 1.20, smoothstep(0.0, 0.5, life)), mix(1.45, 0.95, smoothstep(0.0, 0.6, life)));
	middle.xy += VERTEX.xy * size * shape;
	above = at.y + VERTEX.y * size * shape.y;
	POSITION = PROJECTION_MATRIX * middle;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p.y = -p.y;
	vec2 grain = p * vec2(2.3, 1.5) + seed * 17.0 - vec2(0.0, age * 1.5);
	float lumps = value_noise(grain * 1.6) * 0.50 + value_noise(grain * 3.9 + 4.0) * 0.50;
	float body = 1.0 - length(p * vec2(1.0, 1.04)) + 1.05 * (lumps - 0.5);
	// It tears from within as it ages, and its rim is never whole.
	float hold = mix(0.16, 0.92, smoothstep(0.18, 1.0, age));
	if (body < 0.10 + hold * 0.55 || lumps + 0.45 * body < hold) discard;
	// Solid only where it leaves the pool. Higher up the dark rock shows through it.
	float height = above + 0.22 * (lumps - 0.5);
	float veil = smoothstep(0.10 + hold * 0.55, 0.46 + hold * 0.55, body);
	ALPHA = mix(0.34, 0.92, veil) * (1.0 - 0.62 * smoothstep(0.30, 1.15, height)) * smoothstep(-0.02, 0.12, height) * (1.0 - 0.45 * smoothstep(0.5, 1.0, age));
	ALPHA = floor(ALPHA * 6.0 + 0.5) / 6.0;
	if (ALPHA < 0.08) discard;
	float light = 0.52 + 0.46 * p.y + 0.62 * (lumps - 0.5) + 0.18 * (1.0 - age);
	light = floor(clamp(light, 0.0, 0.999) * 5.0) / 4.0;
	vec3 day = mix(vec3(0.500,0.735,0.835), vec3(0.955,0.992,0.995), smoothstep(0.0, 0.85, light));
	day *= mix(vec3(1.0), vec3(1.02,0.830,0.700), grove_phase.z);
	day += vec3(0.120,0.030,0.045) * grove_phase.y;
	vec3 night = mix(vec3(0.060,0.115,0.225), vec3(0.235,0.345,0.520), smoothstep(0.1, 1.0, light));
	ALBEDO = under_cloud(mix(night, day, grove_phase.x));
	ALBEDO *= mix(1.0, 0.88, grove_weather.x);
}
