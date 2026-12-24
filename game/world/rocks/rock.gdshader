shader_type spatial;
render_mode specular_disabled;
// Rocks and cliff columns: painted stone on their faces, with turf where a face points up.
#define DRIFTING_CLOUDS
#include "res://world/shaders/pixel_light.gdshaderinc"
#include "res://world/shaders/noise.gdshaderinc"
#include "res://world/shaders/stone.gdshaderinc"
#include "res://world/shaders/turf.gdshaderinc"
#include "res://world/shaders/clouds.gdshaderinc"
#include "res://world/shaders/woodland.gdshaderinc"

// Faces pointing up more steeply than this grow moss. 1 means none, 0 means every face but walls.
uniform float moss_above : hint_range(0.0, 1.0) = 0.8;
// 1 for the goats' ledges, which are trodden bare in places.
uniform float bare_ledges = 0.0;
// How much of the valley is green yet. world.gd raises it as days are earned.
uniform float grass_cover = 1.0;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	if (CAMERA_POSITION_WORLD.y < 0.0 && world_pos.y < 0.02) discard;
	cloud_gap = open_sky(world_pos);
	// Half of the light goes by the worn, rounded shape and half by the small planes it is broken into.
	vec3 plane = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	plane *= sign(dot(plane, NORMAL));
	NORMAL = normalize(mix(NORMAL, plane, 0.55));
	vec3 normal = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	// The moon stands behind the wall and reaches only the few faces that look sideways. Lit in full,
	// each of them would seem to be a blade that sticks in the dark cliff.
	float wall = step(world_pos.z, -8.5) * smoothstep(0.8, 1.8, world_pos.y);
	cloud_gap *= 1.0 - 0.88 * (1.0 - grove_phase.x) * wall * smoothstep(0.35, 0.75, abs(normal.x)) * smoothstep(0.80, 0.45, normal.y);
	float grain = hash(floor(world_pos.xz * 9.0) + floor(world_pos.y * 9.0) * 7.0);
	// The moss edge is ragged instead of a straight line.
	float ragged = value_noise(triplanar_uv(world_pos, normal) * 4.0) * 0.65 + value_noise(triplanar_uv(world_pos, normal) * 9.0 + 5.0) * 0.35;
	float edge = moss_above + (ragged - 0.5) * 0.30;
	if (world_pos.z < -7.0 && world_pos.y > 1.4) edge = 0.955 + 0.10 * (ragged - 0.42) + bare_ledges * (0.10 * step(0.40, ragged));
	// Nothing grows on it before it grows on the ground.
	edge += 2.0 * (1.0 - smoothstep(0.02, 0.35 + 0.5 * ragged, grass_cover));
	// The boulders of the meadow keep a bare, sunlit back with moss in patches on it. Green all over,
	// they would look like holes in the ground with a rim around them.
	float meadow = step(-12.0, world_pos.z) * step(world_pos.y, 3.4);
	// Laid out as the viewer sees the boulder. On the ground plan a cushion would be drawn out into
	// a stripe, because its back is seen at a slant.
	vec2 seen = vec2(world_pos.x, 0.97 * world_pos.y - 0.24 * world_pos.z);
	float patch = value_noise(seen * vec2(1.05, 1.9) + 31.0) + 0.34 * (value_noise(seen * vec2(4.6, 6.0) + 7.0) - 0.5);
	edge += meadow * step(patch, 0.60);
	float lip = 0.0;
	if (normal.y > edge) {
		vec2 spot = mix(triplanar_uv(world_pos, normal), seen * 1.25, meadow);
		ALBEDO = mix(cushions(spot, grain) * 1.12, turf(world_pos) * 0.8, 0.30 * (1.0 - meadow));
	} else {
		ALBEDO = stone_paint_with_lips(world_pos, normal, lip);
		// Bleached by the sun, and without the iron, or the top would pass for bare earth.
		float back = meadow * smoothstep(0.45, 0.90, normal.y);
		ALBEDO = mix(ALBEDO, dot(ALBEDO, vec3(0.30, 0.50, 0.20)) * vec3(1.62, 1.64, 1.60), back);
	}
	ALBEDO = soaked(ALBEDO);
	if (grove_weather.z > 0.0) {
		// It lies on whatever faces up and finds a hold on the lit lips of the joints.
		float hold = 0.5 * value_noise(world_pos.xz * 2.1 + world_pos.y * 1.3) + 0.5 * value_noise(world_pos.xy * 3.0 + 9.0);
		float lies = smoothstep(0.0, 0.12, 1.06 * normal.y + 0.66 * grove_weather.z - 0.40 * hold - 0.88);
		lies = max(lies, 0.92 * lip * smoothstep(0.25, 0.8, grove_weather.z) * smoothstep(0.62, 0.50, hold));
		ALBEDO = mix(ALBEDO, snow_paint(world_pos.xz, hash(floor(world_pos.xz * 13.0))), lies);
	}
	// Wet stone shines where it faces the sky.
	vec3 film = sky_fill() * vec3(0.105,0.130,0.155) * grove_weather.y * (1.0 - grove_weather.z) * smoothstep(-0.1, 0.7, normal.y)
		* smoothstep(0.42, 0.75, value_noise(triplanar_uv(world_pos, normal) * vec2(3.0, 1.1) + 12.0));
	// Water and sky throw a little blue back onto the wall after dark.
	EMISSION = ALBEDO * (1.0 - grove_phase.x) * vec3(0.045,0.066,0.115) * (0.75 + 0.5 * normal.y);
	EMISSION += ALBEDO * grove_weather.w * vec3(0.24,0.28,0.36) + film;
	if (world_pos.z < -17.0) {
		// The air between here and the hills lies over their stones as well.
		vec3 far = ALBEDO * vec3(1.20,1.06,0.84);
		vec3 air;
		woodland(world_pos, 0.0, far, air);
		float share = smoothstep(-17.0, -24.0, world_pos.z);
		ALBEDO = mix(ALBEDO, far, share);
		EMISSION += air * share;
	}
	ROUGHNESS = 1.0;
}
