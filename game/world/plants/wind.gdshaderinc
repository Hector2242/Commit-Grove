// One wind for every plant. Gusts roll across the land along wind_direction, so neighbors move
// together but never in lockstep. wind_direction and wind_strength are shader globals
// (Project Settings > Globals > Shader Globals).
global uniform vec2 wind_direction;
global uniform float wind_strength;

// How far a point bends along the wind, in the plant's own units.
// height_share is 0 at the root and 1 where the plant sways fully, so roots never move.
// lag delays the motion: grass moves first, leaves and branches follow.
float wind_bend(vec3 world_root, float height_share, float amount, float lag, float time) {
	float along = dot(world_root.xz, wind_direction);
	float phase = hash(floor(world_root.xz * 4.0)) * 6.283;
	float swell = 0.6 + 0.4 * sin(time * 0.7 - along * 0.15);
	float sway = sin(time * 1.9 - along * 0.6 - lag + phase * 0.3) * 0.7 + sin(time * 3.1 - along * 1.3 - lag * 1.5 + phase) * 0.3;
	return amount * wind_strength * swell * sway * height_share * height_share;
}

// The wind direction in the plant's own space, so a turned or scaled plant still bends downwind.
vec3 wind_axis(mat4 model) {
	return normalize(inverse(mat3(model)) * vec3(wind_direction.x, 0.0, wind_direction.y));
}
