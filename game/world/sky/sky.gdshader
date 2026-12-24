shader_type sky;
#include "res://world/shaders/noise.gdshaderinc"

// A tall display exposes the sky above the small opening seen in landscape.
uniform float drift = 0.;
uniform float overcast = 0.;
uniform float gloom = 0.;
// Distant lightning behind the cloud, 0 to 1.
uniform float flash = 0.;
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

float billow(vec2 p) {
	return 1.0 - abs(value_noise(p) * 2.0 - 1.0);
}

// Heaped clouds, each one a thing of its own: broad or small, high or low, with round towers on a
// level base that frays into the air below it. Returns how solid it is and how much light falls on it.
// `apart` is how far apart they float, in heights, and `share` how many of the places are taken.
vec2 cumulus(vec2 p, float base, float size, float seed, float move, float apart, float share) {
	float x = p.x / size + seed + move / size;
	float place = x / apart;
	vec2 seen = vec2(0.0);
	for (int k = -1; k <= 1; k++) {
		float id = floor(place) + float(k);
		vec4 own = vec4(hash(vec2(id, seed)), hash(vec2(id, seed + 3.1)), hash(vec2(id, seed + 7.7)), hash(vec2(id, seed + 11.3)));
		if (own.x > share) continue;
		// Small ones between big ones, and none at the height of its neighbor, or they line up in rows.
		float bulk = 0.55 + 0.75 * own.y * own.y;
		float wide = 1.05 * bulk / apart;
		float u = (place - id - 0.5 - 0.40 * (own.z - 0.5)) / wide;
		float h = ((p.y - base) / (size * 0.40) - 2.2 * (own.w - 0.35)) / bulk;
		if (abs(u) > 1.15 || h < -0.5 || h > 1.9) continue;
		// A few towers of uneven height under one round outline.
		float dome = sqrt(max(0.0, 1.0 - u * u));
		float top = dome * (0.24 + 0.98 * value_noise(vec2(x * 1.9, seed + 3.0 + id)) * (0.50 + 0.75 * own.y));
		vec2 q = vec2(x * 3.4, h * 1.9 - move * 1.4);
		float puff = 0.52 * billow(q) + 0.30 * billow(q * 2.1 + 4.0) + 0.18 * billow(q * 4.4 + 9.0);
		float body = min(top - h + (puff - 0.55) * 0.60, 2.7 * h + 0.30 * dome + (puff - 0.52) * 0.50);
		// The side toward the light, and every round top, is bright. The folds and the base stay cool.
		float above = 0.52 * billow(q + vec2(0.10, 0.42)) + 0.30 * billow(q * 2.1 + vec2(4.2, 4.6)) + 0.18 * billow(q * 4.4 + 9.0);
		float light = 0.60 + 1.15 * (puff - above) + 0.72 * (h - 0.42 * top);
		light = (floor(light * 6.0) + smoothstep(0.15, 0.85, fract(light * 6.0))) / 6.0;
		// Thin at the rim, where the sky shows through it.
		float solid = smoothstep(-0.04, 0.15, body + 0.11 * (value_noise(p * vec2(150.0, 210.0) + own.z * 9.0) - 0.5));
		seen.y = mix(seen.y, clamp(light, 0.0, 1.0), solid);
		seen.x = max(seen.x, solid);
	}
	return seen;
}

float ceiling_cloud(vec2 q) {
	vec2 torn = q + vec2(0.034, 0.022) * (vec2(value_noise(q*vec2(10.0,24.0)+vec2(5.0,drift*6.0)), value_noise(q*vec2(8.0,20.0)+vec2(31.0,drift*5.0))) - 0.5);
	return 0.56*value_noise(torn*vec2(5.4,14.0)+vec2(3.1,drift*9.0)) + 0.27*value_noise(torn*vec2(14.0,33.0)+17.0) + 0.17*value_noise(torn*vec2(37.0,82.0)+vec2(0.0,drift*14.0));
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
	// Two banks of fair-weather cloud, one low and far and one high and near, and a thin veil above.
	// They are gone behind the ceiling when that closes.
	float tall = mix(1.0, 3.4, high);
	float fair = 1.0 - smoothstep(0.12, 0.62, overcast);
	vec3 lit = mix(vec3(0.27,0.39,0.60),vec3(1.0,0.995,0.965),day);
	vec3 shaded = mix(vec3(0.085,0.145,0.29),vec3(0.565,0.735,0.885),day);
	lit = mix(lit,vec3(1.0,0.800,0.620),warm);
	shaded = mix(shaded,vec3(0.660,0.360,0.500),warm);
	float drifted = drift + veil_time * 0.0;
	float wisp = value_noise(vec2(p.x*7.0+drifted*0.6, p.y*64.0/tall)) * 0.6 + value_noise(vec2(p.x*19.0+drifted*0.9, p.y*150.0/tall)) * 0.4;
	paint = mix(paint,lit,0.34*smoothstep(0.52,0.80,wisp)*smoothstep(0.35,0.9,y));
	if (fair > 0.0) {
		vec2 far_bank = cumulus(p, 0.0010*tall, 0.034*tall, 3.7, drifted*0.55, 3.4, 0.68);
		paint = mix(paint,mix(mix(shaded,low,0.42),mix(lit,low,0.22),far_bank.y),far_bank.x*0.88*fair*smoothstep(0.5,1.3,disc));
		vec2 mid_bank = cumulus(p, 0.0120*tall, 0.066*tall, 27.9, drifted*0.8, 3.1, 0.70);
		paint = mix(paint,mix(mix(shaded,low,0.16),mix(lit,low,0.08),mid_bank.y),mid_bank.x*0.93*fair*smoothstep(0.6,1.5,disc));
		vec2 near_bank = cumulus(p, 0.0230*tall, 0.128*tall, 14.6, drifted*1.25, 2.9, 0.78);
		paint = mix(paint,mix(shaded,lit,near_bank.y),near_bank.x*0.95*fair*smoothstep(0.7,1.6,disc));
	}
	vec2 q = vec2(p.x+drift, floor(p.y * 550.0)/550.0);
	float cloud = 0.68*value_noise(q*vec2(9.0,82.0)+vec2(8.8,2.5))
		+ 0.32*value_noise(q*vec2(37.,163.));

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
	// Overcast is a low, torn ceiling with a paler gap along the horizon.
	// Heavy masses with ragged bellies that hang into each other, lit a little along their upper rims.
	float shelf = 0.0;
	float layer = 0.0;
	vec3 gray = vec3(0.0);
	if (overcast > 0.0) {
		shelf = ceiling_cloud(q);
		float rim = clamp((shelf - ceiling_cloud(q + vec2(0.004, 0.0075))) * 6.0, -1.0, 1.0);
		layer = floor((0.86*shelf + 0.14*cloud + 0.10*rim)*11.0 + 0.5 + 0.7*(hash(floor(p*540.0)) - 0.5))/11.0;
		gray = mix(vec3(0.052,0.078,0.125),vec3(0.40,0.455,0.515),day)*(0.46+1.02*layer);
	}
	gray = mix(gray,mix(vec3(0.10,0.145,0.21),vec3(0.60,0.655,0.70),day)*(1.0-0.24*gloom),0.62*(1.0-smoothstep(0.02,0.42,y)));
	gray = mix(gray,gray*vec3(1.14,0.88,0.80),warm*0.6);
	float lit_cell = exp(-26.0*pow(p.x-0.16,2.0))*(0.35+0.9*layer);
	gray += flash*vec3(0.42,0.49,0.62)*lit_cell;
	float ground_mix = height < max(crest,ridge + 0.07) ? 0.80 : 1.0;
	COLOR = mix(paint,gray,overcast*ground_mix);
}
