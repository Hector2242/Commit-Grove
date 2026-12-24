// A far place as the viewer sees it: right and up in pixels of the sharp picture. The camera never
// moves, so whatever is painted by it stays where it is.
vec2 as_seen(vec3 world) {
	return vec2(world.x, world.y - 12.0) * (911.0 / (30.65 - world.z));
}

// The color of the meadow at one place in the world. The ground asks here and so does every
// blade of grass that stands on it, which is why the grass has no edge where it meets the ground.
// Needs noise.gdshaderinc.
vec3 turf(vec3 world) {
	// Let height count too, or the pattern would smear down every steep bank.
	vec2 xz = world.xz + world.y * vec2(-0.45, -0.62);
	float tone = 0.60 * value_noise(xz * vec2(0.105, 0.17) + 2.0) + 0.40 * value_noise(xz * vec2(0.43, 0.70) + 9.0);
	if (world.z < -19.0) {
		vec2 seen = as_seen(world);
		float far = 0.62 * value_noise(seen * vec2(0.028, 0.060) + 2.0) + 0.38 * value_noise(seen * vec2(0.10, 0.19) + 9.0);
		tone = mix(tone, floor(far * 6.0 + 0.5) / 6.0, smoothstep(-19.0, -23.0, world.z));
	}
	vec3 paint = mix(vec3(0.150,0.330,0.170), vec3(0.262,0.478,0.185), smoothstep(0.20, 0.48, tone));
	paint = mix(paint, vec3(0.445,0.625,0.225), smoothstep(0.46, 0.78, tone));
	float straw = value_noise(xz * vec2(0.23, 0.33) + 31.0);
	return mix(paint, vec3(0.640,0.640,0.290), 0.34 * smoothstep(0.62, 0.86, straw));
}
