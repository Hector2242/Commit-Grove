shader_type spatial;
render_mode specular_disabled;
// One flat palette color per material, lit in steps. Used by placeholder trees and the forest.
#include "res://world/shaders/palette.gdshaderinc"
#include "res://world/shaders/pixel_light.gdshaderinc"

uniform int ramp = 5;
uniform int shade = 2;
// Forest trees store -1, 0 or +1 in their custom data, so neighbors get different shades.
uniform bool shade_per_instance = false;
varying flat int shift;

void vertex() {
	shift = shade_per_instance ? int(round(INSTANCE_CUSTOM.r)) : 0;
}

void fragment() {
	ALBEDO = pal(ramp, max(shade + shift, 0));
	ROUGHNESS = 1.0;
}
