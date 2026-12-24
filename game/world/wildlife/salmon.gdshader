shader_type spatial;
#include "res://world/shaders/daylight.gdshaderinc"
render_mode unshaded, cull_disabled, depth_draw_always;
uniform sampler2D pattern : filter_linear_mipmap, repeat_enable;
uniform float opacity;
uniform vec4 body_up;
uniform float waterline;
// 1 in the air, where the light is on its scales.
uniform float airborne = 0.0;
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
	vec3 silver = mix(vec3(0.96,0.95,0.88), vec3(0.74,0.83,0.87), smoothstep(-0.05, 0.03, band));
	silver = mix(silver, vec3(0.86,0.52,0.46), 0.55 * (1.0 - smoothstep(0.0, 0.016, abs(band - 0.004))));
	silver = mix(silver, vec3(0.20,0.34,0.40), smoothstep(0.050, 0.082, band));
	paint = mix(paint, silver * (0.62 + 0.55 * light), 0.90 * airborne);
	float wet = 1.0 - smoothstep(-0.05, 0.05, height-waterline);
	// Deeper down the water takes the color first and then the outline.
	float deep = clamp((waterline-height) / 0.62, 0.0, 1.0);
	vec3 under = mix(paint * vec3(0.36,0.62,0.66) + vec3(0.0,0.09,0.11), vec3(0.018,0.150,0.205), smoothstep(0.0, 0.8, deep));
	ALBEDO = mix(paint, under, wet) * sky_fill();
	ALPHA = opacity * mix(1.0, mix(0.80, 0.34, deep), wet);
}
