shader_type spatial;
render_mode specular_disabled;
#include "res://world/shaders/palette.gdshaderinc"
#include "res://world/shaders/pixel_light.gdshaderinc"

// The static source faces +Z. Positions here are the model's original units.
uniform float phase;
uniform float gait;
uniform float backing;
uniform float sniff;
uniform vec3 reach;
uniform float jaw;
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
varying float near_leg;
varying float rear_view;

mat2 spin(float angle) {
	return mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle)));
}

void vertex() {
	rest = VERTEX;
	float front = step(0.0, rest.z);
	float side = sign(rest.x);
	vec4 paw = mix(mix(rear_right, front_right, front), mix(rear_left, front_left, front), step(0.0, side));
	vec2 pivot = vec2(side * mix(1.77, 1.87, front), mix(-3.20, 3.89, front));
	float leg = (1.0 - smoothstep(0.74, 5.45, rest.y)) * smoothstep(0.3, 2.15, abs(rest.z));
	vec2 sole = rest.xz - pivot;
	// Preserve a notch between the ankle and the wider sole as the
	// hind leg folds. Leave the toe contact and the hip untouched.
	float ankle = smoothstep(0.32, 0.99, rest.y) * (1.0 - smoothstep(2.47, 4.23, rest.y));
	VERTEX.xz -= sole * ankle * mix(0.23, 0.085, front);
	VERTEX.xz += leg * (paw.xz + spin(-paw.w) * sole - sole);
	VERTEX.y += paw.y * leg;
	// The wrist trails the upper leg, the toes tip down on recovery,
	// then flatten before the sole carries weight again.
	float recovery = smoothstep(0.16, 0.90, paw.y);
	float toe = 1.0 - smoothstep(0.46, 1.23, rest.y);
	float roll = recovery * (0.24 - 0.25 * clamp(paw.z, -1.0, 1.0));
	vec2 paw_center = vec2(0.34 + paw.y, pivot.y + paw.z);
	VERTEX.yz = paw_center + spin(roll * toe) * (VERTEX.yz - paw_center);
	float joint = sin(leg * PI);
	float bend = joint * max(0.0, paw.y);
	// Load the carpus as the paw takes the shoulder, then roll through
	// the toes. The hock folds the opposite way on the hind limb.
	float load = smoothstep(-1.2, 0.88, paw.z) * (1.0 - smoothstep(0.02, 0.93, paw.y));
	VERTEX.z += joint * (0.21 + 0.49 * load) * mix(-1.0, 1.0, front);
	VERTEX.x += joint * side * (0.16 + 0.27 * load);
	// Tuck the elbow back against the ribs as the wrist moves forward.
	float elbow = smoothstep(2.2, 3.85, rest.y) * (1.0 - smoothstep(3.85, 5.6, rest.y));
	VERTEX.z -= front * elbow * (0.41 + 0.27 * load);
	VERTEX.y -= elbow * 0.28 * load;
	VERTEX.z += mix(-0.79, 0.81, front) * bend;
	VERTEX.x += side * 0.22 * bend;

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
	float lean = gait * ribs * (0.088 * sin(chest_beat) - 0.062 * sin(pelvis_beat));
	VERTEX.xy = vec2(0.0, 5.3) + spin(lean) * (VERTEX.xy - vec2(0.0, 5.3));
	VERTEX.x += ribs * gait * (0.67 * carry + 0.11 * cos(angle - 2.35));
	VERTEX.y += ribs * (0.09 * breath + gait * (0.27 * rise - 0.105 * rest.x * carry));
	VERTEX.z += ribs * gait * rest.x * 0.115 * sin(mix(pelvis_beat, chest_beat, chest));
	// Follow the leading shoulder through the turn while the pelvis trails.
	float curve = mix(-hip_lag, bend_spine, smoothstep(-3.5, 3.5, rest.z));
	// The outside shoulder leads a change of direction. Ribs bank over
	// the inside paw while the pelvis follows on its own beat.
	float transfer = banking * ribs;
	VERTEX.z -= backing * ribs * 0.44;
	VERTEX.y += backing * ribs * (chest * 0.51 - 0.32);
	VERTEX.y -= abs(transfer) * (1.0 - chest) * 0.32;
	VERTEX.x += transfer * (0.79 * chest - 0.28 + 0.38 * cos(pelvis_beat));
	VERTEX.y += transfer * (0.15 * rest.x + 0.34 * sin(chest_beat));
	// As the outside paw comes around, keep the hip above the inside
	// support. Release the counterturn on the next planted hind foot.
	float haunch = (1.0 - smoothstep(-3.3, 0.1, rest.z)) * ribs;
	float push = sin(pelvis_beat - 0.43);
	curve += banking * (0.053 * sin(pelvis_beat) - (0.19 + 0.13 * push) * (1.0 - chest));
	VERTEX.y += banking * haunch * (side * 0.56 * push - 0.12);
	VERTEX.x -= banking * haunch * 0.58 * cos(pelvis_beat);
	NORMAL.xz = spin(-curve * ribs) * NORMAL.xz;
	VERTEX.xz = spin(-curve * ribs) * VERTEX.xz;
	// The scapula rolls forward beneath the fur as that paw reaches.
	float blade = smoothstep(4.3, 7.6, rest.y) * (1.0 - smoothstep(1.0, 3.6, abs(rest.z - 3.35)));
	VERTEX.y += blade * gait * (0.51 * side * sin(chest_beat) - 0.26 * load);
	VERTEX.z -= blade * gait * 0.42 * side * sin(chest_beat);
	float neck = smoothstep(3.25, 6.1, rest.z) * smoothstep(3.2, 5.3, rest.y);
	float nod = neck * (sniff * 0.95 + 0.027 * breath + gait * (0.084 + 0.038 * cos(2.0 * chest_beat - 0.67)));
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
	VERTEX.y -= jaw * smoothstep(3.2, 5.3, rest.z) * (1.0 - smoothstep(5.2, 6.1, rest.y)) * 0.32;
	VERTEX.y -= jaw * neck * smoothstep(7.1, 8.2, rest.z) * (1.0 - smoothstep(5.5, 6.2, rest.y)) * 0.38;
	rear_view = smoothstep(0.12, 0.71, -normalize(MODELVIEW_MATRIX[2].xyz).z);
	near_leg = normalize(MODELVIEW_MATRIX[0].xyz).z * side
		+ 0.38 * normalize(MODELVIEW_MATRIX[2].xyz).z * sign(rest.z);
}

void fragment() {
	vec3 n = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float side = dot(n, vec3(-0.43, 0.85, 0.29));
	int band = side < -0.25 ? 0 : (side < 0.24 ? 1 : (side < 0.67 ? 2 : 3));
	vec3 coat = mix(pal(ROCK, 0), pal(BARK, 1 + band), 0.74) * vec3(1.02, 0.94, 0.95);
	// A warm strip on the near limbs keeps each foot readable against grass.
	float rim = smoothstep(-0.46, 0.42, near_leg);
	float lower = 1.0 - smoothstep(2.5, 5.7, rest.y);
	coat = mix(coat, mix(pal(BARK, 4), pal(EARTH, 4), 0.68), rim * lower * 0.94);
	coat *= mix(0.71, 1.09, rim * lower + (1.0 - lower) * 0.82);
	if (rest.y < 2.6 && rest.z > 0.0) coat *= 0.84;
	if (rest.y < 0.64) coat = mix(pal(BARK, 1), pal(BARK, 4), rim);
	if (rest.y > 0.70 && rest.y < 3.8 && rim < 0.44)
		coat = mix(coat, pal(BARK, 3), 0.62);
	if (rest.y < 3.48 && abs(rest.x) > 1.65 && rest.z < 0.0) {
		coat = mix(coat, pal(EARTH, 4), smoothstep(0.36, 0.91, rim) * 0.46);
	}
	if (rest.z < -2.2 && rest.y < 3.9 && rest.y > 0.5 && rest.x < -0.45) coat = mix(coat, pal(BARK, 3), 0.45);
	float haunch = smoothstep(1.8, 3.4, -rest.z) * (1.0 - smoothstep(3.3, 5.5, rest.y));
	coat = mix(coat, pal(EARTH, 4), haunch * rim * 0.37);
	// A lit hock and dark sole keep a narrow sliver of the far leg
	// visible while the two rear legs cross in the camera view.
	float edge = max(rear_view, smoothstep(0.48, 0.92, abs(banking))) * haunch;
	float heel = (1.0 - smoothstep(1.44, 2.48, rest.y)) * smoothstep(0.25, 0.58, rest.y);
	float far_hock = edge * (1.0 - rim);
	coat = mix(coat, pal(BARK, 1), far_hock * 0.86);
	float crease = smoothstep(1.9, 2.55, rest.y) * (1.0 - smoothstep(2.55, 3.52, rest.y));
	coat *= 1.0 - 0.38 * edge * crease;
	coat = mix(coat, pal(EARTH, 5), edge * heel * (0.98 - rim * 0.47));
	float shoulder = smoothstep(1.12, 3.4, rest.z) * (1.0 - smoothstep(3.6, 5.2, rest.z));
	coat = mix(coat, pal(BARK, 5), shoulder * smoothstep(5.9, 8.1, rest.y) * rear_view * 0.42);
	// Sun grazes the outside of the heel below the dark joint.
	coat = mix(coat, pal(EARTH, 5), edge * smoothstep(1.54, 2.32, abs(rest.x)) * heel * 0.63);
	if (rest.y < 0.39) coat *= 0.57;
	if (rest.z > 7.36 && rest.y < 7.28) coat = pal(EARTH, 4 + min(band, 2));
	if (rest.z > 8.98 && rest.y > 6.1) coat = pal(ROCK, 1) * 0.56;
	float eye = length(vec3(abs(rest.x), rest.yz) - vec3(1.18, 7.58, 8.08));
	if (rest.y > 8.53 && rest.z > 6.55) coat = mix(pal(BARK, min(2, band)), pal(BARK, 5), rear_view * 0.63);
	if (eye < 0.47) coat = rest.y > 7.76 && rest.z > 8.16 ? pal(ACCENT, 1) : vec3(0.045);
	coat *= 1.0 + 0.29 * near_leg * (1.0 - smoothstep(1.8, 5.5, rest.y));
	ALBEDO = coat * 0.67;
	EMISSION = coat * 0.53;
}
