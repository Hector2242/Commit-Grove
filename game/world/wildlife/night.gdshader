shader_type spatial;
render_mode cull_disabled, specular_disabled;
#include "res://world/shaders/pixel_light.gdshaderinc"

// One pass per imported surface. Cut out the wolf's guard hairs before
// shading so the overlapping cards never need transparency sorting.
uniform sampler2D paint : source_color, filter_linear_mipmap, repeat_disable;
uniform bool mapped = false;
uniform bool fringe = false;
uniform int species = 0; // 0 wolf, 1 raccoon, 2 owl, 3 bat
uniform float spread;
uniform float stroke;
uniform float head_turn;
uniform float head_pitch;
uniform float firelight;
uniform bool snowy = false;
uniform float flare;
uniform float emergence = 1.0;
varying float tip;
varying float face;

mat2 rotate_plane(float a) {
	return mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
}

void vertex() {
	tip = 0.0;
	face = 0.0;
	if (species == 3) {
		// The source has the bat's nose along +Y. Hinge the fingers
		// after the elbow so the membrane trails on the upstroke.
		vec3 p = VERTEX - vec3(29.028, 0.14, -3.02);
		p = vec3(p.x, -p.z, p.y);
		NORMAL = vec3(NORMAL.x, -NORMAL.z, NORMAL.y);
		float span = abs(p.x);
		tip = smoothstep(0.5, 4.45, span);
		float bend = 0.82 * sin(stroke - 0.82*tip) * spread + 0.18;
		float elbow = max(0., span-0.54);
		vec2 wing = rotate_plane(bend) * vec2(elbow, p.y * tip);
		p.x += sign(p.x)*(wing.x-elbow);
		p.y += wing.y - p.y*tip;
		p.z -= tip*tip*(0.35 + 0.49*cos(stroke)*spread + 0.46*(1.0-spread));
		NORMAL.xy = rotate_plane(bend*sign(p.x)*tip)*NORMAL.xy;
		VERTEX = p;
	} else if (species == 2) {
		// Z-up owl. The fan below the feet is the tail, not a wing.
		vec3 p = vec3(VERTEX.x, VERTEX.z, -VERTEX.y);
		NORMAL = vec3(NORMAL.x, NORMAL.z, -NORMAL.y);
		float side = sign(p.x);
		float span = abs(p.x);
		float wing = smoothstep(8.4, 14.0, span)*smoothstep(1.0, 5.0, p.y);
		tip = smoothstep(9.,58.,span)*wing;
		face = (1.0-wing)*smoothstep(16.0,20.8,p.y);
		float look = face*head_turn;
		p.xz = rotate_plane(-look)*p.xz;
		NORMAL.xz = rotate_plane(-look)*NORMAL.xz;
		p.yz = vec2(22.0, 0.0) + rotate_plane(face*head_pitch)*(p.yz-vec2(22.0, 0.0));
		NORMAL.yz = rotate_plane(face*head_pitch)*NORMAL.yz;
		// Wrap the primaries along the flank when perched. The shoulder
		// opens first on takeoff and folds last as the feet take weight.
		float open = smoothstep(0.22*tip, 0.82 + 0.18*tip, spread);
		float angle = (0.62*stroke - 0.18*tip - 0.12 + 0.24*flare)*open;
		vec2 arm = rotate_plane(angle)*vec2(span-9.0,p.z);
		vec3 flying = vec3(side*(arm.x+9.0),p.y-5.0*tip + 6.8*tip*stroke,arm.y);
		vec3 folded = vec3(side*(9.8+0.17*p.z-1.3*tip),20.0-0.55*(span-9.0),-4.2-0.54*(p.y-18.0));
		p = mix(p,mix(folded,flying,open),wing);
		NORMAL.xz = rotate_plane(angle*side*wing)*NORMAL.xz;
		float pitch = spread*(1.16-1.06*face)*(1.0-0.48*flare);
		p.yz = vec2(21.,0.)+rotate_plane(pitch)*(p.yz-vec2(21.,0.));
		NORMAL.yz = rotate_plane(pitch)*NORMAL.yz;
		p.y += 0.9 * spread * face;
		p.z += 1.9 * spread * face;
		VERTEX = p;
	}
}

void fragment() {
	if (emergence < 1.0 && fract(52.982 * fract(dot(floor(FRAGCOORD.xy),vec2(0.06711,0.005837)))) > emergence) discard;
	vec4 texel = mapped ? texture(paint, UV) : vec4(0.64,0.56,0.47,1.);
	if (fringe && texel.a < 0.46) discard;
	vec3 base = texel.rgb;
	float value = dot(base,vec3(0.3,0.56,0.14));
	if (species == 0) {
		base = mix(base,vec3(0.92,0.99,1.06)*value,0.38);
		// Light catches the pale tips along the shoulder and guard hairs.
		float silver = smoothstep(0.11,0.82,dot(NORMAL,normalize(vec3(-0.39,0.85,0.14))));
		base += vec3(0.26,0.25,0.24)*grove_phase.x*silver*(0.42+0.58*smoothstep(0.08,0.47,value));
		if (fringe) base *= 0.91;
	} else if (species == 1) {
		base = mix(vec3(0.084,0.059,0.064),vec3(1.03,0.92,0.78),smoothstep(0.09,0.9,value));
	} else if (species == 2) {
		// Keep the original brow, mask and eyes. Turn the saturated blue
		// feathers into cool umber with ash tips.
		if (base.b > base.r*1.2) base = mix(vec3(0.15,0.1,0.09),vec3(0.73,0.63,0.51),value);
		base = mix(base,vec3(value),0.23);
		if (face < 0.2) base *= vec3(1.0,0.85,0.72);
		if (snowy && value>0.12 && (face<0.6 || base.g<0.44)) {
			base = mix(vec3(0.28,0.32,0.42),vec3(0.94,0.98,1.0),smoothstep(0.13,0.52,value));
		}
	} else {
		base = mix(vec3(0.25,0.15,0.18),vec3(0.105,0.075,0.14),tip);
	}
	if (!FRONT_FACING && !fringe) NORMAL = -NORMAL;
	float moon = 1.0 - grove_phase.x;
	float rim = smoothstep(0.06,0.9,dot(NORMAL,normalize(vec3(0.35,0.86,-0.32))));
	ALBEDO = base*0.69;
	EMISSION = base*sky_fill()*(0.64+0.45*moon);
	EMISSION += moon*(vec3(0.032,0.048,0.082)+vec3(0.151,0.226,0.346)*rim*grove_orbit.w);
	if (species == 3) {
		// Keep the membrane cool. Only the chest picks up the nearby insect.
		EMISSION += moon*vec3(0.15,0.17,0.23)*rim*(1.0-tip*0.35);
		EMISSION += moon*vec3(0.18,0.103,0.025)*firelight*(1.0-smoothstep(0.0,0.32,tip));
	}
	if (species == 2 && face > 0.6 && base.r > 0.75 && base.g > 0.34 && base.b < 0.25) {
		EMISSION += vec3(0.54,0.24,0.04)*moon;
	}
}
