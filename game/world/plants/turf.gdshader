shader_type spatial;
render_mode cull_disabled, specular_disabled;
// A blade of grass. It takes its color from the ground under its root and its light from the
// ground's slope, so a meadow of them reads as one soft surface. Gusts lay it over and catch
// its pale side, and an animal that steps on it presses it down.
#define DRIFTING_CLOUDS
#include "res://world/shaders/pixel_light.gdshaderinc"
#include "res://world/shaders/noise.gdshaderinc"
#include "res://world/plants/wind.gdshaderinc"
#include "res://world/shaders/turf.gdshaderinc"
#include "res://world/shaders/clouds.gdshaderinc"
#include "res://world/shaders/woodland.gdshaderinc"
global uniform float world_time;
// Bank x, z and the start time of the last growth event.
global uniform vec3 bank_gust;
// 1 for the grass that hangs off the goats' ledges, where it stays out of the snow and freezes.
uniform float hanging = 0.0;
// Feet and bodies in the grass, as x, z, reach and weight.
uniform vec4 steps[20];

varying vec3 at;
varying vec3 paint;
varying float toward;
varying float covered;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float share = UV.y;
	float own = UV2.x;
	float height = INSTANCE_CUSTOM.b;
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 blow = gusts(root.xz, world_time);
	float push = blow.x;
	float phase = own * 6.283 + INSTANCE_CUSTOM.a * 40.0;
	float rock = sin(world_time * (2.6 + own) + phase) * 0.6 + sin(world_time * 5.3 + phase * 2.0) * 0.4;
	float crest = swell(root.xz, world_time);
	// The front of a gust is short and sharp. Behind it the blades spring back, and rock.
	float lean = wind_strength * (0.50 * push + 1.9 * push * crest * crest + 1.9 * blow.y - 0.6 * blow.z + (0.12 + 0.34 * push) * rock);
	float age = world_time - bank_gust.z;
	if (age >= 0.0 && age < 2.6) {
		vec2 offset = root.xz - bank_gust.xy;
		lean += 0.9 * (1.0 - smoothstep(0.0, 1.2, abs((age - 1.3) * 3.0 + offset.x))) * (1.0 - smoothstep(0.6, 2.8, length(offset)));
	}
	lean = lean / sqrt(1.0 + lean * lean * 0.33);
	vec2 bend = wind_direction * lean;
	float pressed = 0.0;
	// The shade under a body reaches a little further than its weight, and lies on the blades as well.
	float shaded = 0.0;
	for (int i = 0; i < 20; i++) {
		if (steps[i].w <= 0.0) continue;
		vec2 away = root.xz - steps[i].xy;
		float gap = length(away) / steps[i].z;
		float weight = steps[i].w * (1.0 - smoothstep(0.35, 1.0, gap));
		bend += away / max(length(away), 0.05) * weight * 0.75;
		pressed = max(pressed, weight);
		shaded = max(shaded, steps[i].w * (1.0 - smoothstep(0.55, 1.45, gap)));
	}
	if (grove_weather.z > 0.0) {
		// Snow buries the short blades and weighs down the tall ones.
		float buried = smoothstep(0.12 + 0.38 * own, 0.40 + 0.50 * own, grove_weather.z);
		pressed = max(pressed, buried * mix(1.02, 0.30, hanging));
		// The creepers on the cliff wither. A few stiff ones stay between the icicles.
		if (hanging > 0.5) world = mix(world, root, step(0.16, fract(own * 7.7 + root.x * 3.1)) * smoothstep(0.15, 0.55, grove_weather.z));
		// Nothing of it may show on a slope, where the snow falls away beside it.
		world.xz = mix(world.xz, root.xz, smoothstep(0.80, 1.0, buried) * (1.0 - hanging));
	}
	float curve = share * share * height;
	world.xz += bend * curve;
	world.y -= (length(bend) * 0.36 * curve + pressed * mix(0.82, 1.0, grove_weather.z) * share * height);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
	at = world;
	vec3 ground = turf(root);
	// Dark at the root where the blades crowd together, and pale at the tip where the light is.
	float tuft_tone = fract(INSTANCE_CUSTOM.a * 13.7);
	paint = ground * mix(0.70, 1.0, smoothstep(0.0, 0.45, share));
	paint = mix(paint, ground * vec3(1.20,1.17,1.00) + vec3(0.024,0.028,0.0), smoothstep(0.40, 1.0, share) * (0.35 + 0.65 * tuft_tone));
	paint *= 0.95 + 0.10 * own;
	paint *= 1.0 - 0.56 * shaded;
	covered = shaded;
	// The back of a blade is silvery. The front of a gust turns them all at once and runs over the
	// meadow as one broad pale band, with smaller waves in its wake.
	float force = min(wind_strength, 1.6);
	paint *= 1.0 - 0.16 * push * force * (1.0 - crest) * (1.0 - blow.y);
	paint *= 1.0 - 0.06 * min(force, 1.0) * blow.z;
	paint += (vec3(0.170,0.185,0.095) * push * crest * crest * (0.40 + 0.85 * tuft_tone) + vec3(0.300,0.318,0.180) * blow.y * (0.62 + 0.70 * tuft_tone))
		* force * smoothstep(0.20, 0.90, share);
	toward = INSTANCE_CUSTOM.g;
	NORMAL = normalize(inverse(mat3(MODEL_MATRIX)) * vec3(INSTANCE_CUSTOM.r, sqrt(max(0.0, 1.0 - dot(INSTANCE_CUSTOM.rg, INSTANCE_CUSTOM.rg))), INSTANCE_CUSTOM.g));
}

void fragment() {
	ALBEDO = soaked(paint);
	cloud_gap = open_sky(at);
	woodland(at, 1.0, ALBEDO, EMISSION);
	EMISSION += night_bank(toward, ALBEDO);
	// Under a body there is no light from the sky either.
	EMISSION *= 1.0 - 0.80 * covered;
	if (grove_weather.z > 0.0) {
		ALBEDO = mix(ALBEDO, vec3(0.66,0.73,0.80), 0.90 * smoothstep(0.1, 0.7, grove_weather.z));
		EMISSION *= 1.0 - 0.7 * grove_weather.z;
	}
	if (!FRONT_FACING) NORMAL = -NORMAL;
	ROUGHNESS = 1.0;
}
