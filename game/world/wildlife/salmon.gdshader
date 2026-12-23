shader_type spatial;
#include "res://world/shaders/daylight.gdshaderinc"
render_mode unshaded, cull_disabled, depth_draw_always;
uniform sampler2D pattern : filter_linear_mipmap, repeat_enable;
uniform float opacity;
uniform vec4 body_up;
uniform float waterline;
varying float band;
varying float height;
uniform vec4 bite_plane;
varying float inside;

void vertex() {
	vec4 p = MODEL_MATRIX * vec4(VERTEX, 1.0);
	height = p.y;
	band = dot(p, body_up);
	inside = dot(p, bite_plane);
}

void fragment() {
	// Hide the swallowed portion even when the snout turns across the camera.
	if (inside > 0.0) discard;
	// Keep the supplied eye, gills, scale pattern and fins. Break the
	// silver sides into a dark back, a narrow iridescent line and a pale belly.
	float tone = dot(texture(pattern, UV).rgb, vec3(0.30, 0.60, 0.10));
	float light = floor(tone * 6.0) / 6.0;
	vec3 paint = mix(vec3(0.62,0.78,0.81),vec3(0.13,0.28,0.33),smoothstep(0.002,0.065,band));
	if (band < -0.046) paint = vec3(0.94,0.93,0.81);
	if (abs(band+0.021) < 0.011) paint = vec3(0.76,0.74,0.64);
	if (tone < 0.27) paint = vec3(0.105, 0.16, 0.18);
	paint *= 0.46 + light;
	if (band>0.045) paint *= vec3(0.62,0.79,0.81);
	float wet = 1.0 - smoothstep(-0.08, 0.17, height-waterline);
	ALBEDO = mix(paint, paint * vec3(0.43, 0.74, 0.76) + vec3(0.01, 0.15, 0.17), wet);
	ALBEDO *= sky_fill();
	ALPHA = opacity * (1.0 - 0.17 * wet);
}
