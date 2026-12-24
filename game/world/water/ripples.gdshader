shader_type canvas_item;
render_mode blend_add, unshaded;
// One ring on the pond. The graphics card grows it from its birth time, so it moves on every
// frame however fast the screen is. Red adds the crests and green the hollows between them.
uniform float clock;
uniform float meter; // pixels in this picture for one meter of water
uniform float widen = 1.0;

varying vec2 spot;
varying flat vec4 ring; // radius, half width of the wave train, waves per meter, height
varying flat float own;
// The way whoever made this ring was going, and how much of the ring that leaves: 1 all of it, 0 only
// the two short pieces that join their neighbors in the arms of a wake.
varying flat vec2 course;
varying flat float whole_ring;

const float ROUND = 32.0; // the clock starts over, because these numbers are stored in short floats

void vertex() {
	// Birth, spreading speed, lifetime, and the height the ring starts with.
	float age = mod(clock - INSTANCE_CUSTOM.x + ROUND, ROUND);
	float share = age / max(INSTANCE_CUSTOM.z, 0.01);
	float radius = COLOR.g + INSTANCE_CUSTOM.y * age;
	// Narrow, so a ring is one clean crest with a faint hollow on either side and not a set of stripes.
	float width = COLOR.r * (0.38 + 0.34 * share) * widen;
	// A ring thins as it stretches, and dies out before it is dropped.
	float height = INSTANCE_CUSTOM.w * smoothstep(0.0, 0.07, age) * pow(max(0.0, 1.0 - share), 1.55)
		/ sqrt(1.0 + radius * 1.6);
	if (share >= 1.0) height = 0.0;
	course = vec2(cos(COLOR.b), sin(COLOR.b));
	whole_ring = COLOR.a;
	// Right behind the tail the water is only broken. The arms part from each other further back.
	height *= mix(smoothstep(0.03, 0.17, radius), 1.0, whole_ring);
	ring = vec4(radius, width, 6.2832 / max(COLOR.r, 0.02), height);
	// Rings that come one right after the other keep the same shape, so that they add up to a wake.
	own = 1.9 * INSTANCE_CUSTOM.x + 13.7 * COLOR.r;
	float reach = height > 0.0 ? radius + width * 2.2 : 0.0;
	spot = VERTEX * reach;
	VERTEX = spot * meter;
}

void fragment() {
	// Water is never still enough for a perfect circle. A ring bulges here, lags there, and breaks up
	// into arcs as it grows.
	float round_it = atan(spot.y, spot.x);
	float grown = smoothstep(0.10, 0.75, ring.x);
	float off = length(spot) - ring.x * (1.0 + 0.055 * grown * sin(round_it * 2.0 + own) + 0.035 * grown * sin(round_it * 3.0 - own * 1.7));
	float whole = 1.0 - 0.94 * grown * smoothstep(-0.45, 0.45, sin(round_it * 2.0 + own * 2.3) * 0.6 + sin(round_it * 5.0 - own) * 0.4);
	// The water ahead has been left behind already, and the place where it set off keeps no loop.
	float arms = 1.0 - smoothstep(0.10, 0.34, abs(dot(spot / max(length(spot), 0.001), course) - 0.36));
	whole = mix(arms, whole, whole_ring);
	float wave = cos(off * ring.z) * exp(-off * off / (ring.y * ring.y)) * ring.w * whole;
	COLOR = vec4(max(wave, 0.0), max(-wave, 0.0), 0.0, 1.0);
}
