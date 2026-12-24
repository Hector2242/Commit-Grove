shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// A drop of water in flight. At least one pixel large, however far away it is.
#include "res://world/shaders/daylight.gdshaderinc"
uniform float clock;
varying float left;

void vertex() {
	float age = mod(clock - INSTANCE_CUSTOM.x + 32.0, 32.0);
	vec3 at = MODEL_MATRIX[3].xyz + vec3(INSTANCE_CUSTOM.y * age, INSTANCE_CUSTOM.z * age - 4.9 * age * age, INSTANCE_CUSTOM.w * age);
	float fall = 2.0 * INSTANCE_CUSTOM.z / 9.8;
	left = 1.0 - smoothstep(fall * 0.86, fall, age);
	vec4 middle = VIEW_MATRIX * vec4(at, 1.0);
	float pixel = 2.0 * -middle.z / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float size = max(0.062 * length(MODEL_MATRIX[0].xyz), pixel * 1.05) * step(0.02, left);
	middle.xy += VERTEX.xy * size * vec2(1.0, 1.0 + 0.10 * abs(INSTANCE_CUSTOM.z - 9.8 * age));
	POSITION = PROJECTION_MATRIX * middle;
}

void fragment() {
	ALBEDO = mix(vec3(0.42,0.62,0.86), vec3(0.93,0.99,1.0), grove_phase.x) * mix(1.0, 0.8, grove_weather.x);
}
