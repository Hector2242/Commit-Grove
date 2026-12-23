// Daylight, rose dawn, sunset and mist. Orbit carries the side of the
// valley, arc height, sun/moon selector and strength of the active key.
global uniform vec4 grove_phase;
global uniform vec4 grove_orbit;

vec3 sky_fill() {
	vec3 morning = vec3(1.08,0.86,0.87);
	vec3 evening = vec3(1.06,0.70,0.53);
	vec3 light = mix(vec3(0.256,0.402,0.677), vec3(1.0), grove_phase.x);
	light = mix(light,morning,grove_phase.y*0.65);
	return mix(light,evening,grove_phase.z*0.73);
}
