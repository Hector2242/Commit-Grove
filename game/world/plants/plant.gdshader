shader_type spatial;
render_mode cull_disabled, specular_disabled;
// Every plant: a palette texture with see-through parts cut away, the world's stepped light,
// and the shared wind. Wood and the leaves on it use the same sway, so leaves stay on their branches.
#define DRIFTING_CLOUDS
#include "res://world/shaders/pixel_light.gdshaderinc"
#include "res://world/shaders/noise.gdshaderinc"
#include "res://world/plants/wind.gdshaderinc"
#include "res://world/shaders/woodland.gdshaderinc"
#include "res://world/shaders/clouds.gdshaderinc"
#include "res://world/shaders/turf.gdshaderinc"
global uniform float world_time;
// Bank x, z and the start time of the last growth event.
global uniform vec3 bank_gust;
varying vec3 plant_pos;

uniform sampler2D albedo_texture : filter_nearest, repeat_enable;
// Texture pixels less opaque than this are cut away.
uniform float alpha_cut : hint_range(0.0, 1.0) = 0.5;
// Height in the plant's own units where it sways fully. Below that the bend fades out toward the root.
uniform float sway_height = 6.0;
// Bend at full height, in the plant's own units.
uniform float sway = 0.08;
// Phase delay in radians. Grass uses 0, leaves and branches follow a little later.
uniform float lag = 0.5;
// Extra trembling of each leaf card, in the plant's own units.
uniform float flutter = 0.0;
// Clumps and rosettes in the meadow borrow most of their color from the turf around them.
uniform bool in_turf = false;
// Leaf cards carry a lighting normal for the whole crown. Godot flips normals on back faces,
// which would light the far side of a crown as if it faced the sun, so this undoes the flip.
uniform bool crown_normals = false;
// Crowns built by puffs.gd. Their sprays turn toward the viewer and take one of four tones, from
// the shade under a lobe to the leaves on top that the light shines through.
uniform bool puffs = false;
uniform vec3 deep = vec3(0.075, 0.205, 0.165);
uniform vec3 body = vec3(0.180, 0.385, 0.165);
uniform vec3 sunny = vec3(0.345, 0.545, 0.195);
uniform vec3 tips = vec3(0.555, 0.690, 0.300);
// Trunks and boughs are painted here instead of from a texture: ridges that run up the wood, dark
// furrows between them and moss about the roots.
uniform bool bark = false;
uniform vec3 furrow = vec3(0.150, 0.092, 0.075);
uniform vec3 ridge = vec3(0.385, 0.262, 0.180);
uniform float mossy = 0.0;
varying vec3 grain_pos;
varying float open_air;
varying vec3 leaf_normal;
// 1 shows the whole crown. Below that only the leaves nearest its heart are open.
// crown holds the heart and the reach, in the plant's own units.
uniform float unfurl : hint_range(0.0, 1.0) = 1.0;
uniform vec4 crown = vec4(0.0, 4.0, 0.0, 4.0);
varying vec3 rest_pos;
// Above 0 for a slim, tall tree and below 0 for a spreading one. Their leaves differ a little too.
varying float slim;
// Where this leaf stands in the sun's own picture, in meters, and 1 while that picture is drawn.
varying vec3 sunward;

void vertex() {
	float time = world_time;
	slim = length(MODEL_MATRIX[1].xyz) / length(MODEL_MATRIX[0].xyz) - 1.0;
	rest_pos = VERTEX;
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	plant_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (sway_height < 1.0 && grove_weather.z > 0.0) {
		// Snow presses the small plants flat, each at its own depth. A few stalks stay up.
		float fate = hash(floor(root.xz * 9.0) + 3.0);
		float buried = smoothstep(0.52 * fate, 0.52 * fate + 0.34, grove_weather.z);
		VERTEX.y *= mix(1.0, fate > 0.84 ? 0.72 : 0.05, buried);
		// What lies flat is under it. Left on top it would be green confetti.
		if (fate <= 0.84) VERTEX.y -= 0.45 * smoothstep(0.55, 1.0, buried);
		VERTEX.xz *= mix(1.0, fate > 0.84 ? 0.9 : 0.4, buried);
	}
	float share = clamp(VERTEX.y / sway_height, 0.0, 1.4);
	if (puffs) {
		vec3 middle = CUSTOM0.xyz;
		float own = COLOR.g * 6.283;
		vec3 spot = (MODEL_MATRIX * vec4(middle, 1.0)).xyz;
		float stir = gust(spot.xz + spot.y * 0.4, time) * wind_strength;
		// The spray rocks on its twig. A gust sets the whole lobe rustling.
		float turn = (COLOR.g - 0.5) * 2.4 + (0.05 + 0.13 * stir) * sin(time * (2.1 + 2.3 * COLOR.g) + own);
		vec2 corner = (VERTEX - middle).xy;
		corner = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * corner;
		vec3 across = normalize(INV_VIEW_MATRIX[0].xyz) * corner.x + normalize(INV_VIEW_MATRIX[1].xyz) * corner.y;
		float size = length(MODEL_MATRIX[1].xyz);
		sunward = vec3(0.0);
		if (PROJECTION_MATRIX[3][3] > 0.5) {
			// In the sun's own picture every spray faces the sun. Left where it is, it would cut the one the
			// viewer sees in two with a straight line of shade. Set back, it only shades the next ones.
			spot -= normalize(INV_VIEW_MATRIX[2].xyz) * CUSTOM0.w * size * 1.3;
			vec3 leaf = spot + across * size;
			sunward = vec3(dot(leaf, normalize(INV_VIEW_MATRIX[0].xyz)), dot(leaf, normalize(INV_VIEW_MATRIX[1].xyz)), 1.0);
			// The gaps open and close as the boughs rock.
			sunward.xy += (0.05 + 0.16 * stir) * vec2(sin(time * 0.83 + sunward.y * 1.4), sin(time * 0.67 + sunward.x * 1.2));
		}
		VERTEX = (inverse(MODEL_MATRIX) * vec4(spot + across * size, 1.0)).xyz;
		share = clamp(middle.y / sway_height, 0.0, 1.4);
		VERTEX += (0.012 + 0.030 * stir) * vec3(sin(time * 2.9 + own), sin(time * 3.7 + own * 1.9), 0.0);
		open_air = COLOR.r;
		leaf_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	}
	if (bark) {
		leaf_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
		grain_pos = plant_pos - vec3(root.x, root.y, root.z);
	}
	VERTEX += wind_axis(MODEL_MATRIX) * wind_bend(root, share, sway, lag, time);
	float age = time - bank_gust.z;
	if (sway_height < 1.0 && age >= 0.0 && age < 2.6) {
		vec2 offset = root.xz - bank_gust.xy;
		float front = (age - 1.3) * 3.0 + offset.x;
		float pulse = (1.0 - smoothstep(0.0, 1.2, abs(front))) *
			(1.0 - smoothstep(0.6, 2.8, length(offset)));
		VERTEX += wind_axis(MODEL_MATRIX) * pulse * share * wind_strength * 0.26;
	}
	if (flutter > 0.0) {
		// Every spray of leaves trembles on its own, hardest while a gust goes through the crown.
		float own = hash(floor(rest_pos.xz * 3.0) + floor(rest_pos.y * 3.0)) * 6.283;
		float stir = wind_strength * flutter * (0.5 + 2.6 * gust(plant_pos.xz + plant_pos.y * 0.4, time)) * share;
		VERTEX += stir * vec3(sin(time * 5.1 + own), sin(time * 7.0 + own * 1.7), sin(time * 4.3 + own * 2.3));
	}
}

void fragment() {
	if (puffs && sunward.z > 0.5) {
		// No crown is a lid. The sun finds the same few gaps through all its layers and lies in flecks on
		// the grass below.
		float gap = 0.62 * value_noise(sunward.xy * 1.75 + 7.0) + 0.38 * value_noise(sunward.xy * 4.1 + 31.0);
		if (gap > 0.555) discard;
	}
	cloud_gap = open_sky(plant_pos);
	vec4 color = texture(albedo_texture, UV);
	if (unfurl < 1.0) {
		vec3 cell = floor(rest_pos * 5.0);
		float reach = length((rest_pos - crown.xyz) * vec3(1.0, 1.25, 1.0)) / crown.w;
		if (reach + 0.34 * hash(cell.xy + cell.z * 7.3) > unfurl * 1.75) discard;
	}
	ALBEDO = color.rgb;
	if (bark) {
		// Distance round the wood, whichever way this face looks.
		vec3 n = normalize(leaf_normal);
		float round_it = grain_pos.x * n.z - grain_pos.z * n.x + 1.7 * atan(n.x, n.z);
		float up = grain_pos.y;
		float wander = 0.55 * value_noise(vec2(up * 0.9, round_it * 0.7 + 4.0));
		float ridges = value_noise(vec2((round_it + wander) * 6.4, up * 0.85 + 9.0));
		float fine = value_noise(vec2((round_it + wander) * 15.0, up * 2.6 + 31.0));
		float relief = ridges * 0.72 + fine * 0.28;
		ALBEDO = mix(furrow, ridge, smoothstep(0.26, 0.62, relief));
		ALBEDO = mix(ALBEDO, ridge * vec3(1.34, 1.30, 1.24), smoothstep(0.62, 0.84, relief));
		// Plates break across the ridges here and there.
		ALBEDO *= 1.0 - 0.28 * smoothstep(0.70, 0.78, value_noise(vec2(round_it * 3.1 + 40.0, up * 5.2)));
		float moss = mossy * smoothstep(1.7, 0.0, up + 1.3 * value_noise(vec2(round_it * 2.3, up * 1.7 + 60.0)));
		vec3 cushion = mix(vec3(0.190, 0.330, 0.130), vec3(0.215, 0.262, 0.205), smoothstep(0.1, 0.7, grove_weather.z));
		ALBEDO = mix(ALBEDO, cushion * (0.72 + 0.6 * fine), 0.78 * smoothstep(0.30, 0.46, moss));
	}
	if (in_turf) ALBEDO = mix(ALBEDO, turf(plant_pos) * (0.52 + 1.15 * color.g), 0.82);
	if (!bark && color.r > color.g * 1.14 && color.b > color.g * 0.8) {
		ALBEDO *= vec3(0.87, 0.83, 0.86);
	}
	if (sway_height < 1.0 && !in_turf) {
		// The icons of the desktop stand along the left edge. White petals behind them keep quiet.
		float white = smoothstep(0.52, 0.80, min(color.r, min(color.g, color.b)));
		ALBEDO = mix(ALBEDO, turf(plant_pos) * 1.28, 0.80 * white * smoothstep(-8.8, -11.6, plant_pos.x));
	}
	woodland(plant_pos, 0.0, ALBEDO, EMISSION);
	if (puffs) {
		vec3 key = normalize(vec3(grove_orbit.x * 0.75, 0.95, 0.42));
		float tone = 0.46 * smoothstep(-0.55, 0.95, dot(leaf_normal, key)) + 0.42 * open_air + 0.46 * (color.r - 0.5);
		tone = floor(tone * 9.0 + 0.5) / 9.0;
		vec3 leaf = mix(deep, body, smoothstep(0.16, 0.44, tone));
		leaf = mix(leaf, sunny, smoothstep(0.42, 0.74, tone));
		leaf = mix(leaf, tips, smoothstep(0.76, 1.02, tone));
		leaf *= mix(vec3(1.0), vec3(1.10,0.97,0.80), clamp(slim * 2.0, 0.0, 1.0)) * mix(vec3(1.0), vec3(0.80,0.93,1.02), clamp(slim * -3.6, 0.0, 1.0));
		ALBEDO = under_cloud(leaf);
		woodland(plant_pos, 0.0, ALBEDO, EMISSION);
		// Light shines through the thin leaves on the side toward it.
		vec3 through = mix(vec3(0.020,0.050,0.085), leaf * vec3(0.30,0.28,0.10), grove_phase.x);
		through = mix(through, vec3(0.34,0.165,0.045) * (0.4 + leaf.g), grove_phase.z);
		EMISSION += through * smoothstep(0.55, 0.95, tone) * grove_orbit.w * cloud_gap;
	}
	ALBEDO = soaked(ALBEDO);
	if (grove_weather.z > 0.0) {
		// Snow loads the upper side of every bough. Frost only dusts the small plants.
		vec3 up_facing = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
		vec2 flake = floor(vec2(plant_pos.x + plant_pos.z * 0.5, plant_pos.y) * 7.0);
		float caught = value_noise(vec2(plant_pos.x + plant_pos.z, plant_pos.y * 2.6) * 1.7) + 0.36 * (hash(flake) - 0.5);
		float load = step(1.10 - (puffs ? 0.70 : 0.62) * grove_weather.z, caught + 0.26 * up_facing.y);
		if (puffs) {
			// It lies in thick pads on top of every bough and leaves the undersides brown. Leaf by leaf the
			// two would only make specks.
			// Tongues of it hang down between the leaves.
			vec2 lies = vec2(plant_pos.x + 0.4 * plant_pos.z, plant_pos.y);
			float drift = 0.55 * value_noise(lies * 1.15 + 3.0) + 0.45 * value_noise(lies * vec2(3.4, 1.7) + 17.0);
			load = smoothstep(0.0, 0.07, 0.5 + 0.5 * leaf_normal.y + 0.74 * (drift - 0.5) + 0.07 * (hash(flake) - 0.5) - 1.02 + 0.62 * grove_weather.z);
		}
		if (flutter == 0.0) load = step(0.62, up_facing.y + 0.3 * (hash(flake) - 0.5)); // bare wood
		if (sway_height < 1.0) {
			// What still stands up out of the snow is last year's straw.
			ALBEDO = mix(ALBEDO, vec3(0.430,0.375,0.300) * (0.55 + 0.9 * color.g), 0.78 * smoothstep(0.2, 0.7, grove_weather.z));
			load = 0.34;
		}
		if (puffs) {
			// An oak holds on to its withered leaves all winter. Lime green under snow would look wrong.
			// The snow on the ground throws light up at them from below.
			float white = smoothstep(0.05, 0.7, grove_weather.z);
			float tone = dot(ALBEDO, vec3(0.34, 0.50, 0.16));
			ALBEDO = mix(ALBEDO, (0.09 + 0.86 * tone) * vec3(1.12, 0.86, 0.66), 0.92 * white);
			EMISSION *= 1.0 - 0.8 * white;
			EMISSION += ALBEDO * sky_fill() * vec3(0.44, 0.45, 0.52) * white * (0.35 + 0.65 * smoothstep(0.35, -0.6, leaf_normal.y));
		}
		vec3 snow = mix(vec3(0.44,0.55,0.70), vec3(0.70,0.76,0.81), smoothstep(0.3, 0.8, color.g + 0.4 * up_facing.y));
		ALBEDO = mix(ALBEDO, snow, load * smoothstep(0.0, 0.3, grove_weather.z));
		EMISSION *= 1.0 - 0.6 * load;
	}
	ALPHA = bark ? 1.0 : color.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	if (crown_normals && !FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ROUGHNESS = 1.0;
}
