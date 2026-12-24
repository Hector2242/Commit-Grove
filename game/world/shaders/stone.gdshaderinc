#include "res://world/shaders/triplanar.gdshaderinc"

// Where the falls keep the cliff wet, as world x.
const float WET_X = -8.6;

// Stone the way frost splits it: tall, uneven blocks fitted together. Gives how far off the
// nearest joint is, and a number for the block.
vec2 blocks(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = p - cell;
	float near = 9.0;
	float next = 9.0;
	float block = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 step_to = vec2(float(x), float(y));
			float own = hash(cell + step_to);
			vec2 off = step_to + 0.5 + 0.44 * (2.0 * vec2(own, fract(own * 57.31)) - 1.0) - f;
			float far = 0.62 * max(abs(off.x), abs(off.y)) + 0.46 * length(off);
			if (far < near) {
				next = near;
				near = far;
				block = fract(own * 913.7);
			} else if (far < next) {
				next = far;
			}
		}
	}
	return vec2(next - near, block);
}

// Moss grows in small round cushions, each lit on its upper side and dark underneath.
vec3 cushions(vec2 q, float grain) {
	vec2 wide = q * vec2(3.0, 4.0) + 8.0;
	vec2 fine = q * vec2(7.0, 8.6) + 40.0;
	float here = value_noise(wide) * 0.66 + value_noise(fine) * 0.34;
	float above = value_noise(wide + vec2(0.0, -0.26)) * 0.66 + value_noise(fine + vec2(0.0, -0.52)) * 0.34;
	float tone = clamp(0.46 + 0.45 * (here - 0.5) + 1.9 * (here - above), 0.0, 1.0);
	tone = floor(tone * 4.0 + 0.5 + 0.45 * (grain - 0.5)) / 4.0;
	vec3 moss = mix(vec3(0.140,0.250,0.130), vec3(0.375,0.500,0.205), tone);
	float cold = smoothstep(0.05, 0.6, grove_weather.z);
	if (cold > 0.0) {
		// Frost browns it, and snow lodges in it in pads.
		float pad = 0.70 * value_noise(q * vec2(1.3, 2.3) + 71.0) + 0.30 * value_noise(q * vec2(4.4, 6.2) + 12.0) + 0.05 * (grain - 0.5);
		moss = mix(moss, dot(moss, vec3(0.3, 0.5, 0.2)) * vec3(1.10, 1.06, 0.92), 0.86 * cold);
		moss = mix(moss, vec3(0.700,0.760,0.840) * (0.84 + 0.20 * tone), 0.94 * cold * smoothstep(0.43, 0.50, pad));
	}
	return moss;
}

// Bare rock for the cliff, its columns and every boulder, painted in broad calm planes. Each block
// has its own tone, a lit edge toward the sky and a dark joint below it.
// `lip` is 1 along the top edges of the blocks, where snow finds a hold.
vec3 stone_paint_with_lips(vec3 pos, vec3 normal, out float lip) {
	vec2 q = triplanar_uv(pos, normal);
	float drift = value_noise(q * vec2(0.55, 0.43) + 5.0);
	vec2 bent = q + 0.95 * vec2(value_noise(q * 0.55 + 3.0), value_noise(q * 0.55 + 17.0)) + 0.16 * vec2(value_noise(q * 2.9 + 8.0), value_noise(q * 2.9 + 29.0));
	vec2 scale = vec2(0.64, 0.33);
	vec2 here = blocks(bent * scale);
	vec2 skyward = blocks((bent + vec2(-0.09, -0.15)) * scale);
	vec2 chip = blocks(bent * vec2(1.75, 1.15) + 23.0);
	// Its tones come in five flat steps with a broken edge between them, the way the leaves do.
	float grain = 0.6 * value_noise(q * vec2(4.6, 6.2) + 3.0) + 0.4 * value_noise(q * vec2(10.0, 12.0) + 44.0);
	float shade = clamp(0.18 + 0.55 * here.y + 0.62 * (drift - 0.35) + 0.34 * (value_noise(q * vec2(1.9, 0.8) + 50.0) - 0.5), 0.0, 1.0);
	shade = floor(shade * 5.0 + 0.5 + 0.55 * (grain - 0.5)) / 5.0;
	vec3 paint = mix(vec3(0.345,0.395,0.500), vec3(0.605,0.615,0.640), shade);
	// Warm iron in some of the blocks, but not near the brow, where it reads as an animal.
	float iron = smoothstep(0.62, 0.80, value_noise(q * vec2(0.42, 0.31) + 77.0) + 0.16 * (chip.y - 0.5)) * smoothstep(9.0, 7.6, pos.y);
	paint = mix(paint, vec3(0.640,0.545,0.430) * (0.80 + 0.32 * here.y), 0.52 * iron);
	// Tops of columns and slabs are weathered darker than the faces frost keeps breaking open.
	paint *= 1.0 - 0.30 * smoothstep(0.45, 0.90, normal.y);
	float cracked = smoothstep(0.38, 0.62, value_noise(q * 0.7 + 90.0));
	paint *= 1.0 - 0.20 * cracked * (1.0 - smoothstep(0.02, 0.09, chip.x)) + 0.05 * (chip.y - 0.5);
	float lit = clamp((here.x - skyward.x) * 5.0, -1.0, 1.0);
	lit = floor(lit * 3.0 + 0.5 + 0.4 * (grain - 0.5)) / 3.0;
	paint *= 1.0 + (lit > 0.0 ? 0.34 : 0.26) * lit * smoothstep(0.42, 0.10, here.x);
	lip = smoothstep(0.30, 0.65, lit) * smoothstep(0.34, 0.14, here.x);
	// A joint opens and closes along its way.
	float open = smoothstep(0.24, 0.70, value_noise(q * vec2(1.1, 0.8) + 120.0));
	paint = mix(paint, vec3(0.165,0.190,0.265), mix(0.22, 0.72, open) * (1.0 - smoothstep(0.004, 0.020 + 0.040 * open, here.x)));
	// Rain leaves dark runs, and the falls keep the wall beside them wet.
	float run = value_noise(vec2(q.x * 2.1, q.y * 0.14 + 7.0));
	paint *= 1.0 - 0.13 * smoothstep(0.60, 0.74, run);
	float wet = (1.0 - smoothstep(1.0, 3.1, abs(pos.x - WET_X) + 1.1 * value_noise(q * 0.8))) * step(pos.z, -9.0);
	paint *= mix(vec3(1.0), vec3(0.60,0.70,0.78), wet);
	// Whatever came out of all that, a painter would mix eight grays for it and no more.
	float tone = dot(paint, vec3(0.30, 0.50, 0.20));
	float flat_tone = floor(tone * 15.0 + 0.5 + 0.9 * (grain - 0.5)) / 15.0;
	paint *= mix(1.0, flat_tone / max(tone, 0.02), 0.90);
	// Moss sits in the damp joints and spreads from there.
	float moss = value_noise(q * vec2(0.62, 0.50) + 60.0) + 0.34 * (value_noise(q * 5.5) - 0.5) + 0.16 * (1.0 - smoothstep(0.0, 0.22, here.x)) + 0.10 * wet;
	return mix(paint, cushions(q, grain), step(0.765, moss + 0.05 * (value_noise(q * 4.0 + 8.0) - 0.5)));
}

vec3 stone_paint(vec3 pos, vec3 normal) {
	float lip;
	return stone_paint_with_lips(pos, normal, lip);
}

// Lying snow in broad soft drifts: lit crests, blue hollows between them, and here and there a
// crystal that catches the light. `spot` is in meters.
vec3 snow_paint(vec2 spot, float grain) {
	// Far off, whatever is smaller than a pixel would only flicker.
	float near = smoothstep(-19.0, -4.0, spot.y);
	// Longer away from the viewer than across, because the ground is seen at a slant.
	float swell = 0.74 * value_noise(spot * vec2(0.155, 0.105) + 3.0) + 0.20 * value_noise(spot * vec2(0.46, 0.33) + 19.0) + 0.06 * mix(0.5, value_noise(spot * vec2(2.1, 1.6) + 41.0), near);
	// A crest catches the light where the drift rises toward it and leaves blue shade behind.
	float before = 0.74 * value_noise(spot * vec2(0.155, 0.105) + vec2(2.86, 3.10)) + 0.20 * value_noise(spot * vec2(0.46, 0.33) + vec2(18.72, 19.20)) + 0.06 * mix(0.5, value_noise(spot * vec2(2.1, 1.6) + 41.0), near);
	// Broad soft drifts in many small steps. Two hard tones side by side would be camouflage.
	float tone = clamp(0.56 + 0.62 * (swell - 0.5) + 2.3 * (swell - before), 0.0, 1.0);
	tone = floor(tone * 9.0 + 0.5 + 0.8 * near * (value_noise(spot * vec2(6.0, 4.4)) - 0.5)) / 9.0;
	vec3 snow = mix(vec3(0.585,0.685,0.820), vec3(0.755,0.810,0.868), smoothstep(0.0, 0.62, tone));
	snow = mix(snow, vec3(0.840,0.875,0.905), smoothstep(0.55, 1.0, tone));
	if (grain > 0.9965 && near > 0.3) snow = vec3(1.0);
	return snow;
}
