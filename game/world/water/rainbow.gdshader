shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_add;
// The bow that stands in the spray of the falls. It has no edges: every color runs into the next,
// and the bow is only there where a puff of spray happens to be.
#include "res://world/shaders/noise.gdshaderinc"
global uniform float world_time;
uniform float strength = 0.0;
varying vec2 spot;

void vertex() {
	spot = VERTEX.xy;
}

void fragment() {
	float radius = length(spot);
	float band = (radius - 1.95) / 0.72;
	// Violet inside, red outside.
	vec3 bow = vec3(exp(-pow((band - 0.80) * 4.2, 2.0)) + 0.35 * exp(-pow((band - 0.12) * 6.0, 2.0)),
		exp(-pow((band - 0.54) * 4.6, 2.0)), exp(-pow((band - 0.26) * 4.6, 2.0)));
	float spray = smoothstep(0.18, 0.86, value_noise(spot * vec2(0.9, 1.2) + vec2(world_time * 0.21, -world_time * 0.34)));
	// Its feet are lost in the pond and its crown in the falling water.
	float ends = smoothstep(0.25, 1.65, spot.y) * smoothstep(0.35, 1.25, abs(spot.x));
	ALBEDO = bow * strength * (0.20 + 0.80 * spray) * ends * 0.21;
	FOG = vec4(0.0);
}
