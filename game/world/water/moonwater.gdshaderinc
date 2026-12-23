// Both cascades share a moonlit palette. Depth stays blue under bright foam.
vec3 moonwater(float depth, float reflection) {
	float moon = (1.0 - grove_orbit.z) * grove_orbit.w;
	vec3 silver = mix(vec3(0.029,0.12,0.285),vec3(0.224,0.464,0.677),smoothstep(0.,1.,depth));
	return silver + moon * vec3(0.41,0.42,0.398) * reflection;
}
