shader_type spatial;
render_mode specular_disabled, cull_disabled;
#include "res://world/shaders/palette.gdshaderinc"
#include "res://world/shaders/pixel_light.gdshaderinc"
#include "res://world/wildlife/coat.gdshaderinc"

// The static source faces +Z. Positions here are the model's original units.
uniform float phase;
uniform float gait;
uniform float backing;
uniform float sniff;
uniform float sleeping;
uniform vec3 reach;
uniform float jaw;
uniform float swallow;
uniform float dip;
uniform float banking;
uniform float breath;
uniform float look;
uniform float bend_spine;
uniform float hip_lag;
uniform vec4 rear_left;
uniform vec4 front_left;
uniform vec4 rear_right;
uniform vec4 front_right;
varying vec3 rest;
varying vec3 coat_axis;
varying float near_leg;
varying float rear_view;

mat2 spin(float angle) {
	return mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle)));
}

void vertex() {
	rest = VERTEX;
	coat_axis = abs(NORMAL);
	float front = step(0.0, rest.z);
	float side = sign(rest.x);
	vec4 paw = mix(mix(rear_right, front_right, front), mix(rear_left, front_left, front), step(0.0, side));
	vec2 pivot = vec2(side * mix(1.77, 1.87, front), mix(-3.20, 3.89, front));
	float leg = (1.0 - smoothstep(0.74, 5.45, rest.y)) * smoothstep(0.3, 2.15, abs(rest.z));
	vec2 sole = rest.xz - pivot;
	// Preserve a notch between the ankle and the wider sole as the
	// hind leg folds. Leave the toe contact and the hip untouched.
	float ankle = smoothstep(0.32, 0.99, rest.y) * (1.0 - smoothstep(2.47, 4.23, rest.y));
	VERTEX.xz -= sole * ankle * mix(0.055, 0.01, front);
	VERTEX.xz += sole * (0.15 * ankle - 0.065 * (1.0 - smoothstep(0.20, 0.75, rest.y)));
	VERTEX.xz += leg * (paw.xz + spin(-paw.w) * sole - sole);
	VERTEX.y += paw.y * leg;
	// The wrist trails the upper leg, the toes tip down on recovery,
	// then flatten before the sole carries weight again.
	float recovery = smoothstep(0.08, 0.69, paw.y);
	float toe = 1.0 - smoothstep(0.46, 1.23, rest.y);
	float roll = recovery * (0.18 - 0.17 * clamp(paw.z, -1.0, 1.0));
	vec2 paw_center = vec2(0.34 + paw.y, pivot.y + paw.z);
	VERTEX.yz = paw_center + spin(roll * toe) * (VERTEX.yz - paw_center);
	float joint = sin(leg * PI);
	float bend = joint * max(0.0, paw.y);
	// Load the carpus as the paw takes the shoulder, then roll through
	// the toes. The hock folds the opposite way on the hind limb.
	float load = smoothstep(-1.2, 0.88, paw.z) * (1.0 - smoothstep(0.02, 0.93, paw.y));
	VERTEX.z += joint * (0.16 + 0.30 * load) * mix(-1.0, 1.0, front);
	VERTEX.x += joint * side * (0.09 + 0.14 * load);
	// Tuck the elbow back against the ribs as the wrist moves forward.
	float elbow = smoothstep(2.2, 3.85, rest.y) * (1.0 - smoothstep(3.85, 5.6, rest.y));
	VERTEX.z -= front * elbow * (0.23 + 0.23 * load);
	VERTEX.y -= elbow * 0.28 * load;
	VERTEX.z += mix(-0.48, 0.58, front) * bend;
	VERTEX.x += side * 0.13 * bend;

	// Move the ribcage over the weight-bearing side. Shoulder and hip
	// crests rise at different times as their respective legs recover.
	float shoulder_width = smoothstep(0.8, 5.1, rest.y) * (1.0 - smoothstep(5.0, 7.8, rest.z));
	VERTEX.x *= 1.0 + 0.255 * shoulder_width;
	float ribs = smoothstep(1.2, 6.5, rest.y);
	float angle = TAU * phase;
	float chest = smoothstep(-2.8, 2.8, rest.z);
	float pelvis_beat = angle - TAU * 0.28;
	float chest_beat = angle - TAU * 0.48;
	float carry = mix(cos(pelvis_beat), cos(chest_beat), chest);
	float rise = mix(cos(2.0 * pelvis_beat), cos(2.0 * chest_beat), chest);
	// Load each shoulder over its supporting paw. Let the head
	// counter that roll, keeping the nose level while tracking a scent.
	float neck_support = smoothstep(3.4, 7.5, rest.z);
	float body = ribs * gait * (1.0 - 0.71 * neck_support);
	float roll_angle = -0.069 * carry * body;
	VERTEX.xy = vec2(0.0, 5.3) + spin(roll_angle) * (VERTEX.xy - vec2(0.0, 5.3));
	NORMAL.xy = spin(roll_angle) * NORMAL.xy;
	VERTEX.x += body * (0.49 * carry + 0.06 * cos(angle - 2.35));
	VERTEX.y += ribs * 0.09 * breath + body * (0.213 * rise - 0.077);
	VERTEX.z += body * rest.x * 0.073 * sin(mix(pelvis_beat, chest_beat, chest));
	// Pivot each end of the spine about its own support instead of
	// swinging the entire animal around the origin during a backstep.
	float curve = mix(-hip_lag, bend_spine, chest) * ribs;
	float transfer = banking * ribs;
	VERTEX.z -= backing * ribs * 0.26;
	VERTEX.y += backing * ribs * (chest * 0.34 - 0.22);
	VERTEX.x += transfer * (0.47 * chest - 0.12);
	VERTEX.y -= transfer * 0.07 * rest.x + abs(transfer) * (1.0 - chest) * 0.17;
	vec2 support = vec2(0.0, 3.4 * (2.0 * chest - 1.0));
	NORMAL.xz = spin(-curve) * NORMAL.xz;
	VERTEX.xz = support + spin(-curve) * (VERTEX.xz - support);
	// Follow the actual reach of this paw. A planted animal should
	// not pump its shoulders in place as the rest clock advances.
	float blade = smoothstep(3.7, 7.4, rest.y) * (1.0 - smoothstep(0.8, 3.6, abs(rest.z - 3.35)));
	blade *= smoothstep(0.0, 1.6, abs(rest.x)) * gait;
	VERTEX.y += blade * (0.44 * recovery - 0.28 * load);
	VERTEX.z += blade * 0.46 * clamp(paw.z * 0.68, -1.0, 1.0);
	// The raised withers and haunches move out of phase. Keep the
	// crest round where the left and right shoulder blades meet.
	float withers = (1.0 - smoothstep(0.15, 2.95, abs(rest.z - 3.21))) * smoothstep(6.2, 9.0, rest.y);
	float hip = (1.0 - smoothstep(0.45, 2.8, abs(rest.z + 3.6))) * smoothstep(4.0, 7.2, rest.y);
	float thrust = sin(pelvis_beat - 0.49);
	VERTEX.y += 0.51 * withers + 0.21 * hip * gait * thrust * clamp(rest.x, -1.0, 1.0);
	VERTEX.z -= 0.29 * hip * gait * thrust * clamp(rest.x, -1.0, 1.0);
	float neck = smoothstep(3.25, 6.1, rest.z) * smoothstep(3.2, 5.3, rest.y);
	float nod = neck * (sniff * 0.95 + 0.027 * breath + gait * (0.073 + 0.022 * cos(2.0 * chest_beat - 0.54)));
	vec2 hinge = vec2(6.9, 3.4);
	NORMAL.yz = spin(nod) * NORMAL.yz;
	NORMAL.xz = spin(-(look - bend_spine) * neck) * NORMAL.xz;
	VERTEX.yz = hinge + spin(nod) * (VERTEX.yz - hinge);
	VERTEX.xz = vec2(0.0, 3.4) + spin(-(look - bend_spine) * neck) * (VERTEX.xz - vec2(0.0, 3.4));
	// Transfer weight over the wrists before and during the strike.
	float brace = smoothstep(-2.7, 5.0, rest.z) * ribs;
	VERTEX.y -= (1.0 - neck) * brace * (sniff * 0.62 + dip * 0.61);
	VERTEX.z += (1.0 - neck) * brace * (sniff * 0.37 + dip * 0.57);
	VERTEX += mix(0.52 * brace, 1.0, neck) * reach;
	// A final gulp travels from the chin to the throat after the tail clears.
	float throat = (1.0 - smoothstep(0.0, 1.6, abs(rest.z - 6.31))) * (1.0 - smoothstep(5.6, 6.8, rest.y));
	VERTEX.y -= throat * swallow * 0.51;
	VERTEX.xz += vec2(0.25 * side, 0.19) * throat * swallow;
	VERTEX.y -= jaw * smoothstep(3.2, 5.3, rest.z) * (1.0 - smoothstep(5.2, 6.1, rest.y)) * 0.32;
	VERTEX.y -= jaw * neck * smoothstep(7.1, 8.2, rest.z) * (1.0 - smoothstep(5.64, 6.30, rest.y)) * 0.51;
	// Fold the hocks under the rump and reach forward onto both wrists.
	// The paws stay on the ground as the chest comes to rest.
	float fold = sleeping*(1.0-smoothstep(2.7,4.5,rest.y));
	VERTEX.z += fold*(0.94+1.08*front)*(1.0-smoothstep(0.45,3.35,rest.y));
	VERTEX.x += side*fold*0.36;
	VERTEX.y -= sleeping*(min(3.02,VERTEX.y*0.83)+0.22*chest);
	rear_view = smoothstep(0.12, 0.71, -normalize(MODELVIEW_MATRIX[2].xyz).z);
	near_leg = normalize(MODELVIEW_MATRIX[0].xyz).z * side
		+ 0.38 * normalize(MODELVIEW_MATRIX[2].xyz).z * sign(rest.z);
}

void fragment() {
	// Fade the coat into the shaded understory before breaking up its edge.
	if (emergence < 0.42 && fract(52.982 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711, 0.005837)))) > smoothstep(0.0,0.42,emergence)) discard;
	if (COLOR.a < 0.98 && strands(UV2, COLOR.b) < 0.0) discard;
	vec3 n = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float side = dot(n, vec3(-0.43, 0.85, 0.29));
	int band = side < -0.25 ? 0 : (side < 0.24 ? 1 : (side < 0.67 ? 2 : 3));
	vec3 coat = mix(pal(ROCK, 0), pal(BARK, 1 + band), 0.74) * vec3(1.02, 0.94, 0.95);
	// A warm strip on the near limbs keeps each foot readable against grass.
	float rim = smoothstep(-0.46, 0.42, near_leg);
	float lower = 1.0 - smoothstep(2.5, 5.7, rest.y);
	coat = mix(coat, mix(pal(BARK, 3), pal(EARTH, 3), 0.18), rim * lower * 0.94);
	coat *= mix(0.71, 1.09, rim * lower + (1.0 - lower) * 0.82);
	if (rest.y < 2.6 && rest.z > 0.0) coat *= 0.84;
	if (rest.y < 0.64) coat = mix(pal(BARK, 0), pal(BARK, 2), rim);
	if (rest.y > 0.70 && rest.y < 3.8 && rim < 0.44)
		coat = mix(coat, pal(BARK, 3), 0.62);
	if (rest.y < 3.48 && abs(rest.x) > 1.65 && rest.z < 0.0) {
		coat = mix(coat, pal(EARTH, 4), smoothstep(0.36, 0.91, rim) * 0.17);
	}
	if (rest.z < -2.2 && rest.y < 3.9 && rest.y > 0.5 && rest.x < -0.45) coat = mix(coat, pal(BARK, 3), 0.45);
	float haunch = smoothstep(1.8, 3.4, -rest.z) * (1.0 - smoothstep(3.3, 5.5, rest.y));
	coat = mix(coat, pal(EARTH, 4), haunch * rim * 0.15);
	// A lit hock and dark sole keep a narrow sliver of the far leg
	// visible while the two rear legs cross in the camera view.
	float edge = max(rear_view, smoothstep(0.48, 0.92, abs(banking))) * haunch;
	float heel = (1.0 - smoothstep(1.44, 2.48, rest.y)) * smoothstep(0.25, 0.58, rest.y);
	float far_hock = edge * (1.0 - rim);
	coat = mix(coat, pal(BARK, 1), far_hock * 0.86);
	float crease = smoothstep(1.9, 2.55, rest.y) * (1.0 - smoothstep(2.55, 3.52, rest.y));
	coat *= 1.0 - 0.38 * edge * crease;
	coat = mix(coat, pal(EARTH, 5), edge * heel * (0.47 - rim * 0.26));
	float shoulder = smoothstep(1.12, 3.4, rest.z) * (1.0 - smoothstep(3.6, 5.2, rest.z));
	coat = mix(coat, pal(BARK, 5), shoulder * smoothstep(5.9, 8.1, rest.y) * rear_view * 0.42);
	// Sun grazes the outside of the heel below the dark joint.
	coat = mix(coat, pal(EARTH, 5), edge * smoothstep(1.54, 2.32, abs(rest.x)) * heel * 0.21);
	if (rest.y < 0.39) coat *= 0.57;
	// The mantle darkens into the legs. Strands follow the spine on
	// the back, then fall more vertically over the flanks and cheeks.
	vec3 face = vec3(abs(rest.x), rest.yz);
	vec3 weights = coat_axis * coat_axis;
	vec3 flank = groom(coat, rest.zy * 1.50, 0.14 + 0.55 * smoothstep(2.7, 6.9, rest.y), 1.04);
	vec3 crest = groom(coat, rest.xz * 1.49, 0.12 * sign(rest.x), 1.10);
	vec3 chest = groom(coat, rest.xy * 1.62, -0.23 * sign(rest.x), 0.96);
	coat = flank * weights.x + crest * weights.y + chest * weights.z;
	coat = guard_hair(coat, COLOR, UV2, 0.88 - 0.26 * smoothstep(2.0, 6.2, rest.z));
	// Light reflected from the bank keeps the far paw readable
	// in the body's shadow, even against a dark patch of grass.
	coat += (1.0 - rim) * lower * vec3(0.173, 0.120, 0.092);
	coat *= 1.0 - 0.080 * smoothstep(5.0, 7.0, rest.y) * smoothstep(2.0, 5.5, rest.z);
	float bib = length((face - vec3(0.0, 6.40, 9.23)) / vec3(1.35, 1.20, 1.57));
	vec3 cinnamon = mix(pal(BARK, 3), pal(EARTH, 5), 0.29 + 0.14 * float(band));
	coat = mix(coat, cinnamon, (1.0 - smoothstep(0.81, 1.1, bib)) * 0.92);
	if (face.z > 6.5 && face.y > 8.18) {
		vec3 ear = face - vec3(1.71, 8.86, 7.01);
		float rim_ear = length(ear / vec3(0.69, 0.74, 0.52));
		if (rim_ear < 1.06) coat *= 0.68;
		if (length((ear - vec3(-0.02, 0.06, 0.40)) / vec3(0.43, 0.46, 0.17)) < 1.06)
			coat = mix(pal(BARK, 0), pal(BARK, 2), 0.52);
	}
	vec3 socket = face - vec3(1.13, 7.63, rest.x > 0.0 ? 8.444 : 8.499);
	float mask = length(socket / vec3(0.69, 0.47, 0.77));
	coat *= 0.64 + 0.36 * smoothstep(0.18, 1.0, mask);
	float brow = length((socket.xy - vec2(-0.04, 0.36)) / vec2(0.45, 0.17));
	if (brow < 1.0 && abs(socket.z) < 0.41) coat = mix(coat, pal(BARK, 5), 0.32);
	if (length(socket / vec3(0.245, 0.216, 0.195)) < 1.10) {
		coat = mix(vec3(0.032, 0.023, 0.032), vec3(0.29, 0.15, 0.062), smoothstep(0.0, 0.21, -socket.y));
		float shine = length(socket.xy - vec2(0.034 - 0.044 * sign(rest.x), 0.061));
		coat += vec3(0.84, 0.76, 0.6) * (1.0 - smoothstep(0.024, 0.086, shine));
		coat = mix(coat,mix(pal(BARK,1),pal(BARK,3),smoothstep(0.0,0.08,abs(socket.y))),sleeping);
	}
	vec3 nose = face - vec3(0.0, 6.83, 9.61);
	if (length(nose / vec3(0.65, 0.43, 0.47)) < 1.04) {
		coat = mix(vec3(0.061, 0.043, 0.047), vec3(0.211, 0.16, 0.14), smoothstep(0.06, 0.38, nose.y));
		if (length((nose.xy - vec2(0.32, 0.0)) / vec2(0.14, 0.084)) < 1.0) coat *= 0.25;
	}
	float lip = abs(face.y - 6.17 + 0.12 * face.x);
	if (face.z > 8.94 && lip < 0.054 + 0.127 * jaw) coat = mix(coat, vec3(0.084, 0.039, 0.042), 0.79);
	if (face.z > 8.72 && face.y < 6.15) coat *= 1.0 + 0.35 * jaw;
	if (face.z > 9.56 && face.x < 0.044 && face.y > 6.14 && face.y < 6.46) coat *= 0.49;
	coat *= 1.0 + 0.12 * near_leg * (1.0 - smoothstep(1.8, 5.5, rest.y));
	coat *= mix(vec3(0.21,0.30,0.39),vec3(1.),smoothstep(0.16,0.95,emergence));
	ALBEDO = coat * 0.67;
	EMISSION = coat * 0.53 * sky_fill();
	EMISSION += (1.0 - rim) * lower * vec3(0.065, 0.044, 0.031) * sky_fill();
	float night = 1.0 - grove_phase.x;
	float night_rim = smoothstep(0.16,0.78, dot(NORMAL, normalize(vec3(0.32,0.91,-0.36))));
	EMISSION += night * (vec3(0.026,0.034,0.066) + vec3(0.093,0.15,0.245) * night_rim * grove_orbit.w);
}
