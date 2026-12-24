// Atmospheric perspective and a clearing on the far side of the pond.
// Keep a separate palette for distant trees and the grassy far bank.
void woodland(vec3 p, float ground, inout vec3 paint, out vec3 air) {
	float day = grove_phase.x;
	float dawn = grove_phase.y;
	float dusk = grove_phase.z;
	float firs = smoothstep(4.0, 18.0, -p.z);
	float far_air = smoothstep(15.0, 56.0, -p.z);
	// The hill beside the falls stands close by, whatever its depth says. Without this its crest would
	// dissolve into a bright haze.
	float crest = smoothstep(2.4, 7.0, p.y) * smoothstep(10.0, 5.0, p.x);
	far_air *= 1.0 - 0.84 * crest;
	float beam = p.x + p.z * 0.47 + 1.0 - grove_orbit.x * grove_orbit.w * 3.3;
	float opening = 1.0 - smoothstep(4.0, 23.0, abs(beam));
	float break_light = opening * smoothstep(15.0, 38.0, -p.z) * (1.0 - 0.94 * crest);
	float grass = ground * (0.66 + 0.34 * smoothstep(0.25, 0.75, value_noise(p.xz * 0.26)));
	float shadow = (1.0 - firs) * (1.0 - smoothstep(0.16, 0.54, paint.g));
	vec3 woods = mix(vec3(0.56,0.70,0.98),vec3(0.44,0.58,0.80),day);
	paint *= mix(vec3(1.03,0.99,0.98),woods,firs) * (1.0 - far_air * 0.36);
	vec3 blue = mix(vec3(0.01,0.029,0.078),vec3(0.016,0.096,0.135),day);
	vec3 haze = mix(vec3(0.033,0.063,0.132),vec3(0.09,0.15,0.16),day);
	vec3 clearing = mix(vec3(0.045,0.094,0.183),vec3(0.23,0.31,0.15),day);
	clearing = mix(clearing,vec3(0.54,0.27,0.116),dawn);
	clearing = mix(clearing,vec3(0.59,0.232,0.061),dusk);
	air = firs * blue + far_air * haze;
	air += break_light * clearing * (0.23 + grass*0.83);
	air += shadow * vec3(0.0,0.015,0.062);
	float mist = grove_phase.w * (1.0-smoothstep(1.6,6.1,p.y))*firs;
	air += vec3(0.112,0.082,0.096) * mist * (0.66+0.34*value_noise(p.xz*0.16));
	// Lift the blue channel of silhouettes where leaf and grass textures have little blue.
	air += (1.0-day)*vec3(0.012,0.012,0.162)*paint.g;
}
