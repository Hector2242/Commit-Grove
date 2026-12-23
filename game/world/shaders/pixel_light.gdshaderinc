// Shared lighting for every lit world material. Sunlight lands in a few flat steps
// instead of a smooth gradient, the way pixel artists shade by hand.
// light_bands is a shader global: Project Settings > Globals > Shader Globals.
#include "res://world/shaders/daylight.gdshaderinc"
global uniform float light_bands;

void light() {
	float facing = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float stepped = floor(facing * ATTENUATION * light_bands + 0.5) / light_bands;
	if (!LIGHT_IS_DIRECTIONAL) {
		stepped = (0.36 + 0.64 * facing) * ATTENUATION;
	}
	DIFFUSE_LIGHT += stepped * LIGHT_COLOR / PI;
}
