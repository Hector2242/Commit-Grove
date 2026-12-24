shader_type spatial;
render_mode cull_disabled, specular_disabled;
// Reeds and cattails at the water's edge. They bow to the same gusts as the grass, slower and further.
#define DRIFTING_CLOUDS
#include "res://world/shaders/pixel_light.gdshaderinc"
#include "res://world/shaders/noise.gdshaderinc"
#include "res://world/plants/wind.gdshaderinc"
#include "res://world/shaders/clouds.gdshaderinc"
global uniform float world_time;
varying vec3 at;
varying float tone;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float share = UV.y;
	float own = UV.x * 6.283 + INSTANCE_CUSTOM.r * 40.0;
	float push = gust(root.xz, world_time - 0.25);
	float lean = wind_strength * (0.34 * push + (0.05 + 0.10 * push) * sin(world_time * (1.7 + 0.7 * INSTANCE_CUSTOM.g) + own));
	lean = lean / sqrt(1.0 + lean * lean);
	float tall = world.y - root.y;
	world.xz += wind_direction * lean * share * share * max(tall, 0.0);
	world.y -= abs(lean) * 0.30 * share * share * max(tall, 0.0);
	if (grove_weather.z > 0.0) world.y -= 0.28 * grove_weather.z * share * max(tall, 0.0);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
	at = world;
	tone = 0.88 + 0.24 * INSTANCE_CUSTOM.b;
	NORMAL = normalize(inverse(mat3(MODEL_MATRIX)) * normalize(vec3(0.15, 0.80, 0.55)));
}

void fragment() {
	if (CAMERA_POSITION_WORLD.y < 0.0 && at.y < 0.02) discard;
	cloud_gap = open_sky(at);
	// Dark where they stand in the water and crowd together, straw at the tips.
	vec3 paint = COLOR.rgb * tone * mix(0.62, 1.0, smoothstep(0.0, 0.55, at.y));
	ALBEDO = mix(paint, vec3(0.66, 0.73, 0.80), 0.55 * grove_weather.z);
	if (!FRONT_FACING) NORMAL = -NORMAL;
	ROUGHNESS = 1.0;
}
