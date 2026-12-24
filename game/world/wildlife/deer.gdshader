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
// How much larger than life the head is drawn.
uniform float head_size = 1.0;
uniform mat4 head_frame;
uniform float nibble;
// 1 when it lies down. The markings are laid out by height above its hooves, so they go down with it.
uniform float lying = 0.0;
// The middle of the ribcage, and how far this breath fills it.
uniform vec4 ribs = vec4(0.0);

// A visitor made of light gathers from the hooves up. See year.gd.
uniform float ground_level;

varying float leg_light;
varying float lower;
varying float tall;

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
		// Never thinner than a pixel, however far off he stands.
		float pixel = 2.0 * length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz) / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
		VERTEX += NORMAL * clamp(0.42 * pixel / length(MODEL_MATRIX[0].xyz), 0.003, 0.055);
		if (elk || ivory) VERTEX.x *= 1.29;
	}
	if (marking == 5) {
		// Large dark eyes, grown about their own middles on the head wherever the head is.
		vec3 face = transpose(mat3(head_frame)) * (VERTEX - head_frame[3].xyz);
		vec2 heart = vec2(0.0021, 0.0013) * head_size;
		face.yz = heart + (face.yz - heart) * vec2(1.26, 1.40);
		face.x += (face.x < -0.00087 * head_size ? -1.0 : 1.0) * 0.00020;
		VERTEX = mat3(head_frame) * face + head_frame[3].xyz;
	}
	if (marking == 3 || marking == 1) {
		float leg = 1.0 - smoothstep(0.009, 0.020, VERTEX.z + 0.0178 * lying);
		VERTEX += NORMAL * (leg * 0.00022);
	}
	if (marking == 1 || marking == 0) {
		vec3 out_there = VERTEX - ribs.xyz;
		VERTEX += out_there * ribs.w * 160.0 * (1.0 - smoothstep(0.003, 0.0135, length(out_there)));
	}
	// Skinning is in armature space. Project the left/right side into
	// view space so the nearer leg retains a warm rim in both directions.
	// Depth of the hoof relative to the body midline, including
	// crossing steps. Retain the short shadow where the chest overlaps.
	float depth = normalize(MODELVIEW_MATRIX[0].xyz).z * VERTEX.x
		+ normalize(MODELVIEW_MATRIX[1].xyz).z * VERTEX.y;
	leg_light = smoothstep(-0.0038, 0.0045, depth);
	tall = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y - ground_level;
	lower = 1.0 - smoothstep(0.012, 0.021, VERTEX.z + 0.0178 * lying);
}

void fragment() {
	float front = emergence * 3.2 - tall;
	if (emergence < 1.0 && front < 0.24 * fract(52.982 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711, 0.005837))))) discard;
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
		// Bone, stained brown by bark and weather. Only the tips are rubbed pale.
		else paint = mix(vec3(0.470,0.350,0.245), vec3(0.985,0.900,0.730), smoothstep(0.02, 0.85, COLOR.r)) * mix(0.76, 1.18, smoothstep(-0.5, 0.9, side));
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
			paint *= mix(vec3(0.92,0.96,1.02),vec3(0.50,0.43,0.42),max(mane,lower*0.82));
		}
		if (calf && lower < 0.2 && neck<0.1) {
			vec2 spots = UV*vec2(5.4,5.1);
			spots.x += 0.46*floor(spots.y);
			if (length(fract(spots)-0.5)<0.17) paint = mix(paint,vec3(0.99,0.845,0.56),0.78);
		}
		if (ivory) {
			// Moonlight in the shape of a stag: blue in its shadows, silver along its back.
			paint = mix(vec3(0.150,0.180,0.290),vec3(0.900,0.915,0.920),smoothstep(-0.30,0.86,side));
			paint *= 1.-lower*(0.46-0.22*leg_light);
		}
		paint = groom(paint, UV * 5.2, 0.95 - neck * 0.68, (0.86 - 0.47 * lower) * (1.0 - 0.37 * COLOR.r));
		paint = guard_hair(paint, COLOR, UV2, 0.58 - 0.28 * COLOR.r);
		paint *= 1.0 - 0.11 * smoothstep(0.72, 0.98, COLOR.g);
	} else if (marking == 3) {
		paint = mix(paint, pal(BARK, 2), lower * leg_light);
	}
	if (ivory && marking != 1 && marking != 5 && marking != 6 && marking != 7) paint = mix(vec3(0.300,0.310,0.370), vec3(0.900,0.900,0.890), smoothstep(-0.55,0.80,side)) * (marking == 0 ? 1.0 : 0.62);
	if (ivory && marking==7) paint = mix(vec3(0.52,0.56,0.62),vec3(0.90,0.92,0.92),smoothstep(-0.4,0.8,side));
	if (!ivory) paint = winter_coat(paint);
	if (!ivory && COLOR.a > 0.98) paint *= ink(NORMAL, VIEW);
	// Colors go before shapes do in the dark, so a tan coat turns blue-gray.
	paint = mix(paint, dot(paint, vec3(0.32, 0.50, 0.18)) * vec3(1.02, 0.96, 0.94), ivory ? 0.0 : 0.30 * (1.0 - grove_phase.x));
	float night = 1.0 - grove_phase.x;
	// Moonlight cools a coat, it does not bleach it. A deer stays tan and an elk stays brown.
	vec3 fill = sky_fill();
	if (!ivory) fill = mix(fill, dot(fill, vec3(0.4, 0.4, 0.2)) * vec3(1.10, 0.93, 0.86), 0.62 * night);
	ALBEDO = paint * (ivory ? 0.67 : mix(0.67, 0.50, night));
	EMISSION = paint * fill * (0.51 + (marking == 1 ? 0.12 * lower : 0.0));
	if (ivory) {
		float edge = pow(1.0 - abs(dot(NORMAL, VIEW)), 1.8);
		// White all over, not only where the moon stands on it, but darkest under the belly, so that
		// it stands in this valley and is not pasted over it.
		float shade = mix(0.50, 1.0, smoothstep(0.55, 1.75, tall));
		ALBEDO *= 0.62 * shade;
		EMISSION += paint * vec3(0.250,0.275,0.320) * shade + vec3(0.40,0.52,0.64) * edge * 0.24;
		if (marking == 7) EMISSION += vec3(0.105,0.125,0.140);
	}
	if (emergence < 1.0) EMISSION += vec3(0.30,0.46,0.50) * (1.0 - smoothstep(0.1, 0.75, front));
	float night_rim = smoothstep(0.16,0.78, dot(NORMAL, normalize(vec3(0.32,0.91,-0.36))));
	EMISSION += night * ((ivory ? vec3(0.030,0.040,0.076) : paint * vec3(0.105,0.088,0.084) + vec3(0.016,0.019,0.036)) + vec3(0.058,0.092,0.150) * night_rim * grove_orbit.w);
	EMISSION += moon_rim(NORMAL, VIEW, normalize((VIEW_MATRIX * vec4(0.30, 0.88, 0.10, 0.0)).xyz)) * (0.35 + 0.55 * grove_orbit.w);
	if (marking == 5 && !ivory) {
		// A dark eye with one bright point of sky in it, by day and by moonlight.
		float glint = smoothstep(0.88, 0.94, dot(NORMAL, normalize(vec3(-0.30, 0.55, 0.78))));
		ALBEDO += vec3(0.75) * (1.0 - night) * glint;
		EMISSION += night * vec3(0.62, 0.74, 0.80) * glint * 0.75;
	}
	if (!ivory) distant_air((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, ALBEDO, EMISSION);
}
