// Daylight, rose dawn, sunset and mist. Orbit carries the side of the
// valley, arc height, sun/moon selector and strength of the active key.
global uniform vec4 grove_phase;
global uniform vec4 grove_orbit;
// Cloud cover, how wet everything is, lying snow and distant lightning, each from 0 to 1.
global uniform vec4 grove_weather;

vec3 sky_fill() {
	vec3 morning = vec3(1.08,0.86,0.87);
	vec3 evening = vec3(1.06,0.70,0.53);
	vec3 light = mix(vec3(0.256,0.402,0.677), vec3(1.0), grove_phase.x);
	light = mix(light,morning,grove_phase.y*0.65);
	light = mix(light,evening,grove_phase.z*0.73);
	// Cloud takes the warmth out before it takes the light.
	light = mix(light, dot(light, vec3(0.3,0.5,0.2)) * vec3(0.66,0.75,0.84), grove_weather.x * 0.72);
	return light + vec3(0.30,0.36,0.46) * grove_weather.w;
}

// Rain makes whatever it soaks darker and its color deeper, and takes the yellow out of the greens.
vec3 soaked(vec3 paint) {
	float top = max(max(paint.r, paint.g), max(paint.b, 0.02));
	vec3 deep = paint * mix(vec3(0.42,0.52,0.62), vec3(0.88), paint / top);
	return mix(paint, deep, 0.80 * grove_weather.y);
}

// The moon stands behind the valley, so a bank that faces the viewer has only the open sky above the
// pond for light. Without it the shade there would read as a hole. `toward` is how much it faces us.
vec3 night_bank(float toward, vec3 paint) {
	return paint * vec3(0.17,0.25,0.52) * smoothstep(0.04, 0.34, toward) * (1.0 - grove_phase.x) * (1.0 - 0.6 * grove_weather.x);
}

// Moonlight along the upper edge of a body, so it stands out from the dark behind it. Both
// directions are in view space.
vec3 moon_rim(vec3 normal, vec3 view, vec3 sky_way) {
	float edge = pow(1.0 - clamp(dot(normal, view), 0.0, 1.0), 3.2);
	float above = smoothstep(-0.05, 0.85, dot(normal, sky_way));
	return vec3(0.26,0.42,0.74) * edge * above * (1.0 - grove_phase.x);
}

// Colors painted without the scene's lights, such as falling water, still
// have to dim under cloud and catch a flash of lightning.
vec3 under_cloud(vec3 paint) {
	float gray = dot(paint, vec3(0.27,0.55,0.18));
	vec3 dull = mix(paint, vec3(gray) * vec3(0.90,1.0,1.08), 0.42) * mix(0.80, 0.62, grove_phase.x);
	// Lying snow throws the light back up at everything.
	dull = mix(dull, paint * vec3(0.84,0.94,1.03), 0.8 * grove_weather.z);
	return mix(paint, dull, grove_weather.x) + paint * vec3(0.32,0.37,0.45) * grove_weather.w;
}
