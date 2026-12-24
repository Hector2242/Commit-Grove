// One wind for everything that grows. Gusts cross the valley as broad fronts with smaller ones
// riding on them, so the grass, the reeds and the crowns answer one after the other as a gust
// passes. wind_direction and wind_strength are shader globals. Needs noise.gdshaderinc.
global uniform vec2 wind_direction;
global uniform float wind_strength;

const float SQUALL_SPEED = 4.4;

// How many meters ago the front of the last strong gust went through here. Below 0 it has yet to come.
// The second number tells one gust from the next.
vec2 since_front(vec2 q, float time) {
	const float APART = 47.0;
	float bent = 6.5 * (value_noise(vec2(q.y * 0.105 + 7.0, time * 0.07)) - 0.5) + 1.9 * (value_noise(vec2(q.y * 0.47, time * 0.21 + 9.0)) - 0.5);
	float lap = (time * SQUALL_SPEED - q.x + bent) / APART;
	float own = hash(vec2(floor(lap), 3.0));
	return vec2((fract(lap) - 0.05 - 0.30 * own) * APART, own);
}

// The front of a strong gust: a bent, ragged line that runs right across the valley every ten seconds
// or so, steep on its leading side and with a long tail behind it. Just ahead of it the air is drawn in
// and everything dips the other way. `q` is meters down and across the wind. Gives the push and the dip.
vec2 squall(vec2 q, float time) {
	vec2 passed = since_front(q, time);
	float behind = passed.x;
	float own = passed.y;
	float ragged = 0.42 + 0.95 * value_noise(vec2(q.x * 0.20 - time * 0.86, q.y * 0.26 + 9.0 * own));
	return vec2(smoothstep(0.0, 0.8, behind) * exp(-max(behind - 0.8, 0.0) / 2.5), smoothstep(-2.0, -0.5, behind) * smoothstep(0.35, -0.15, behind)) * min(ragged, 1.0);
}

// How hard the wind pushes here, from 0 in a lull, and how much of that is the front of a strong gust.
// The third is the dip that runs ahead of it.
vec3 gusts(vec2 xz, float time) {
	vec2 q = vec2(dot(xz, wind_direction), dot(xz, vec2(-wind_direction.y, wind_direction.x)));
	float broad = value_noise(vec2(q.x * 0.115 - time * 0.42, q.y * 0.075 + 3.0));
	float flurry = value_noise(vec2(q.x * 0.46 - time * 1.35, q.y * 0.24 + 11.0));
	vec2 front = squall(q, time);
	return vec3(min(0.80 * smoothstep(0.24, 0.84, broad * 0.66 + flurry * 0.34) + 0.72 * front.x, 1.15), front);
}

float gust(vec2 xz, float time) {
	return gusts(xz, time).x;
}

// The waves that run through long grass while a gust lies on it, 0 in a trough and 1 on a crest.
// They bend and break up on the way, so no two of them look the same.
float swell(vec2 xz, float time) {
	vec2 q = vec2(dot(xz, wind_direction), dot(xz, vec2(-wind_direction.y, wind_direction.x)));
	float bent = 5.0 * value_noise(vec2(q.x * 0.17 - time * 0.36, q.y * 0.16 + 40.0)) + 1.6 * value_noise(vec2(q.x * 0.6 - time * 1.1, q.y * 0.55));
	return smoothstep(-0.05, 0.98, sin(q.x * 1.45 - time * 4.6 + bent));
}

// How far a point bends along the wind, in the plant's own units.
// height_share is 0 at the root and 1 where the plant sways fully, so roots never move.
// lag delays the motion: grass moves first, leaves and branches follow.
float wind_bend(vec3 world_root, float height_share, float amount, float lag, float time) {
	float phase = hash(floor(world_root.xz * 4.0)) * 6.283;
	float push = gust(world_root.xz, time - lag * 0.6);
	// It leans with the gust and rocks back against it.
	float rock = sin(time * (2.3 - lag) + phase) * 0.62 + sin(time * (3.9 - 1.4 * lag) + phase * 1.7) * 0.38;
	return amount * wind_strength * (1.15 * push + (0.28 + 0.62 * push) * rock) * height_share * height_share;
}

// The wind direction in the plant's own space, so a turned or scaled plant still bends downwind.
vec3 wind_axis(mat4 model) {
	return normalize(inverse(mat3(model)) * vec3(wind_direction.x, 0.0, wind_direction.y));
}
