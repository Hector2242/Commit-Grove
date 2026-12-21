// Shared lighting for every lit world material. Sunlight lands in a few flat steps
// instead of a smooth gradient, the way pixel artists shade by hand.
// light_bands is a shader global: Project Settings > Globals > Shader Globals.
global uniform float light_bands;

void light() {
	float facing = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float stepped = floor(facing * ATTENUATION * light_bands + 0.5) / light_bands;
	DIFFUSE_LIGHT += stepped * LIGHT_COLOR / PI;
}
