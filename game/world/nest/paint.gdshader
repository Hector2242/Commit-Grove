shader_type spatial;
render_mode cull_disabled, specular_disabled;
#include "res://world/shaders/pixel_light.gdshaderinc"

uniform float dusk_rim = 0.;
// 1 for branches and other things that stay put long enough for snow to settle.
uniform float catches_snow = 0.;
// How much of the night sky the upper side throws back. Bare earth hardly does.
uniform float moonlit = 1.;
// Extra light in the dark for white coats, which are what one sees of an animal by night.
uniform float night_lift = 0.;

void fragment() {
	if (!FRONT_FACING) NORMAL = -NORMAL;
	vec3 tint = COLOR.rgb;
	float top = dot(NORMAL,normalize((VIEW_MATRIX * vec4(-0.32,0.87,0.38,0.)).xyz));
	tint *= 0.85 + 0.082 * floor(top*2.5+0.5);
	tint = mix(tint, vec3(0.86,0.93,0.98), catches_snow * step(1.12 - 0.72 * grove_weather.z, top + 0.12));
	ALBEDO = tint*0.63;
	float rim = smoothstep(0.21,0.94,top)*(1.0-grove_phase.x)*moonlit;
	EMISSION = tint*sky_fill()*0.54 + vec3(0.135,0.224,0.325)*rim;
	EMISSION += tint * vec3(0.24,0.29,0.36) * (1.0-grove_phase.x) * night_lift;
	float backlight = smoothstep(0.05,0.59,1.-grove_phase.x)*dusk_rim;
	EMISSION += backlight * (tint*vec3(0.32,0.29,0.24) + vec3(0.32,0.37,0.43)*rim);
}
