shader_type spatial;
render_mode specular_disabled;
#include "res://world/shaders/palette.gdshaderinc"
#include "res://world/shaders/pixel_light.gdshaderinc"

// The Quaternius mesh splits its muzzle, bib, coat, eyes and hooves into surfaces.
uniform int marking;
uniform bool buck;

varying float leg_light;
varying float lower;

void vertex() {
	// Keep fine tines readable when they turn edge-on at wallpaper size.
	if (marking == 7) VERTEX += NORMAL * 0.020;
	if (marking == 3 || marking == 1) {
		float leg = 1.0 - smoothstep(0.009, 0.020, VERTEX.z);
		VERTEX += NORMAL * (leg * 0.00022);
	}
	// Skinning is in armature space. Project the left/right side into
	// view space so the nearer leg retains a warm rim in both directions.
	// Depth of the hoof relative to the body midline, including
	// crossing steps. Retain the short shadow where the chest overlaps.
	float depth = normalize(MODELVIEW_MATRIX[0].xyz).z * VERTEX.x
		+ normalize(MODELVIEW_MATRIX[1].xyz).z * VERTEX.y;
	leg_light = smoothstep(-0.0038, 0.0045, depth);
	lower = 1.0 - smoothstep(0.012, 0.021, VERTEX.z);
}

void fragment() {
	vec3 n = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float side = dot(n, vec3(-0.46, 0.84, 0.28));
	int band = side < -0.24 ? 0 : (side < 0.18 ? 1 : (side < 0.64 ? 2 : 3));
	vec3 paint;
	if (marking == 1) {
		// Copper in the open light, cinnamon under the shoulders.
		paint = mix(pal(BARK, band + 1), pal(EARTH, band + 2), buck ? 0.35 : 0.58);
		paint *= vec3(1.18, 0.93, 0.77);
		if (COLOR.r > 0.38) paint = pal(EARTH, 4 + min(band, 2));
		if (COLOR.g < 0.30) paint = mix(paint, pal(BARK, 0), 0.36);
	} else if (marking == 0 || marking == 7) {
		paint = pal(EARTH, 4 + min(band, 2));
	} else if (marking == 6) {
		paint = pal(ACCENT, 1);
	} else if (marking == 2 || marking == 4) {
		paint = pal(BARK, 1 + band);
	} else {
		paint = pal(BARK, 0) * 0.52;
	}
	if (marking == 1) {
		vec3 cinnamon = mix(pal(BARK, 2 + min(1, band)), pal(EARTH, 4), leg_light);
		paint = mix(paint, cinnamon, lower * 0.86);
		paint *= 1.0 + (leg_light - 0.5) * lower * 0.47;
	} else if (marking == 3) {
		paint = mix(paint, pal(BARK, 2), lower * leg_light);
	}
	ALBEDO = paint * 0.67;
	EMISSION = paint * (0.51 + (marking == 1 ? 0.12 * lower : 0.0));
}
