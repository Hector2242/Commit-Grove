shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix;
#include "res://world/shaders/palette.gdshaderinc"
#include "res://world/shaders/noise.gdshaderinc"
#include "res://world/shaders/daylight.gdshaderinc"
#include "res://world/water/moonwater.gdshaderinc"
global uniform float world_time;

// UV.y follows travel time along the stream. The crest is zero.
// Several small arcs break up the hard edge where the stream hits the pond.
bool spray(float x, float y, float t) {
	float side = step(0.5, x);
	vec2 p = vec2(abs(x - 0.5) - 0.5, (1.0 - y) * 8.0);
	for (int i = 0; i < 7; i++) {
		float id = float(i) + side * 7.0;
		float seed = hash(vec2(id, 1.0));
		float phase = fract(t * (1.8 - seed * 0.6) + id * 0.37);
		float height = (0.12 + seed * 0.42) * 4.0 * phase * (1.0 - phase);
		float reach = phase * (0.19 + 0.42 * hash(vec2(id, 2.0)));
		vec2 delta = abs(p - vec2(reach - 0.08, height));
		if (delta.x < 0.032 && delta.y < 0.043) return true;
	}
	return false;
}

void fragment() {
	float t = world_time;
	float y = UV.y;
	float x = UV.x;
	float side = min(x, 1.0 - x);
	// UV.y measures time in free fall. Carry ribbons continuously across
	// the crest, with fine filaments moving a little faster than the sheet.
	float drop = y - t*0.365;
	float bend = value_noise(vec2(x*4.,drop*3.));
	float lane = x*12. + 0.55*(bend-0.5);
	float flow = value_noise(vec2(lane,drop*6.4));
	float threads = value_noise(vec2(lane*2.45, (y-t*0.427)*11.1));
	float foam = value_noise(vec2(lane*1.7,drop*24.));
	float fringe = 0.018 + 0.033*threads;
	if (side < fringe && (y < 0.92 || !spray(x, y, t))) discard;
	float streak = 0.74*flow + 0.26*threads;
	float shade = 4.0 + smoothstep(0.31,0.39,streak) + smoothstep(0.55,0.63,streak);
	if (y < 0.0) {
		shade = mix(2.45+1.8*smoothstep(0.42,0.61,streak),shade,smoothstep(-0.12,0.,y));
	}
	float crest = 1.-smoothstep(0.018,0.042,abs(y+0.01)-0.037*threads);
	shade = mix(shade,6.+smoothstep(0.38,0.58,foam),crest);
	shade = mix(min(shade,3.15),shade,smoothstep(0.052,0.139,side));
	shade = mix(shade,7.,smoothstep(0.90,0.96,y+0.105*(foam-0.5)));
	if (side < fringe) shade = 7.;
	float edge = smoothstep(0.3,1.0,x + 0.12*sin(y*9.7-t*1.48));
	int band = int(shade);
	vec3 spray_color = mix(pal(WATER,band),pal(WATER,min(7,band+1)),fract(shade));
	vec3 silver = moonwater((shade-3.)*0.25,(0.15+0.85*edge)*smoothstep(5.25,5.94,shade));
	vec3 sunlight = spray_color * mix(vec3(1.0),vec3(1.01,0.797,0.666),grove_phase.z);
	sunlight += vec3(0.142,0.032,0.047)*grove_phase.y;
	ALBEDO = mix(silver,sunlight,grove_phase.x);
	ALPHA = 0.97;
}
