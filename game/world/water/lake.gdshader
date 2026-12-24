shader_type spatial;
render_mode blend_mix, specular_disabled;
// The pond. Its body gets its color from the depth, read from the terrain's height texture. On top
// lie the reflections from the mirror camera, bent by three sets of waves: the breeze, the plunge
// of the falls, and the rings that ripples.gd draws for everything that touches the water.
#include "res://world/shaders/palette.gdshaderinc"
#include "res://world/shaders/pixel_light.gdshaderinc"
#include "res://world/shaders/noise.gdshaderinc"
global uniform float world_time;
global uniform float wind_strength;
uniform float rainfall = 0.;
uniform float aurora = 0.;

// world.gd copies these from the Terrain node.
uniform sampler2D ground_height : filter_linear, repeat_disable;
uniform vec4 ground_area;
// Crests in red, hollows in green, over ripple_area (x, z, width, depth).
uniform sampler2D ripples : filter_linear, repeat_disable, hint_default_black;
uniform vec4 ripple_area = vec4(0.0, 0.0, 1.0, 1.0);
uniform sampler2D mirror : filter_linear, repeat_disable, hint_default_black;
uniform float reflecting = 0.0;

// Where the falls land and where the pond drains, as world x and z.
const vec2 INLET = vec2(-8.6, -11.5);
const vec2 OUTLET = vec2(6.42, -4.95);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float ground_y(vec2 xz) {
	vec2 size = vec2(textureSize(ground_height, 0));
	vec2 uv = ((xz - ground_area.xy) / ground_area.zw * (size - 1.0) + 0.5) / size;
	return texture(ground_height, uv).r;
}

// Low waves wander with the breeze. They are longer across the view than along it.
float chop(vec2 p, float t) {
	return 0.70 * value_noise(p * vec2(0.62, 1.30) + t * vec2(-0.30, 0.19))
		+ 0.30 * value_noise(p * vec2(1.55, 3.1) + t * vec2(0.42, -0.47) + 17.0);
}

float ring_height(vec2 uv) {
	vec2 h = texture(ripples, uv).rg;
	return h.r - h.g;
}

// Sunlight focused on the sand by the waves above it: thin bright lines that keep joining and parting.
float caustic(vec2 p, float t) {
	p += 0.34 * vec2(value_noise(p * 1.1 + t * 0.27), value_noise(p * 1.1 - t * 0.23 + 9.0));
	float a = abs(value_noise(p * 2.0 + t * vec2(0.21, -0.16)) - 0.5);
	float b = abs(value_noise(p * 2.7 - t * vec2(0.17, 0.22) + 4.0) - 0.5);
	return pow(1.0 - clamp(min(a, b) * 7.0, 0.0, 1.0), 2.0);
}

void fragment() {
	vec2 p = world_pos.xz;
	float t = world_time;
	float depth = world_pos.y - ground_y(p);
	float daylight = grove_phase.x;
	float morning = grove_phase.y;
	float sunset = grove_phase.z;
	float moon = (1.0 - grove_orbit.z) * grove_orbit.w;
	float ice = 0.0;
	// 0 where the ice is thick and white, 1 at its edge, where the dark water shows through.
	float thin = 0.0;
	if (grove_weather.z > 0.0) {
		// Ice grows in from the bank. The deep middle and the plunge pool stay open.
		vec2 cell = (floor(p * vec2(12.0, 6.0)) + 0.5) / vec2(12.0, 6.0);
		// The falls keep a ragged lead open from where they land to the deep middle.
		vec2 lead = vec2(6.4, 8.6);
		float along_lead = clamp(dot(cell - INLET, lead) / dot(lead, lead), 0.0, 1.0);
		float aside = length((cell - INLET - lead * along_lead) * vec2(1.0, 1.25)) + 1.2 * (value_noise(cell * 0.95 + 30.0) - 0.5) + 0.7 * (value_noise(cell * 2.7 + 4.0) - 0.5);
		float limit = grove_weather.z * (1.15 + 0.55 * value_noise(cell * 0.8)) * smoothstep(1.7, 3.3, aside);
		ice = step(depth, limit * 0.86);
		thin = smoothstep(0.42, 1.0, depth / max(limit * 0.86, 0.01));
	}
	float open = 1.0 - ice;

	// The slope of the surface, from all three sets of waves.
	float breeze = 0.55 + 0.30 * wind_strength + 0.55 * rainfall;
	const float NEAR = 0.07;
	float here = chop(p, t);
	vec2 slope = vec2(chop(p + vec2(NEAR, 0.0), t) - here, chop(p + vec2(0.0, NEAR), t) - here) / NEAR * 0.085 * breeze;
	vec2 from_inlet = p - INLET;
	float far = length(from_inlet * vec2(1.0, 1.1));
	float wobble = value_noise(p * 1.3 + vec2(0.0, t * 0.3));
	// The swell from the falls comes in bows of different length, not in full rings.
	vec2 ray = from_inlet / max(far, 0.1);
	float bow = value_noise(ray * 2.6 + vec2(far * 0.35 - t * 0.26, 7.0));
	float roll = cos(far * 5.6 - t * 4.2 + wobble * 4.4 + bow * 3.0) * smoothstep(0.9, 2.3, far) * (1.0 - smoothstep(2.4, 8.5, far)) * (0.25 + 1.15 * smoothstep(0.30, 0.72, bow));
	slope += from_inlet / max(far, 0.1) * roll * 0.17;
	vec2 uv = (p - ripple_area.xy) / ripple_area.zw;
	vec2 texel = 1.0 / vec2(textureSize(ripples, 0));
	vec2 rings = vec2(ring_height(uv + vec2(texel.x, 0.0)) - ring_height(uv - vec2(texel.x, 0.0)),
		ring_height(uv + vec2(0.0, texel.y)) - ring_height(uv - vec2(0.0, texel.y)));
	slope += rings * 1.15;
	slope *= open * smoothstep(0.0, 0.12, depth);

	// Clear over the sand, turquoise on the shelf, deep and cool in the middle.
	float reach = depth + 0.30 * (here - 0.5);
	vec3 body = mix(vec3(0.62,0.86,0.72), vec3(0.24,0.74,0.72), smoothstep(0.02, 0.42, reach));
	body = mix(body, vec3(0.075,0.545,0.615), smoothstep(0.30, 1.05, reach));
	body = mix(body, vec3(0.030,0.345,0.480), smoothstep(0.85, 2.3, reach));
	float web = caustic(p * vec2(1.0, 1.35), t) * (1.0 - smoothstep(0.55, 1.5, depth)) * smoothstep(0.03, 0.2, depth);
	body += vec3(0.24,0.25,0.17) * web * (1.0 - 0.8 * grove_weather.x);
	vec3 dark_body = mix(vec3(0.060,0.190,0.300), vec3(0.014,0.066,0.150), smoothstep(0.1, 1.7, reach));

	// The mirror's picture, pulled about by the slope. It is upside down, so v runs the other way.
	float distance_away = -VERTEX.z;
	vec2 bend = slope * vec2(0.55, 1.5) / distance_away * 3.2;
	vec2 look = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + vec2(bend.x, bend.y);
	float smear = 0.012 + 0.020 * rainfall;
	vec3 seen = (texture(mirror, look).rgb * 2.0 + texture(mirror, look + vec2(0.0, smear * here)).rgb
		+ texture(mirror, look - vec2(0.0, smear * (1.0 - here))).rgb) * 0.25;
	// The falls stand in the pond as a white column. The swell they send out tears it into pieces, more
	// and more of them the further it reaches from their foot.
	float column = 1.0 - smoothstep(0.75, 1.35, abs(p.x + 0.191 * (2.8 + 0.972 * (30.65 - p.y))));
	if (column > 0.0) {
		float along_it = smoothstep(-9.4, -1.5, p.y);
		float torn = value_noise(vec2(p.x * 1.5 + 0.35 * t, p.y * 4.6 - t * 1.15)) * 0.62 + value_noise(vec2(p.x * 3.6 - 0.3 * t, p.y * 9.5 - t * 1.7) + 17.0) * 0.38;
		float gone_white = smoothstep(0.62 - 0.42 * along_it, 0.70 - 0.30 * along_it, torn);
		seen = mix(seen, min(seen, vec3(0.10,0.26,0.36)), column * gone_white * (0.55 + 0.45 * along_it));
	}
	float grazing = dot(VIEW, normalize((VIEW_MATRIX * vec4(slope.x * -0.9, 1.0, slope.y * -0.9, 0.0)).xyz));
	float shine = mix(0.60, 0.17, smoothstep(0.24, 0.46, grazing));
	shine = mix(shine + 0.16, shine, daylight) * smoothstep(0.0, 0.34, depth) * (1.0 - 0.45 * rainfall);
	shine *= reflecting * open;

	// Waves that lean toward the light catch it. The ones behind them fall into shade.
	float lean = dot(slope, normalize(vec2(-0.45 - 0.5 * grove_orbit.x, -0.9)));
	float crest = smoothstep(0.030, 0.26, lean);
	float trough = smoothstep(0.030, 0.28, -lean);
	// A ring is drawn by its own height too, so it stays a clear circle on lively water.
	float height = ring_height(uv) * open;
	float ring_light = smoothstep(0.012, 0.150, height);
	float ring_shade = smoothstep(0.030, 0.170, -height);

	// White water: a lapping line along the sand, lace around the falls and streaks that ride the
	// current out to the far bank.
	float lap = 0.060 + 0.034 * sin(t * 0.9 + value_noise(p * 0.7) * 7.0);
	float edge = 1.0 - smoothstep(lap * 0.72, lap, depth);
	float second = 0.16 + 0.10 * fract(t * 0.11 + value_noise(p * 0.45) * 1.6);
	float wash = (1.0 - smoothstep(0.0, 0.022, abs(depth - second - 0.05 * wobble))) * smoothstep(0.26, 0.16, second) * step(0.42, value_noise(p * 2.6 + 3.0));
	// The foam rides outward. Two copies of it take turns: each is carried a short way and set back
	// while the other covers for it. Carried on for good, the lace would shear to dust.
	float lace = 0.0;
	float whole = 0.0;
	for (int i = 0; i < 2; i++) {
		float beat = t * 0.42 + 0.5 * float(i);
		float ride = fract(beat);
		vec2 drift = from_inlet - from_inlet / max(far, 0.1) * ride * 1.15 + vec2(5.3, 9.1) * mod(floor(beat), 13.0);
		float share = 1.0 - abs(2.0 * ride - 1.0);
		lace += share * (value_noise(drift * 3.4) * 0.6 + value_noise(drift * 7.1) * 0.4 - 0.5);
		whole += share * share;
	}
	lace = 0.5 + lace / sqrt(max(whole, 0.1));
	float froth = smoothstep(0.0, 0.06, lace - 0.42 - 0.36 * smoothstep(0.8, 4.2, far)) * (1.0 - smoothstep(3.0, 5.2, far));
	vec2 along = normalize(OUTLET - INLET);
	vec2 rides = vec2(dot(from_inlet, along) - t * 0.30, dot(from_inlet, vec2(-along.y, along.x)));
	rides.y += 0.42 * sin(rides.x * 0.6);
	float streak = value_noise(rides * vec2(1.5, 5.2)) * 0.6 + value_noise(rides * vec2(3.6, 11.0) + 5.0) * 0.4;
	streak = smoothstep(0.735, 0.775, streak) * smoothstep(0.35, 0.7, depth) * (1.0 - smoothstep(6.0, 15.0, far));
	vec2 drain = (p - OUTLET) * vec2(1.0, 1.25);
	float gone = length(drain);
	float swirl = smoothstep(0.35, 0.8, sin(gone * 9.0 + t * 3.6 + 2.0 * atan(drain.y, drain.x))) * (1.0 - smoothstep(0.35, 1.5, gone));
	float white = clamp(max(max(edge, wash * 0.75), max(max(froth, streak * 0.46), swirl * 0.6)), 0.0, 1.0) * open;

	vec3 color = body;
	color = mix(color, color * 1.30 + 0.085, crest * open);
	color = mix(color, color * 0.74, trough * open);
	// Lace has thick strands and thin ones. All of one white it would lie there like paper.
	float strand = floor(4.0 * clamp(0.15 + 1.1 * value_noise(p * vec2(3.1, 6.4) + t * vec2(0.21, 0.13)), 0.0, 1.0) + 0.5) / 4.0;
	color = mix(color, mix(vec3(0.52,0.80,0.83), vec3(0.93,0.995,0.985), strand), white);
	color = mix(color, vec3(0.025,0.085,0.115), 0.86 * (1.0 - smoothstep(0.16, 0.46, gone)));
	vec3 pool = dark_body * (1.0 + 0.55 * crest - 0.30 * trough);
	pool = mix(pool, vec3(0.32,0.62,0.74), white * 0.8);
	if (ice > 0.5) {
		vec2 cell = (floor(p * vec2(12.8, 6.4)) + 0.5) / vec2(12.8, 6.4);
		float crack = smoothstep(0.045, 0.0, abs(value_noise(cell * 1.35 + 3.0) - 0.5));
		float plate = value_noise(cell * vec2(0.55, 1.1) + 11.0);
		color = mix(vec3(0.60,0.74,0.82), vec3(0.76,0.86,0.91), floor(plate * 4.0) / 4.0);
		float seep = floor(5.0 * clamp(thin + 0.7 * (value_noise(cell * vec2(1.1, 2.0) + 60.0) - 0.5), 0.0, 1.0)) / 5.0;
		color = mix(color, vec3(0.300,0.500,0.610), 0.85 * seep);
		color = mix(color, vec3(0.43,0.62,0.73), crack * 0.6);
		// Drifts blown out over it from the bank, thickest at the edge.
		float drifted = value_noise(cell * vec2(0.34, 0.62) + 80.0) * 0.7 + value_noise(cell * vec2(1.3, 2.4) + 8.0) * 0.3;
		color = mix(color, vec3(0.800,0.855,0.905), smoothstep(0.02, 0.10, drifted + 0.45 * smoothstep(0.20, 0.03, depth) - 0.34 - 0.55 * smoothstep(0.0, 0.55, depth)) * grove_weather.z);
		pool = color * vec3(0.24,0.33,0.47);
	}
	vec3 lit = under_cloud(mix(pool, color, daylight));
	ALBEDO = lit * (1.0 - shine) * mix(0.72, 1.0, daylight);
	EMISSION = (1.0 - daylight) * pool * 0.52 * (1.0 - shine);
	EMISSION += seen * shine * (1.0 - 0.8 * white);
	EMISSION += lit * white * 0.16 * daylight;
	ALBEDO *= 1.0 - 0.15 * ring_shade;
	EMISSION *= 1.0 - 0.15 * ring_shade;
	EMISSION += vec3(0.20,0.31,0.32) * sky_fill() * ring_light * (1.0 - white) * (1.0 - 0.4 * grove_weather.x);

	// A road of light lies under the sun and the moon. Each wave crest on it flashes for a moment.
	float edge_glow = clamp(0.46 - p.y * 0.058, 0.0, 1.0);
	float axis = mix(1.22 - 2.4 * grove_orbit.x, -3.5 + 4.65 * grove_orbit.x, grove_orbit.z);
	axis += (p.y + 3.0) * (0.16 - 0.39 * grove_orbit.x * grove_orbit.z);
	// By day it is a narrow path that runs out toward the viewer, not a handful of sparks everywhere.
	float wide = (1.25 + edge_glow * 2.2) * mix(1.0, 0.72, daylight * (1.0 - sunset) * (1.0 - morning));
	float road = 1.0 - smoothstep(0.15, wide, abs(p.x - axis + (here - 0.5) * 1.6 + slope.x * 3.0));
	road *= road;
	float flash = value_noise(p * vec2(2.7, 6.3) + t * vec2(0.62, -0.75)) * 0.60 + value_noise(p * vec2(5.9, 13.0) - t * vec2(0.85, 0.55)) * 0.40;
	flash = mix(flash + 0.6 * lean, 0.60, ice);
	// The flashes crowd together where the breeze is and leave the rest of the road dark.
	float crowd = 0.15 * (value_noise(p * vec2(0.55, 1.05) + t * vec2(0.16, -0.10) + 70.0) - 0.46) + 0.05 * road;
	float glint = smoothstep(0.67, 0.77, flash + crowd);
	vec3 key = vec3(0.46,0.71,0.92) * moon + vec3(1.0,0.53,0.24) * sunset + vec3(0.97,0.56,0.53) * morning + vec3(0.62,0.68,0.60) * daylight * (1.0 - sunset) * (1.0 - morning);
	// No sun or moon to mirror while the cloud is down.
	float clear_sky = 1.0 - 0.9 * grove_weather.x;
	EMISSION += key * grove_orbit.w * clear_sky * road * (0.10 * (1.0 - 0.6 * daylight) + 0.80 * glint) * smoothstep(0.0, 0.5, depth) * (1.0 - 0.7 * white);
	// Away from the road only the sharpest crests still find the light.
	// They come in drifting patches, where a breath of wind touches the pond.
	float breath = smoothstep(0.66, 0.84, value_noise(p * vec2(0.26, 0.42) + t * vec2(0.075, -0.05)));
	float spark = smoothstep(0.80, 0.86, flash) * smoothstep(0.3, 0.9, depth) * breath;
	EMISSION += (0.31 * daylight + 0.03) * spark * clear_sky * open * vec3(0.92,1.0,0.98);
	EMISSION += (morning * vec3(0.20,0.095,0.12) + sunset * vec3(0.26,0.085,0.045)) * edge_glow * edge_glow * clear_sky * (1.0 - shine);
	EMISSION += vec3(0.20,0.25,0.34) * grove_weather.w * (0.4 + 0.6 * edge_glow);
	if (aurora > 0.001) {
		float ribbon = sin(0.84 * p.x + 2.0 * here + 0.38 * t);
		vec3 northern = mix(vec3(0.14,0.055,0.32), vec3(0.035,0.42,0.32), 0.5 + 0.5 * ribbon);
		// Its glow lies over the whole pond. Only the road under the moon glitters.
		EMISSION += northern * aurora * moon * smoothstep(0.0, 0.85, depth) * (0.17 + 0.45 * glint * road);
	}
	ALPHA = mix(mix(0.55, 0.94, smoothstep(0.0, 0.75, depth)) , 0.97, max(ice, white));
	ROUGHNESS = 1.0;
}
