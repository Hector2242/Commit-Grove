shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// One print in the snow. It lies on the height field, so whoever stands in front of it hides it.
#include "res://world/shaders/daylight.gdshaderinc"
uniform sampler2D heights : filter_linear, repeat_disable;
uniform vec4 area;
uniform float clock;
uniform float round_time = 1024.0;
uniform float lasts = 110.0;
uniform float cover = 0.0;
varying float left;
varying vec2 off;
varying flat float own;

float ground(vec2 position) {
	vec2 dim = vec2(textureSize(heights, 0));
	vec2 uv = (position - area.xy) / area.zw;
	return textureLod(heights, (uv * (dim - 1.0) + 0.5) / dim, 0.0).r;
}

void vertex() {
	float age = mod(clock - INSTANCE_CUSTOM.x + round_time, round_time);
	// Snow and wind fill it in, slowly at first.
	left = (1.0 - smoothstep(0.45, 1.0, age / lasts)) * INSTANCE_CUSTOM.y * smoothstep(0.2, 0.7, cover);
	own = INSTANCE_CUSTOM.x * 13.0;
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	off = p.xz - MODEL_MATRIX[3].xz;
	VERTEX.y = ground(p.xz) - MODEL_MATRIX[3].y + 0.022;
}

void fragment() {
	// Pressed by a foot and frayed by the wind, so none of them is a clean oval.
	vec2 out_there = UV * 2.0 - 1.0;
	float round_it = atan(out_there.y, out_there.x);
	float r = length(out_there) * (1.10 + 0.13 * sin(round_it * 3.0 + own) + 0.08 * sin(round_it * 5.0 - own * 2.0));
	if (r > 1.0 || left < 0.02) discard;
	// The far wall of the hole lies in shade. The rim on this side catches the light.
	float rim = smoothstep(0.55, 0.80, r) * smoothstep(0.0, 0.03, off.y);
	vec3 shade = mix(vec3(0.480,0.580,0.735), vec3(0.900,0.935,0.965), rim);
	ALBEDO = under_cloud(shade) * mix(vec3(0.330,0.390,0.590), vec3(1.0), grove_phase.x);
	ALPHA = left * mix(0.74, 0.50, rim) * (1.0 - smoothstep(0.86, 1.0, r));
}
