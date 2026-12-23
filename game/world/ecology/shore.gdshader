shader_type spatial;
render_mode cull_disabled, specular_disabled;
#include "res://world/shaders/pixel_light.gdshaderinc"
uniform int animal;
uniform float turn;
uniform float dip;
uniform float gait;
uniform float stroke;
uniform float scan;
uniform float breath;
uniform float sit;
uniform float sit_load;
uniform float stride_length;
uniform float wall;
uniform float lead;
uniform float pivot_turn;
uniform float reach;
uniform float tail_drag;
uniform vec3 grip;
varying vec3 rest;
varying float level;

void vertex() {
	rest = VERTEX;
	if (animal==1) {
		// Sweep the brush about its base and let the tip follow the spine.
		float brush = smoothstep(0.54,1.34,-rest.z+0.41*max(0.,rest.y-1.25));
		float tip = smoothstep(0.5,2.8,rest.y)*brush;
		float swing = brush*(gait*0.61 + turn*0.59 + 0.19*sit) + tip*0.19*sin(stroke-1.38)*gait;
		vec2 pivot = vec2(0.84,-0.48);
		mat2 tail = mat2(vec2(cos(swing),-sin(swing)),vec2(sin(swing),cos(swing)));
		VERTEX.yz = pivot + tail*(rest.yz-pivot);
		VERTEX.x += turn*(tip*0.74+brush*0.17);
		VERTEX.x += tip*tail_drag*1.19;
		VERTEX.z += tip*0.51*tail_drag*tail_drag;
		NORMAL.yz = tail*NORMAL.yz;
		float head = smoothstep(0.42,0.99,rest.z)*smoothstep(0.3,0.95,rest.y);
		float nod = head*(dip+0.08*gait*sin(stroke-0.32));
		float glance = head*scan;
		mat2 pitch = mat2(vec2(cos(nod),sin(nod)),vec2(-sin(nod),cos(nod)));
		mat2 yaw = mat2(vec2(cos(glance),-sin(glance)),vec2(sin(glance),cos(glance)));
		VERTEX.yz = vec2(1.,0.56)+pitch*(VERTEX.yz-vec2(1.,0.56));
		VERTEX.xz = vec2(0.,0.56)+yaw*(VERTEX.xz-vec2(0.,0.56));
		NORMAL.yz = pitch*NORMAL.yz;
		NORMAL.xz = yaw*NORMAL.xz;
		float front = smoothstep(0.08,0.48,rest.z);
		float limb = 1.-smoothstep(0.155,0.67,rest.y);
		float clock = stroke/6.283185;
		float delay = sign(rest.x)*(0.074+0.035*lead*wall);
		float swing_phase = mix(smoothstep(0.44+delay,0.92+delay,clock),smoothstep(0.08+delay,0.48+delay,clock),front);
		float passing = smoothstep(0.08,0.91,clock);
		// Cancel the root's advance for the limb taking weight. The other
		// pair swings clear and lands before the load changes sides.
		float extension = (swing_phase-passing)*stride_length;
		float reach_limit = mix(0.64,0.94,wall);
		VERTEX.z += limb*clamp(extension,-reach_limit,reach_limit)*gait;
		VERTEX.y += limb*gait*(0.25*sin(swing_phase*3.141593)-0.125*wall*sin(clock*3.141593));
		// Tuck the elbow during recovery and let one paw catch the bark
		// before the other. Alternate the reach as the shoulders rise.
		float flex = front*wall*gait*sin(3.141593*swing_phase);
		float elbow_weight = smoothstep(0.105,0.29,rest.y)*(1.-smoothstep(0.36,0.6,rest.y));
		VERTEX.y += 0.24*flex*elbow_weight;
		VERTEX.z -= 0.25*flex*elbow_weight;
		VERTEX.z += limb*front*sign(rest.x)*(0.145+0.127*lead)*wall;
		float catch_time = rest.x>0. ? 0.32 : 0.68;
		float reaching = 1.-smoothstep(0.,0.24,abs(reach-catch_time));
		VERTEX.y += 0.37*limb*front*reaching;
		VERTEX.z += 0.23*limb*front*reaching;
		VERTEX.x += 0.26*limb*(1.-front)*sign(rest.x)*pivot_turn;
		VERTEX.z -= 0.18*limb*(1.-front)*pivot_turn;
		VERTEX.y += (1.-limb)*(breath - 0.13*gait*cos(stroke) - 0.18*sit_load - 0.23*dip*front);
		float sit_angle = 0.92*sit*smoothstep(-0.47,0.42,rest.z)*(1.-limb);
		mat2 rear = mat2(vec2(cos(sit_angle),-sin(sit_angle)),vec2(sin(sit_angle),cos(sit_angle)));
		VERTEX.yz = vec2(0.36,-0.25)+rear*(VERTEX.yz-vec2(0.36,-0.25));
		NORMAL.yz = rear*NORMAL.yz;
		vec3 paw = vec3(0.29*sign(rest.x),0.055,0.93);
		// Cup the outside of the nut with both paws. Keep the elbow
		// halfway back to the chest as the wrists rise towards the mouth.
		vec3 wrist = grip+vec3(0.295*sign(rest.x),-0.09,-0.105);
		vec3 elbow = vec3(0.36*sign(rest.x),0.69+0.34*(grip.y-1.),0.66);
		vec3 arm = mix(wrist+1.16*(rest-paw),elbow+rest-vec3(0.36*sign(rest.x),0.31,0.66),smoothstep(0.11,0.3,rest.y));
		VERTEX = mix(VERTEX,arm,sit*front*(1.-smoothstep(0.34,0.62,rest.y)));
	} else if (animal!=3) {
		float neck = smoothstep(0.05,0.145,rest.y);
		vec3 pivot = vec3(0.,0.113,0.05);
		float a = turn*neck;
		float b = dip*neck;
		mat2 yaw = mat2(vec2(cos(a),-sin(a)),vec2(sin(a),cos(a)));
		mat2 pitch = mat2(vec2(cos(b),sin(b)),vec2(-sin(b),cos(b)));
		vec3 head = VERTEX-pivot;
		head.yz = pitch*head.yz;
		NORMAL.yz = pitch*NORMAL.yz;
		head.xz = yaw*head.xz;
		NORMAL.xz = yaw*NORMAL.xz;
		VERTEX = head+pivot;
	}
	level = (MODEL_MATRIX*vec4(VERTEX,1.)).y;
}

void fragment() {
	vec3 c = COLOR.rgb;
	if (animal==1) {
		float tail=smoothstep(0.1,1.4,-rest.z);
		float chest=smoothstep(0.18,0.74,rest.z)*(1.-smoothstep(0.71,1.16,rest.y));
		c = mix(vec3(0.54,0.216,0.068), vec3(0.315,0.105,0.043),tail);
		c = mix(c,vec3(1.,0.74,0.45),chest);
		c *= 0.92+0.08*step(0.,sin(rest.z*33.+rest.y*22.));
		if (rest.y<0.21) c = rest.x>0. || rest.z<0.?vec3(0.99,0.71,0.40):vec3(0.53,0.26,0.12);
		else if (COLOR.r < 0.05) c = vec3(0.03,0.02,0.02);
		else c += vec3(0.14,0.087,0.026)*smoothstep(0.82,1.78,rest.y);
	} else if (animal==3) {
		float shell = smoothstep(0.25,0.40,COLOR.r);
		c = mix(vec3(0.18,0.37,0.235),vec3(0.55,0.54,0.20),shell);
		c *= 0.52 + 0.61*COLOR.r;
		if (COLOR.r < 0.04) c = vec3(0.035,0.05,0.045);
		c = mix(c,vec3(0.04,0.34,0.35),0.5*(1.-smoothstep(-0.18,0.04,level)));
	} else if (animal==4) {
		if (level < -0.035) discard;
		vec3 down = vec3(0.92,0.72,0.37);
		vec3 warm = vec3(0.71,0.43,0.20);
		vec3 brown = vec3(0.24,0.145,0.083);
		float cheek = smoothstep(-0.03,0.06,rest.z)*smoothstep(0.065,0.147,rest.y);
		float back = smoothstep(0.005,0.105,rest.y)*(1.-smoothstep(-0.055,0.025,rest.z));
		float stripe = 1.-smoothstep(0.012,0.023,abs(rest.y-(0.183+0.20*rest.z)));
		stripe *= smoothstep(-0.024,0.035,rest.z)*smoothstep(0.018,0.047,abs(rest.x));
		c = mix(warm,down,0.44+0.56*cheek);
		c = mix(c,brown,max(max(back,stripe),smoothstep(0.225,0.263,rest.y)));
		if (COLOR.r > 0.82 && COLOR.g < 0.67 && rest.z > 0.13) c = vec3(0.49,0.31,0.175);
		if (COLOR.r < 0.025 && COLOR.g < 0.04) c = vec3(0.022,0.014,0.01);
	} else {
		if (level < -0.035) discard;
		if (c.g > c.r*1.35) c = animal==0 ? vec3(0.07,0.36,0.28) : vec3(0.64,0.39,0.19);
		else if (c.r>0.94 && c.b>0.45) c = animal==0 ? vec3(0.77,0.725,0.61) : vec3(0.68,0.48,0.30);
		else if (c.r>0.4 && c.r<0.56) c = vec3(0.46,0.235,0.14);
	}
	ALBEDO = c*0.74;
	EMISSION = c*sky_fill()*0.49;
	if (animal==1) EMISSION += c*sky_fill()*(0.39+0.19*smoothstep(0.62,1.74,rest.y));
}
