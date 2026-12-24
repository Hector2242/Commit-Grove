// Shared lighting for every lit world material. Sunlight lands in a few flat steps
// instead of a smooth gradient, the way pixel artists shade by hand.
// light_bands is a shader global: Project Settings > Globals > Shader Globals.
#include "res://world/shaders/daylight.gdshaderinc"
global uniform float light_bands;
#ifdef DRIFTING_CLOUDS
varying float cloud_gap;
#endif

// How much of each step is spent easing into the next. A hard step made the whole
// pond, or one side of a rock, change color in a single frame as the sun climbed.
const float STEP_EASE = 0.17;

void light() {
	float facing = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float level = facing * ATTENUATION * light_bands;
	float stepped = (floor(level) + smoothstep(0.5 - STEP_EASE, 0.5 + STEP_EASE, fract(level))) / light_bands;
	if (!LIGHT_IS_DIRECTIONAL) {
		stepped = (0.36 + 0.64 * facing) * ATTENUATION;
	}
#ifdef DRIFTING_CLOUDS
	else {
		stepped *= mix(0.34, 1.0, cloud_gap);
	}
#endif
	DIFFUSE_LIGHT += stepped * LIGHT_COLOR / PI;
}
