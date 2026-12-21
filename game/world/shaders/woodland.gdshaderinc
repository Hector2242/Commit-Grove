// Air between the stands softens the firs. The opening follows the slope.
// Masks live in world space, before wind deformation, so highlights stay put.
void woodland(vec3 p, float ground, inout vec3 paint, out vec3 air) {
	float firs = smoothstep(4.0, 18.0, -p.z);
	float far_air = smoothstep(15.0, 56.0, -p.z);
	float opening = 1.0 - smoothstep(4.0, 23.0, abs(p.x + p.z * 0.47 + 1.0));
	float sun = opening * smoothstep(15.0, 38.0, -p.z);
	float grass = ground * (0.66 + 0.34 * smoothstep(0.25, 0.75, value_noise(p.xz * 0.26)));
	float hill = sun * grass;
	float shadow = (1.0 - firs) * (1.0 - smoothstep(0.16, 0.54, paint.g));
	paint *= mix(vec3(1.03, 0.99, 0.98), vec3(0.44, 0.58, 0.80), firs);
	paint *= (1.0 - far_air * 0.36);
	air = firs * vec3(0.016, 0.096, 0.135) + far_air * vec3(0.09, 0.15, 0.16);
	air += sun * vec3(0.16, 0.093, 0.02) + hill * vec3(0.53, 0.35, 0.016);
	air += shadow * vec3(0.0, 0.015, 0.065);
}
