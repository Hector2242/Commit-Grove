shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// One small patch per paw or hoof, projected onto the same height field
// as the terrain. The contact fades as soon as the foot swings clear.
#include "res://world/shaders/daylight.gdshaderinc"
uniform sampler2D heights : filter_linear, repeat_disable;
uniform vec4 area;
uniform float emergence = 1.0;
varying float pressure;

float ground(vec2 position) {
	vec2 dim = vec2(textureSize(heights, 0));
	vec2 uv = (position - area.xy) / area.zw;
	return textureLod(heights, (uv * (dim - 1.0) + 0.5) / dim, 0.0).r;
}

void vertex() {
	vec3 foot = MODEL_MATRIX[3].xyz;
	pressure = 1.0 - smoothstep(0.01, 0.16, foot.y - ground(foot.xz));
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y = ground(p.xz) - foot.y + 0.016;
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	// Red below 1 is for a body that lies down. Its shade is dark right up to where the coat ends.
	float core = mix(0.68, 0.28, COLOR.r);
	// On snow a shadow is blue and thin. Black ovals look like holes in it.
	ALBEDO = mix(vec3(0.025, 0.016, 0.019), vec3(0.150, 0.235, 0.420) * (0.25 + 0.75 * grove_phase.x), grove_weather.z);
	ALPHA = emergence * (1.0 - smoothstep(core, 1.0, r)) * (0.19 + 0.46 * pressure) * mix(1.0, 0.72, grove_weather.z) * COLOR.a;
}
