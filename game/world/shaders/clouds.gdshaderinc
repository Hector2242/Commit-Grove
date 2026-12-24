// The shade of drifting clouds. Fair-weather clouds pass between the sun and the valley, and their
// shadows slide over the ground, the trees and the animals alike. Define DRIFTING_CLOUDS before
// including pixel_light.gdshaderinc and set cloud_gap in fragment(). Needs noise.gdshaderinc and
// daylight.gdshaderinc.
global uniform vec2 cloud_travel;

// 1 in full sun, 0 in the middle of a cloud's shadow.
float open_sky(vec3 world) {
	vec2 q = (world.xz + world.y * vec2(0.35, 0.5)) * 0.050 - cloud_travel;
	float cover = 0.66 * value_noise(q) + 0.34 * value_noise(q * 2.3 + 7.0);
	// Under a closed sky there are no patches of sun.
	return mix(smoothstep(0.34, 0.53, cover), 0.55, grove_weather.x);
}
