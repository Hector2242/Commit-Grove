shader_type spatial;
render_mode specular_disabled;
// Paints the ground by height and steepness: rock on cliffs, a sandy bed under the water, a beach
// that the pond keeps wetting, and turf everywhere else. The turf shares its color with the grass
// that turf.gd grows on it.
#define DRIFTING_CLOUDS
#include "res://world/shaders/pixel_light.gdshaderinc"
#include "res://world/shaders/palette.gdshaderinc"
#include "res://world/shaders/noise.gdshaderinc"
#include "res://world/plants/wind.gdshaderinc"
#include "res://world/shaders/stone.gdshaderinc"
#include "res://world/shaders/woodland.gdshaderinc"
#include "res://world/shaders/turf.gdshaderinc"
#include "res://world/shaders/clouds.gdshaderinc"

// 0 is dry ground everywhere, 1 is grass on every flat dry spot. world.gd raises it as days are earned.
uniform float grass_cover : hint_range(0.0, 1.0) = 1.0;
global uniform float world_time;
uniform float snowfall = 0.;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

// Loose stones on the sand, each with a lit top and a little shade below it.
vec3 pebbles(vec2 p, vec3 paint, float many) {
	vec2 cell = floor(p * vec2(3.1, 5.2));
	float id = hash(cell + 41.0);
	if (id > many) return paint;
	vec2 middle = 0.3 + 0.4 * vec2(hash(cell + 3.0), hash(cell + 8.0));
	vec2 off = (fract(p * vec2(3.1, 5.2)) - middle) / vec2(1.0, 0.72);
	float size = 0.13 + 0.17 * fract(id * 91.0);
	float edge = length(off) - size;
	vec3 stone = mix(vec3(0.44,0.45,0.47), vec3(0.72,0.68,0.60), fract(id * 37.0));
	stone *= mix(0.72, 1.12, smoothstep(size * 0.8, -size * 0.8, off.y));
	return mix(paint, stone, smoothstep(0.03, -0.02, edge));
}

void fragment() {
	// The pond's mirror looks up from below. It must not see the bed of the pond.
	if (CAMERA_POSITION_WORLD.y < 0.0 && world_pos.y < 0.02) discard;
	vec3 normal = normalize(world_normal);
	vec2 p = world_pos.xz;
	float steep = 1.0 - normal.y;
	float height = world_pos.y;
	vec2 texel = floor(p * vec2(12.8, 6.4));
	float grain = hash(texel);
	float soft = value_noise(p * vec2(1.5, 2.6) + 5.0);
	vec3 color;
	bool grassy = false;
	bool shoulder = normal.x > 0.30 && p.x > -3.6 && p.x < 7.0 && p.y < -9.0 && height > 1.1;
	float lip = 0.0;
	if (steep > 0.5 && !shoulder) {
		color = stone_paint_with_lips(world_pos, normal, lip);
	} else {
		// Sand runs up the beach to a wandering line, and the last wave leaves it dark.
		float line = 0.17 + 0.16 * value_noise(p * vec2(0.8, 1.3) + 14.0);
		float ragged = 0.07 * (value_noise(p * vec2(5.2, 8.0)) - 0.5) + 0.03 * (grain - 0.5);
		vec3 sand = mix(vec3(0.735,0.640,0.440), vec3(0.880,0.800,0.590), soft);
		sand *= 0.96 + 0.07 * grain;
		if (height < 0.0) {
			sand = mix(sand, vec3(0.30,0.39,0.34), smoothstep(0.0, 1.3, -height));
			sand = pebbles(p, sand, 0.30);
		} else {
			float lap = 0.055 + 0.034 * sin(world_time * 0.9 + value_noise(p * 0.7) * 7.0);
			sand *= mix(vec3(0.70,0.67,0.66), vec3(1.0), smoothstep(lap, lap + 0.05, height));
			sand = pebbles(p, sand, 0.13);
		}
		float spread = value_noise(p * vec2(0.62, 1.05)) * 0.8 + grain * 0.2;
		vec3 soil = mix(vec3(0.400,0.300,0.190), vec3(0.600,0.480,0.310), 0.7 * soft + 0.3 * grain);
		// The banks stay damp, so they are green from the first day.
		float damp = smoothstep(0.86, 0.30, height + 0.10 * (soft - 0.5)) * step(-9.8, p.y) * smoothstep(13.0, 11.0, abs(p.x + 1.6));
		grassy = spread < max(grass_cover * 1.02, 0.80 * damp);
		// The hills behind the falls are seen almost edge on, and anything painted flat on a slope smears
		// into stripes like the grain of wood. Paint it the way it is seen instead: clods, each with a lit
		// top, and a stone here and there.
		float hill = max(step(p.y, -13.0), smoothstep(0.05, 0.13, steep));
		if (hill > 0.0 && grass_cover < 1.0) {
			vec2 seen = as_seen(world_pos) * 0.8;
			float clod = 0.62 * value_noise(seen * vec2(0.055, 0.10) + 4.0) + 0.38 * value_noise(seen * vec2(0.17, 0.30) + 60.0);
			float over = 0.62 * value_noise((seen + vec2(0.0, 3.0)) * vec2(0.055, 0.10) + 4.0) + 0.38 * value_noise((seen + vec2(0.0, 3.0)) * vec2(0.17, 0.30) + 60.0);
			clod = clamp(clod + 0.9 * (clod - over), 0.0, 1.0);
			clod = floor(clod * 5.0 + 0.5 + 0.7 * (hash(floor(seen * 0.5)) - 0.5)) / 5.0;
			soil = mix(soil, mix(vec3(0.405,0.325,0.225), vec3(0.590,0.485,0.330), clod), hill);
			vec2 cell = floor(seen * vec2(0.045, 0.075));
			vec2 off = fract(seen * vec2(0.045, 0.075)) - 0.35 - 0.3 * vec2(hash(cell + 3.0), hash(cell + 8.0));
			float stone = step(length(off * vec2(1.0, 0.8)), 0.07 + 0.09 * hash(cell + 21.0)) * step(hash(cell + 13.0), 0.10);
			soil = mix(soil, mix(vec3(0.330,0.340,0.370), vec3(0.590,0.580,0.560), smoothstep(0.08, -0.08, off.y)), stone * hill);
		}
		if (p.y < -13.0) {
			vec2 seen = as_seen(world_pos);
			spread = value_noise(seen * vec2(0.09, 0.16)) * 0.8 + 0.2 * hash(floor(seen * 0.5) + 9.0);
			grassy = spread < grass_cover * 1.02;
		}
		vec3 ground = grassy ? turf(world_pos) * (0.80 + 0.10 * soft) : soil;
		// The short grass between the blades turns with them when the front of a gust runs over it.
		if (grassy && grove_weather.z < 0.3) {
			vec3 blow = gusts(p, world_time) * min(wind_strength, 1.6) * (1.0 - grove_weather.z / 0.3);
			// In strokes as fine as blades. The squares of the ground itself would show as a woven mat.
			float stroke = value_noise(as_seen(world_pos) * vec2(0.46, 0.15) + 40.0);
			ground = ground * (1.0 - 0.05 * blow.z) + vec3(0.150,0.160,0.088) * blow.y * (0.45 + 1.1 * stroke);
		}
		if (steep > 0.3 && !shoulder) ground = mix(ground, mix(soil * 0.78, vec3(0.200,0.330,0.215) * (0.8 + 0.4 * soft), step(spread, grass_cover * 1.02)), smoothstep(0.3, 0.42, steep));
		color = mix(sand, ground, step(line, height + ragged));
	}
	float snowed = 0.0;
	if (snowfall > 0.0 && height > -0.04) {
		// Snow gathers in patches that grow together, and stays off the steepest ground.
		float ragged_edge = p.y < -10.0 ? value_noise(as_seen(world_pos) * vec2(0.20, 0.34)) : grain;
		float patch_here = 0.58 * value_noise(p * vec2(0.55, 0.85) + 21.0) + 0.27 * (p.y < -10.0 ? ragged_edge : soft) + 0.15 * ragged_edge;
		float lies = snowfall * 1.40 - 0.92 * patch_here - 0.35 * steep - 2.1 * max(0.0, steep - 0.34) - 0.10;
		vec2 bed = p;
		vec3 carved = vec3(0.0);
		// What the snow leaves bare has withered.
		color = mix(color, (0.10 + dot(color, vec3(0.30,0.52,0.18))) * vec3(0.86,0.76,0.60), 0.85 * snowfall * float(steep < 0.42 || shoulder));
		if (shoulder || p.y < -13.0) {
			// Seen edge on, drifts painted flat on the hill would smear into stripes. Paint them the way
			// they are seen, and let the bones of the hill show through.
			vec2 seen = as_seen(world_pos);
			bed = seen * vec2(0.058, 0.110);
			vec2 down = vec2(seen.x * 0.105 - seen.y * 0.052, seen.y * 0.021 + seen.x * 0.012);
			// Small outcrops with frayed edges and snow blown into every joint. They follow the fall of the
			// slope, or they would be dark tiles laid on it.
			float bones = 0.60 * value_noise(down * vec2(1.7, 2.6) + 77.0) + 0.28 * value_noise(down * vec2(5.2, 8.5) + 12.0) + 0.12 * hash(floor(seen * 0.5) + 5.0);
			float bare = float(shoulder) * smoothstep(0.62, 0.70, bones) * smoothstep(0.10, 0.45, steep);
			color = mix(color, mix(stone_paint(world_pos, normal), vec3(0.520,0.560,0.640), 0.30 + 0.30 * soft), bare * snowfall);
			lies -= 0.75 * bare;
			// Round drifts lie one above the other down the flank, each with light on its back and blue
			// shade under its belly.
			vec2 heap = vec2(seen.x * 0.044 - seen.y * 0.013, seen.y * 0.080 + seen.x * 0.024);
			vec2 above = heap + vec2(-0.05, 0.27);
			float swell = 0.70 * value_noise(heap + 5.0) + 0.30 * value_noise(heap * 2.3 + 31.0);
			float over = 0.70 * value_noise(above + 5.0) + 0.30 * value_noise(above * 2.3 + 31.0);
			float runs = 0.49 + 2.5 * (swell - over) + 0.30 * (swell - 0.5);
			runs = floor(runs * 9.0 + 0.5 + 0.8 * (hash(floor(seen * 0.5) + 3.0) - 0.5)) / 9.0;
			carved = mix(vec3(0.560,0.650,0.790), vec3(0.800,0.850,0.905), smoothstep(0.24, 0.46, runs));
			carved = mix(carved, vec3(0.985,0.985,0.975), smoothstep(0.54, 0.76, runs));
		}
		snowed = max(smoothstep(0.0, 0.10, lies), 0.92 * lip * smoothstep(0.25, 0.8, snowfall) * smoothstep(0.36, 0.50, soft));
		color = mix(color, shoulder ? carved : snow_paint(bed, grain), snowed);
	}
	ALBEDO = height > 0.02 ? soaked(color) : color;
	cloud_gap = open_sky(world_pos);
	// The air of the woods begins gently above the beach. A step here draws a line along the bank.
	float airy = smoothstep(0.20, 0.95, height + 0.24 * (soft - 0.5) + 0.05 * (grain - 0.5));
	if (airy > 0.0) {
		// The falling water is translucent. Keep the cliff beneath it unchanged.
		// Bare rock keeps nearly all of its gray, like the columns beside it, or it would shine blue at night.
		float grade = smoothstep(-6.0, 0.0, world_pos.x) * airy * (steep > 0.5 && !shoulder ? 0.18 : 1.0);
		vec3 plain = ALBEDO;
		woodland(world_pos, 1.0, ALBEDO, EMISSION);
		ALBEDO = mix(plain, ALBEDO, grade);
		// Snow is its own light surface. Keep the green clearing glow off it.
		EMISSION *= grade * (1.0 - 0.86 * snowed);
	}
	EMISSION += night_bank(normal.z, ALBEDO) * (1.0 - snowed);
	if (grove_weather.y > 0.0 && height > 0.03) {
		// Puddles and wet leaves throw the gray sky back.
		float film = smoothstep(0.52, 0.80, value_noise(p * vec2(1.1, 2.1) + 50.0)) * smoothstep(0.30, 0.10, steep) * (1.0 - snowed);
		EMISSION += sky_fill() * vec3(0.085,0.105,0.120) * film * grove_weather.y;
	}
	if (grove_phase.w > 0.0 && grassy && height > 0.35 && steep < 0.28 && grain > 0.986) {
		float dew = smoothstep(0.67,0.995,sin(world_time*1.73+grain*3160.0));
		EMISSION += vec3(0.65,0.83,0.91) * dew * grove_phase.w;
	}
	ROUGHNESS = 1.0;
}
