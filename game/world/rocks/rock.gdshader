shader_type spatial;
render_mode specular_disabled;
// Rocks and cliff columns: the painted rock texture on their faces, with moss where a face points up.
#include "res://world/shaders/pixel_light.gdshaderinc"
#include "res://world/shaders/noise.gdshaderinc"
#include "res://world/shaders/triplanar.gdshaderinc"

uniform sampler2D rock_texture : filter_nearest_mipmap, repeat_enable;
uniform sampler2D moss_texture : filter_nearest_mipmap, repeat_enable;
// Meters covered by one copy of a texture.
uniform float tile_meters = 3.5;
// Faces pointing up more steeply than this grow moss. 1 means none, 0 means every face but walls.
uniform float moss_above : hint_range(0.0, 1.0) = 0.8;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 normal = normalize(world_normal);
	vec2 uv = triplanar_uv(world_pos, normal) / tile_meters;
	// Each texture pixel gets its own threshold, so the moss edge is ragged instead of a straight line.
	float edge = moss_above + (hash(floor(uv * 32.0)) - 0.5) * 0.15;
	ALBEDO = normal.y > edge ? texture(moss_texture, uv).rgb : texture(rock_texture, uv).rgb;
	ROUGHNESS = 1.0;
}
