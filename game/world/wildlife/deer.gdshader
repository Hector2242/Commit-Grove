shader_type spatial;
render_mode specular_disabled, cull_disabled;
#include "res://world/shaders/palette.gdshaderinc"
#include "res://world/shaders/pixel_light.gdshaderinc"
#include "res://world/wildlife/coat.gdshaderinc"

// The Quaternius mesh splits its muzzle, bib, coat, eyes and hooves into surfaces.
uniform int marking;
uniform bool elk = false;
uniform bool ivory = false;
uniform bool calf = false;
uniform bool buck;
uniform mat4 head_frame;
uniform float nibble;

varying float leg_light;
varying float lower;

void vertex() {
	// In the imported rig +Y runs down the snout, +Z is the crown.
	// Hinge just the lower jaw below the nose, including the cream chin.
	if (nibble > 0.0) {
		vec3 face = transpose(mat3(head_frame)) * (VERTEX - head_frame[3].xyz);
		float chin = smoothstep(0.0031, 0.0084, face.y) * (1.0 - smoothstep(-0.00128, -0.00078, face.z));
		chin *= 1.0 - smoothstep(0.0028, 0.0043, abs(face.z));
		chin *= 1.0 - smoothstep(0.0025, 0.0035, abs(face.x));
		VERTEX += mat3(head_frame) * vec3(0.00020, -0.00013, -0.00092) * chin * nibble;
	}
	// Keep fine tines readable when they turn edge-on at wallpaper size.
	if (marking == 7) {
		VERTEX += NORMAL * 0.020;
		if (elk || ivory) VERTEX.x *= 1.29;
	}
	if (marking == 5) VERTEX.yz = vec2(-0.02086, 0.03915) + (VERTEX.yz - vec2(-0.02086, 0.03915)) * 1.15;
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
	if (emergence < 1.0 && fract(52.982 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711, 0.005837)))) > emergence) discard;
	if (COLOR.a < 0.98 && strands(UV2, COLOR.b) < 0.0) discard;
	vec3 n = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float side = dot(n, vec3(-0.46, 0.84, 0.28));
	int band = side < -0.24 ? 0 : (side < 0.18 ? 1 : (side < 0.64 ? 2 : 3));
	vec3 paint;
	if (marking == 1) {
		// Copper in the open light, cinnamon under the shoulders.
		paint = mix(pal(BARK, band + 1), pal(EARTH, band + 2), buck ? 0.35 : 0.58);
		paint *= vec3(1.18, 0.93, 0.77);
		paint = mix(paint, pal(EARTH, 4 + min(band, 2)), smoothstep(0.16, 0.84, COLOR.r));
		if (COLOR.g < 0.30) paint = mix(paint, pal(BARK, 0), 0.36);
	} else if (marking == 0 || marking == 7) {
		paint = pal(EARTH, 4 + min(band, 2));
		if (marking == 0) paint = mix(paint, pal(EARTH, 4), 0.32);
	} else if (marking == 6) {
		paint = pal(ACCENT, 1);
	} else if (marking == 2 || marking == 4) {
		paint = pal(BARK, 1 + band);
	} else {
		paint = pal(BARK, 0) * 0.52;
	}
	if (marking == 1) {
		vec3 cinnamon = mix(pal(BARK, 2 + min(1, band)), pal(EARTH, 4), 0.77 * leg_light);
		paint = mix(paint, cinnamon, lower * 0.86);
		paint *= 1.0 + (leg_light - 0.5) * lower * 0.47;
		float neck = smoothstep(1.8, 3.35, UV.x);
		if (elk) {
			float mane = smoothstep(1.15,2.22,UV.x);
			paint *= mix(vec3(0.86,0.94,1.07),vec3(0.25,0.23,0.29),max(mane,lower*0.82));
		}
		if (calf && lower < 0.2 && neck<0.1) {
			vec2 spots = UV*vec2(5.4,5.1);
			spots.x += 0.46*floor(spots.y);
			if (length(fract(spots)-0.5)<0.17) paint = mix(paint,vec3(0.99,0.845,0.56),0.78);
		}
		if (ivory) {
			paint = mix(vec3(0.33,0.44,0.57),vec3(0.92,0.99,0.95),float(band)/3.);
			paint *= 1.-lower*(0.33-0.2*leg_light);
		}
		paint = groom(paint, UV * 5.2, 0.95 - neck * 0.68, (0.86 - 0.47 * lower) * (1.0 - 0.37 * COLOR.r));
		paint = guard_hair(paint, COLOR, UV2, 0.58 - 0.28 * COLOR.r);
		paint *= 1.0 - 0.11 * smoothstep(0.72, 0.98, COLOR.g);
	} else if (marking == 3) {
		paint = mix(paint, pal(BARK, 2), lower * leg_light);
	}
	if (ivory && marking==7) paint = vec3(0.86,0.71,0.38)*(0.68+0.1*float(band));
	ALBEDO = paint * 0.67;
	EMISSION = paint * sky_fill() * (0.51 + (marking == 1 ? 0.12 * lower : 0.0));
	if (ivory && (marking==0 || marking==1 || marking==7)) {
		EMISSION += paint*vec3(0.52,0.62,0.60);
	}
	float night = 1.0 - grove_phase.x;
	float night_rim = smoothstep(0.16,0.78, dot(NORMAL, normalize(vec3(0.32,0.91,-0.36))));
	EMISSION += night * (vec3(0.026,0.034,0.066) + vec3(0.093,0.15,0.245) * night_rim * grove_orbit.w);
}
