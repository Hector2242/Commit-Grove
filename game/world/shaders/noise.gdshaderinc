// Cheap repeatable randomness. hash gives every grid cell its own value between 0 and 1.
// value_noise blends neighboring cells into soft blobs.
float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float back = mix(hash(cell), hash(cell + vec2(1.0, 0.0)), f.x);
	float front = mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), f.x);
	return mix(back, front, f.y);
}
