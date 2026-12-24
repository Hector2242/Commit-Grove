shader_type spatial;
render_mode specular_disabled;
// Snow that has blown against the wall on the goats' ledges and stays there in pillows. They swell
// up while it snows and sink again in the thaw.
#define DRIFTING_CLOUDS
#include "res://world/shaders/pixel_light.gdshaderinc"
#include "res://world/shaders/noise.gdshaderinc"
#include "res://world/shaders/stone.gdshaderinc"
#include "res://world/shaders/clouds.gdshaderinc"
varying vec3 world_pos;

void vertex() {
	float own = INSTANCE_CUSTOM.r;
	float grown = smoothstep(0.22 + 0.30 * own, 0.70 + 0.30 * own, grove_weather.z);
	// Wind has shaped every one of them a little.
	float dent = 1.0 + 0.16 * sin(VERTEX.x * 5.0 + own * 40.0) * VERTEX.y + 0.10 * sin(VERTEX.z * 7.0 + own * 17.0);
	VERTEX *= vec3(mix(0.7, 1.0, grown) * dent, grown * dent, mix(0.7, 1.0, grown));
	if (grown <= 0.001) VERTEX = vec3(0.0);
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	cloud_gap = open_sky(world_pos);
	ALBEDO = snow_paint(world_pos.xz + world_pos.y, hash(floor(world_pos.xz * 13.0)));
	EMISSION = ALBEDO * (1.0 - grove_phase.x) * vec3(0.060,0.085,0.140);
	EMISSION += ALBEDO * grove_weather.w * vec3(0.24,0.28,0.36);
	ROUGHNESS = 1.0;
}
