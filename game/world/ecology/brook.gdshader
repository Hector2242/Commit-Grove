shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://world/shaders/palette.gdshaderinc"
#include "res://world/shaders/daylight.gdshaderinc"
#include "res://world/water/moonwater.gdshaderinc"
#include "res://world/shaders/noise.gdshaderinc"
global uniform float world_time;

void fragment() {
	vec2 flow = vec2(UV.x,UV.y+world_time*0.57);
	float edge = abs(2.*UV.x-1.);
	float pour = COLOR.r;
	float pool = COLOR.g;
	float wave = value_noise(flow*vec2(11.73,4.68));
	float foam = value_noise(flow*vec2(9.5,13.68));
	int band = edge>0.76 ? 4 : (edge>0.34 ? 3 : 2);
	vec3 water = pal(WATER,band);
	float froth = smoothstep(0.91,1.02,foam+0.44*pool+0.23*pour);
	float rim = smoothstep(0.965,1.04,edge+0.19*foam);
	float shine = max(froth,max(rim,smoothstep(0.81,0.94,wave)));
	water = mix(water,pal(WATER,5),smoothstep(0.51,0.63,wave)*pour);
	water = mix(water,pal(WATER,6),shine);
	float glint = smoothstep(0.52,0.85,wave)*pour;
	vec3 night = moonwater(0.13+0.49*pour+0.14*wave+0.4*shine,0.55*shine+0.39*glint);
	ALBEDO = mix(night,water*vec3(0.84,0.94,0.96),grove_phase.x);
}
