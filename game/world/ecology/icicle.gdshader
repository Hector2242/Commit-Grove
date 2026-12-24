shader_type spatial;
render_mode cull_disabled, specular_disabled, shadows_disabled;
// Ice under the ledges. It grows out of the lip while snow lies and draws back when the snow goes.
#include "res://world/shaders/daylight.gdshaderinc"
varying float down;
varying flat float own;

void vertex() {
	own = INSTANCE_CUSTOM.r;
	float grown = smoothstep(0.25 + 0.40 * own, 0.62 + 0.38 * own, grove_weather.z);
	down = UV.y;
	VERTEX *= vec3(mix(0.5, 1.0, grown), grown, mix(0.5, 1.0, grown)) * step(0.001, grown);
}

void fragment() {
	// Blue inside, bright along the edge and at the tip where the light comes through.
	float edge = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
	float bright = clamp(0.62 * smoothstep(0.20, 0.75, edge) + 0.42 * smoothstep(0.45, 1.0, down) + 0.16 * own, 0.0, 1.0);
	bright = floor(bright * 4.0 + 0.5) / 4.0;
	vec3 ice = mix(vec3(0.400,0.565,0.740), vec3(0.905,0.965,1.000), bright);
	ALBEDO = ice * 0.55;
	EMISSION = ice * sky_fill() * 0.52 + ice * vec3(0.10,0.13,0.17) * (0.25 + 0.75 * grove_phase.x);
	ROUGHNESS = 1.0;
}
