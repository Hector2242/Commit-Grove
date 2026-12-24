shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://world/shaders/daylight.gdshaderinc"
uniform vec3 swatches[14];
uniform float stage;
uniform float clock;
uniform float gust;
uniform bool border = false;
varying vec3 paint;

void vertex() {
	vec3 root = CUSTOM0.xyz;
	float phase = CUSTOM0.w;
	vec3 joint = CUSTOM1.xyz;
	float part = CUSTOM1.w;
	float age = stage - phase * 0.44;
	if (border) {
		age = 5.0 * clamp(stage - round(phase*6.0),0.0,1.0);
	}
	float leaves = smoothstep(0.0, 1.95, age);
	float stem = smoothstep(0.68, 3.38, age);
	float bud = smoothstep(1.57, 2.72, age);
	float open = smoothstep(2.3 + phase * 1.43, 3.21 + phase * 1.32, age);
	// The blooms close and bow under snow, and open again with the thaw.
	float chill = smoothstep(0.25, 0.85, grove_weather.z);
	open *= 1.0 - 0.72 * chill;
	stem *= 1.0 - 0.30 * chill;
	paint = swatches[int(UV.x + 0.5)];
	vec3 p = VERTEX - root;
	if (part < 0.5) {
		p *= stem;
	} else {
		vec3 blade = VERTEX - joint;
		if (part < 1.5) {
			float unfurl = mix(0.21, 1.0, leaves);
			blade.y += length(blade.xz) * (1.0 - unfurl);
			blade.xz *= unfurl;
			blade *= sqrt(leaves);
		} else if (part < 2.5) {
			// Fold petals upward into a green bud, then turn them out.
			blade.y += length(blade.xz) * (1.0 - open) * 0.87;
			blade.xz *= mix(0.26, 1.0, open);
			blade *= bud;
			paint = mix(swatches[2], paint, 0.24 * bud + 0.76 * open);
		} else {
			blade *= open;
		}
		p = (joint - root) * stem + blade;
	}
	float wind = 0.037 * sin(clock * 1.83 + root.x * 2.5 + root.z) + 0.013 * sin(clock * 3.1 + phase * 4.0);
	p.x += (wind - gust * 0.12) * p.y * p.y;
	VERTEX = root + p * (border ? 0.67 : 1.0);
}

void fragment() {
	ALBEDO = mix(paint, vec3(0.76,0.85,0.92), 0.55 * grove_weather.z) * sky_fill();
}
