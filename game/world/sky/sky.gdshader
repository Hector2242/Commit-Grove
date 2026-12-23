shader_type sky;
#include "res://world/shaders/noise.gdshaderinc"

// A tall display exposes the sky above the small opening seen in landscape.
uniform float drift = 0.;
uniform float overcast = 0.;
uniform float aurora = 0.;
uniform float veil_time = 0.;

// Soft folds above the valley. Keep the narrow, luminous leading edge
// below the diffuse violet tips even when the camera reveals more sky.
vec3 curtain(vec2 p, float t, float high) {
	float x = p.x + 0.018*sin(1.7*t);
	float h = (p.y+0.058)/(1.0+high*3.4);
	float fold = 0.015*sin(x*15.0+t) + 0.009*sin(27.0*x-0.7*t)
		+ 0.011*value_noise(vec2(x*32.0,t*0.37));
	float d = h-0.017-fold;
	float thin = value_noise(vec2((x+0.43*d)*238.,t*0.81));
	float arc = smoothstep(-0.007,0.004,d)*exp(-max(0.,d)*41.);
	float haze = exp(-abs(d-0.011)*25.);
	float glow = mix(0.36,1.,value_noise(vec2(18.*x,t*0.42)));
	vec3 rays = mix(vec3(0.09,0.92,0.64),vec3(0.42,0.18,0.91),smoothstep(0.004,0.053,d));
	return glow*(rays*arc*(0.56+thin*0.71)+vec3(0.10,0.24,0.43)*haze);
}
uniform float high_sky = 0.0;

float peaks(float x, float offset) {
	float ridge = 0.0;
	for (int i = -5; i <= 5; i++) {
		float n = float(i);
		float center = n * 0.165 + offset + (hash(vec2(n, 5.0)) - 0.5) * 0.094;
		float altitude = 0.058 + hash(vec2(n, offset)) * 0.15;
		float slope = 0.61 + 0.55 * hash(vec2(n, x < center ? 3.0 : 7.0));
		ridge = max(ridge, altitude - abs(x - center) * slope);
	}
	return ridge + value_noise(vec2(x * 67.0, offset)) * 0.029
		+ 0.009 * value_noise(vec2(x * 218.0, 4.0));
}

// Staggered treetops on the far side of the valley.
float treeline(float x, float width, float seed) {
	float cell = x * width + seed;
	float spike = 1.0 - abs(fract(cell) * 2.0 - 1.0);
	return spike * (0.011 + 0.041 * hash(vec2(floor(cell), seed)));
}

// Each view has a different amount of sky above the valley.
uniform vec4 phase = vec4(1., 0., 0., 0.);
uniform vec4 orbit = vec4(0., 1., 1., 1.);

float stars(vec2 p) {
	vec2 cell = floor(p * 59.0);
	vec2 pos = fract(p * 59.0);
	float id = hash(cell);
	vec2 offset = vec2(hash(cell+45.0), hash(cell-31.0)) * 0.64 + 0.18;
	vec2 d = abs(pos - offset);
	float core = 1.0 - smoothstep(0.03, 0.09, length(d));
	float flare = step(min(d.x,d.y), 0.032) * step(max(d.x,d.y), 0.166);
	return step(0.72,id) * (0.42 + 0.58 * fract(id*17.0)) *
		max(core, flare * step(0.969, id));
}

void sky() {
	vec2 ray = EYEDIR.xy / max(0.01, -EYEDIR.z);
	vec2 p = floor(ray * 1080.0) / 1080.0;
	float day = phase.x;
	float dawn = phase.y;
	float dusk = phase.z;
	float sun = orbit.z;
	float high = high_sky;
	float y = (p.y + 0.075) / mix(0.102, 0.52, high);
	float v = floor(smoothstep(-0.08, 1.0, y) * 32.0) / 32.0;
	vec3 low = mix(vec3(0.255,0.41,0.59),vec3(0.80,0.952,0.977),day);
	vec3 top = mix(vec3(0.025,0.048,0.159),vec3(0.14,0.52,0.78),day);
	low = mix(low, vec3(1.0,0.76,0.63), dawn);
	low = mix(low, vec3(1.0,0.48,0.215), dusk);
	top = mix(top, vec3(0.45,0.43,0.71),dawn*dawn);
	top = mix(top, vec3(0.262,0.148,0.425),dusk);
	float warm = dawn + dusk;
	vec3 band = mix(vec3(0.965,0.547,0.65),vec3(0.88,0.245,0.32), dusk);
	vec3 paint = mix(low,top,v);
	paint = mix(paint,band,0.66 * warm*warm * (1.0-smoothstep(0.0,0.31,abs(v-0.34))));

	// The cliff hides the eastern horizon. Sunset reaches the western opening.
	float solar_x = orbit.x * (0.283 + 0.22 * orbit.y);
	float moon_x = 0.284 - 0.056 * orbit.x;
	vec2 center = vec2(mix(moon_x,solar_x,sun), -0.078 + high * 0.145);
	center.y += orbit.y * mix(0.057 + high * 0.286, 0.277 + high * 0.1, sun);
	float radius = mix(0.015,0.019,sun) * (1.0 + high * 0.84);
	vec2 local = (p - center) / radius;
	float disc = length(local);
	vec3 tint = mix(vec3(0.65,0.859,1.0),vec3(1.0,0.79,0.372),sun);
	float halo = (1.0-smoothstep(0.28,9.0,disc)) * (1.0-smoothstep(0.0,4.0,disc)*0.77);
	paint = mix(paint,tint,halo * 0.68 * orbit.w);
	float night = (1.0-day)*(1.0-0.82*warm);
	if (aurora>0.001) {
		paint += aurora*night*(curtain(p,veil_time,high)+0.51*curtain(p+vec2(0.11,-0.036),veil_time*0.65,high));
	}
	paint += stars(p) * vec3(0.86,0.91,1.0) * night * smoothstep(0.05,0.49,y);
	if (disc < 1.0) {
		float craters = value_noise(floor(local*7.0)*0.56);
		float maria = step(0.59,craters) * step(-0.32,local.x);
		vec3 moon = vec3(0.94,0.98,1.0) - vec3(0.12,0.073,0.02)*maria;
		paint = mix(paint,mix(moon,vec3(1.0,0.966,0.774),sun),orbit.w);
	}
	// Broken, horizontal streaks of cloud with a separate undershine.
	vec2 q = vec2(p.x+drift, floor(p.y * 550.0)/550.0);
	float cloud = 0.68*value_noise(q*vec2(9.0,82.0)+vec2(8.8,2.5))
		+ 0.32*value_noise(q*vec2(37.,163.));
	if (cloud > 0.59 && y > 0.12) {
		vec3 edge = mix(vec3(0.21,0.33,0.53),vec3(0.956,0.99,1.0),day);
		vec3 body = mix(vec3(0.095,0.16,0.323),vec3(0.698,0.87,0.958),day);
		edge = mix(edge,vec3(1.0,0.762,0.525),warm);
		body = mix(body,vec3(0.807,0.38,0.485),warm);
		paint = mix(paint,cloud < 0.637 ? edge : body, mix(0.33,0.74,day)*smoothstep(0.9,1.78,disc));
	}

	float x = p.x;
	float height = (p.y+0.079)/mix(0.21,1.06,high);
	float crest = peaks(x,0.006);
	// A broken, snow-capped saddle in the opening behind the nest.
	float saddle = max(0.264 - abs(x+0.016)*3.5, 0.23 - abs(x-0.014)*3.0);
	crest = max(crest, saddle + 0.028*value_noise(vec2(x*187.0,6.9)));
	if (height < crest) {
		float folds = value_noise(vec2((x + height * 0.47)*21.0, height*4.0));
		float jag = value_noise(vec2(x*66.0,height*37.0));
		float rim = step(0.54, 0.69*folds + 0.31*jag);
		vec3 rock = mix(vec3(0.093,0.158,0.30),vec3(0.29,0.56,0.695),day);
		rock = mix(rock,vec3(0.46,0.275,0.461),warm);
		paint = mix(rock,low,0.11 + 0.15 * rim);
		if (height > 0.112+0.05*jag && crest-height < 0.014+0.049*folds)
			paint = mix(paint,mix(low, tint,0.27),0.48 + 0.31*rim);
	}
	float ridge = peaks(x,0.080)*0.58 - 0.018;
	if (height < ridge + 0.07) {
		float trees = ridge + treeline(x,122.0,1.82) + (value_noise(vec2(72.*x,2.))-0.46)*0.048;
		float near = ridge - 0.078 + treeline(x,86.0,5.13) + (value_noise(vec2(41.*x,3.))-0.5)*0.092;
		vec3 pine = mix(vec3(0.056,0.118,0.235),vec3(0.176,0.411,0.492),day);
		pine = mix(pine,vec3(0.29,0.204,0.365),warm);
		if (height < trees) {
			paint = mix(pine, low, 0.12 + 0.29*smoothstep(0.0,0.13,trees-height));
		}
		if (height < near) {
			paint = mix(pine, low, 0.24*smoothstep(0.0,0.096,near-height));
		}
	}
	COLOR = mix(paint,vec3(0.195,0.253,0.33)*(0.11+day*0.8)*(0.45+0.73*cloud),overcast);
}
