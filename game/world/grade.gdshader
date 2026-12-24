shader_type canvas_item;
// The last touch on the finished picture, one world pixel at a time: a little more contrast and
// color in the middle tones, and corners that fall back so the eye goes to the pond.

global uniform vec4 grove_phase;
// Below 1 while an older picture dissolves into the live one. See pixel_view.gd.
uniform float fade = 1.0;

void fragment() {
	vec4 paint = texture(TEXTURE, UV);
	vec2 spot = (floor(UV / TEXTURE_PIXEL_SIZE) + 0.5) * TEXTURE_PIXEL_SIZE - 0.5;
	vec3 tone = clamp(paint.rgb, 0.0, 1.0);
	// Eyes get used to the dark. After sunset the deep tones open up and the moonlit ones stay.
	tone = mix(tone, pow(tone, vec3(0.80, 0.80, 0.84)), 1.0 - grove_phase.x);
	tone = mix(tone, tone * tone * (3.0 - 2.0 * tone), 0.18);
	tone = mix(vec3(dot(tone, vec3(0.30, 0.59, 0.11))), tone, 1.07);
	float corner = smoothstep(0.34, 0.74, length(spot * vec2(0.96, 0.90)));
	tone *= mix(vec3(1.0), vec3(0.66, 0.72, 0.84), corner * 0.62);
	COLOR = vec4(tone, paint.a * fade);
}
