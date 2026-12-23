shader_type spatial;
render_mode cull_disabled, specular_disabled;
// Every plant: a palette texture with see-through parts cut away, the world's stepped light,
// and the shared wind. Wood and the leaves on it use the same sway, so leaves stay on their branches.
#include "res://world/shaders/pixel_light.gdshaderinc"
#include "res://world/shaders/noise.gdshaderinc"
#include "res://world/plants/wind.gdshaderinc"
#include "res://world/shaders/woodland.gdshaderinc"
global uniform float world_time;
// Bank x, z and the start time of the last growth event.
global uniform vec3 bank_gust;
varying vec3 plant_pos;

uniform sampler2D albedo_texture : filter_nearest, repeat_enable;
// Texture pixels less opaque than this are cut away.
uniform float alpha_cut : hint_range(0.0, 1.0) = 0.5;
// Height in the plant's own units where it sways fully. Below that the bend fades out toward the root.
uniform float sway_height = 6.0;
// Bend at full height, in the plant's own units.
uniform float sway = 0.08;
// Phase delay in radians. Grass uses 0, leaves and branches follow a little later.
uniform float lag = 0.5;
// Extra trembling of each leaf card, in the plant's own units.
uniform float flutter = 0.0;
// Leaf cards carry a lighting normal for the whole crown. Godot flips normals on back faces,
// which would light the far side of a crown as if it faced the sun, so this undoes the flip.
uniform bool crown_normals = false;
uniform bool oak_crown = false;

void vertex() {
	float time = world_time;
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	plant_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float share = clamp(VERTEX.y / sway_height, 0.0, 1.4);
	VERTEX += wind_axis(MODEL_MATRIX) * wind_bend(root, share, sway, lag, time);
	float age = time - bank_gust.z;
	if (sway_height < 1.0 && age >= 0.0 && age < 2.6) {
		vec2 offset = root.xz - bank_gust.xy;
		float front = (age - 1.3) * 3.0 + offset.x;
		float pulse = (1.0 - smoothstep(0.0, 1.2, abs(front))) *
			(1.0 - smoothstep(0.6, 2.8, length(offset)));
		VERTEX += wind_axis(MODEL_MATRIX) * pulse * share * wind_strength * 0.26;
	}
	if (flutter > 0.0) {
		float wobble = sin(time * 7.0 + hash(floor(VERTEX.xz * 3.0)) * 6.283);
		VERTEX.y += wind_strength * flutter * wobble * share;
	}
}

void fragment() {
	vec4 color = texture(albedo_texture, UV);
	ALBEDO = color.rgb;
	if (color.r > color.g * 1.14 && color.b > color.g * 0.8) {
		ALBEDO *= vec3(0.87, 0.83, 0.86);
	}
	woodland(plant_pos, 0.0, ALBEDO, EMISSION);
	if (oak_crown) {
		float sun = plant_pos.y - (plant_pos.x - 8.6) * -0.31 * grove_orbit.x * grove_orbit.w;
		float clusters = value_noise(plant_pos.xy * 0.9 + plant_pos.z * 0.22);
		float rim = smoothstep(5.0, 9.0, sun + clusters * 1.8);
		float detail = 0.3 + 0.7 * smoothstep(0.18, 0.63, color.g);
		vec3 edge = mix(vec3(0.061,0.145,0.225),vec3(0.29,0.277,0.025),grove_phase.x);
		edge = mix(edge,vec3(0.45,0.218,0.049),grove_phase.z);
		EMISSION += edge * rim * detail * (0.44+0.56*grove_orbit.w);
	}
	ALPHA = color.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	if (crown_normals && !FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ROUGHNESS = 1.0;
}
