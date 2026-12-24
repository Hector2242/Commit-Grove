// Random numbers that never settle into a pattern. Every particle throws new ones each time it
// starts over, from its own number and how often it has started, so no drop falls the same way
// twice. This is the PCG hash by O'Neill, run on whole numbers.
uint shuffled(uint v) {
	uint state = v * 747796405u + 2891336453u;
	uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
	return (word >> 22u) ^ word;
}

// Four numbers from 0 to 1 for one throw of one particle.
vec4 dice(int particle, int throw_number) {
	uint a = shuffled(uint(particle) + shuffled(uint(throw_number)));
	uint b = shuffled(a);
	uint c = shuffled(b);
	uint d = shuffled(c);
	return vec4(uvec4(a, b, c, d) >> 8u) / 16777215.0;
}
