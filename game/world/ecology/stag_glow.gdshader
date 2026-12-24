shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// The white stag lights the grass around its feet. The pool hugs the same
// height field as the terrain and fades with the animal.
uniform sampler2D heights : filter_linear, repeat_disable;
uniform vec4 area;
uniform float glow = 0.0;
varying vec3 at;

float ground(vec2 position) {
	vec2 dim = vec2(textureSize(heights, 0));
	vec2 uv = (position - area.xy) / area.zw;
	return textureLod(heights, (uv * (dim - 1.0) + 0.5) / dim, 0.0).r;
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y = max(ground(at.xz), 0.05) - MODEL_MATRIX[3].y + 0.05;
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	// Step the falloff on the ground's own pixel grid.
	float grain = fract(sin(dot(floor(at.xz * 9.0), vec2(12.99, 78.23))) * 43758.5);
	float light = floor(clamp(1.0 - r + 0.12 * (grain - 0.5), 0.0, 1.0) * 6.0) / 6.0;
	ALBEDO = vec3(0.17, 0.27, 0.29) * light * light * glow;
}
