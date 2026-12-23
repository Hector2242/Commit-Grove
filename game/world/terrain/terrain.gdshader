shader_type spatial;
render_mode specular_disabled;
// Paints the ground with the textures from art/textures, chosen by height and steepness:
// rock on cliffs, moss on steep banks, sand at the shore, lake bed under water,
// and grass or dry ground on flat land. Choices change only between texture pixels.
#include "res://world/shaders/pixel_light.gdshaderinc"
#include "res://world/shaders/palette.gdshaderinc"
#include "res://world/shaders/noise.gdshaderinc"
#include "res://world/shaders/triplanar.gdshaderinc"

#include "res://world/shaders/woodland.gdshaderinc"

uniform sampler2D grass_texture : filter_nearest_mipmap, repeat_enable;
uniform sampler2D shaded_grass_texture : filter_nearest_mipmap, repeat_enable;
uniform sampler2D dry_texture : filter_nearest_mipmap, repeat_enable;
uniform sampler2D sand_texture : filter_nearest_mipmap, repeat_enable;
uniform sampler2D lakebed_texture : filter_nearest_mipmap, repeat_enable;
uniform sampler2D moss_texture : filter_nearest_mipmap, repeat_enable;
uniform sampler2D rock_texture : filter_nearest_mipmap, repeat_enable;

// 0 is dry ground everywhere, 1 is grass on every flat dry spot. world.gd raises it as days are earned.
uniform float grass_cover : hint_range(0.0, 1.0) = 1.0;
// Meters covered by one copy of a texture, measured left to right. Rock uses a bigger tile
// because a cliff shows many copies of it at once.
global uniform float world_time;
uniform float snowfall = 0.;
uniform float tile_meters = 2.5;
uniform float rock_tile_meters = 3.5;
// The camera looks down at a low angle, which squashes the ground on screen. Making each tile
// this many times longer toward the viewer brings ground pixels back to roughly square.
uniform float ground_stretch = 2.0;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 normal = normalize(world_normal);
	vec2 uv = world_pos.xz / vec2(tile_meters, tile_meters * ground_stretch);
	vec2 texel = floor(uv * 32.0);
	float grain = hash(texel);
	float patches = value_noise(texel * 0.03);
	float steep = 1.0 - normal.y;
	float height = world_pos.y;
	vec3 color;
	if (steep > 0.5) {
		color = texture(rock_texture, triplanar_uv(world_pos, normal) / rock_tile_meters).rgb;
	} else if (height < 0.06) {
		color = texture(lakebed_texture, uv).rgb;
	} else if (height < 0.1 + patches * 0.28) {
		color = texture(sand_texture, uv).rgb;
	} else if (steep > 0.3) {
		color = texture(moss_texture, uv).rgb;
	} else {
		float spread = value_noise(texel * 0.011) * 0.8 + grain * 0.2;
		// Big patches switch to a second grass texture, and shift the dry texture by half a tile,
		// so the eye cannot follow one tile repeating across the meadow.
		bool other_patch = patches + grain * 0.12 > 0.56;
		vec3 grass = other_patch ? texture(shaded_grass_texture, uv + 0.5).rgb : texture(grass_texture, uv).rgb;
		vec3 dry = texture(dry_texture, other_patch ? uv + vec2(0.5, 0.25) : uv).rgb;
		// Short grass on the animal trails has fewer high-contrast flecks.
		// Keep dark hooves and shadows distinct at the native pixel scale.
		float meadow = length(world_pos.xz - vec2(clamp(world_pos.x, -4.5, 9.7), 6.94 - world_pos.x * 0.117));
		float bank = length(world_pos.xz - vec2(clamp(world_pos.x, -3.5, 2.6), -11.4));
		float short_grass = 1.0 - smoothstep(0.55, 1.85, min(meadow, bank) + 0.32 * grain);
		grass = mix(grass, pal(GRASS, 3), 0.43 * short_grass);
		color = spread < grass_cover * 1.02 ? grass : dry;
	}
	if (snowfall>0.0 && height>0.13) {
		float blanket = smoothstep(0.17,0.61,snowfall - 0.42*grain + 0.29*patches - steep);
		color = mix(color, mix(vec3(0.28,0.41,0.61),vec3(0.75,0.85,0.93),patches),blanket);
	}
	ALBEDO = color;
	if (height > 0.4) {
		// The falling water is translucent. Keep the cliff beneath it unchanged.
		float grade = smoothstep(-6.0, 0.0, world_pos.x);
		woodland(world_pos, 1.0, ALBEDO, EMISSION);
		ALBEDO = mix(color, ALBEDO, grade);
		EMISSION *= grade;
	}
	if (grove_phase.w > 0.0 && height > 0.35 && steep < 0.28 && grain > 0.986) {
		float dew = smoothstep(0.67,0.995,sin(world_time*1.73+grain*3160.0));
		EMISSION += vec3(0.65,0.83,0.91) * dew * grove_phase.w * grass_cover;
	}
	ROUGHNESS = 1.0;
}
