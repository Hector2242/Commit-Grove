shader_type spatial;
render_mode blend_mix, specular_disabled;
// The lake surface. Its color comes from how deep the water is, read from the terrain's
// height texture, so no extra render pass is needed.
#include "res://world/shaders/palette.gdshaderinc"
#include "res://world/shaders/pixel_light.gdshaderinc"
#include "res://world/shaders/noise.gdshaderinc"
global uniform float world_time;

// world.gd copies these from the Terrain node.
uniform sampler2D ground_height : filter_linear, repeat_disable;
uniform vec4 ground_area;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float ground_y(vec2 xz) {
	vec2 size = vec2(textureSize(ground_height, 0));
	vec2 uv = ((xz - ground_area.xy) / ground_area.zw * (size - 1.0) + 0.5) / size;
	return texture(ground_height, uv).r;
}

void fragment() {
	float depth = world_pos.y - ground_y(world_pos.xz);
	// Animation advances in steps, like the frames of a pixel-art animation.
	float t = floor(world_time * 6.0) / 6.0;
	vec2 cell = floor(world_pos.xz * 5.0) / 5.0;
	float ripple = sin(cell.x * 1.3 + cell.y * 0.5 + t * 1.1) + sin(cell.y * 2.1 - t * 0.8 + sin(cell.x * 0.7));
	int shade = depth < 0.3 ? 5 : (depth < 0.9 ? 4 : (depth < 1.8 ? 3 : 2));
	if (ripple > 1.6) {
		shade = min(shade + 1, 5);
	}
	if (ripple < -1.65) {
		shade = max(shade - 1, 0);
	}
	vec3 color = pal(WATER, shade);
	float foam_line = 0.08 + 0.05 * sin(t * 1.4 + cell.x * 0.9 + cell.y * 1.3);
	bool glint = hash(cell + floor(t * 1.5)) > 0.994 && depth > 0.6;
	if (depth < foam_line || glint) {
		color = pal(WATER, 6);
	}
	ALBEDO = color;
	ALPHA = depth < 0.5 ? 0.8 : 0.93;
	ROUGHNESS = 1.0;
}
