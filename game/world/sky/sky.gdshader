shader_type sky;
#include "res://world/shaders/noise.gdshaderinc"

// A tall display exposes the sky above the small opening seen in landscape.
uniform float high_sky = 0.0;

float peaks(float x, float offset) {
	float ridge = 0.0;
	for (int i = -5; i <= 5; i++) {
		float n = float(i);
		float center = n * 0.165 + offset + (hash(vec2(n, 5.0)) - 0.5) * 0.094;
		float altitude = 0.058 + hash(vec2(n, offset)) * 0.15;
		float slope = 0.61 + 0.55 * hash(vec2(n, x < center ? 3.0 : 7.0));
		ridge = max(ridge, altitude - abs(x - center) * slope);
	}
	return ridge + value_noise(vec2(x * 67.0, offset)) * 0.029
		+ 0.009 * value_noise(vec2(x * 218.0, 4.0));
}

vec3 alpine(vec2 p) {
	float x = p.x;
	float y = p.y;
	float sun = length(p - vec2(0.226, 0.206));
	float sky = floor(smoothstep(-0.04, 0.59, y) * 47.0) / 47.0;
	vec3 background = mix(vec3(1.0, 0.76, 0.57), vec3(0.21, 0.46, 0.64), sky);
	background = mix(background, vec3(0.53, 0.76, 0.83), 0.73 * smoothstep(0.2, 0.63, abs(x - 0.23)) * (1.0 - sky));
	float glow = 1.0 - smoothstep(0.035, 0.26, sun);
	background = mix(background, vec3(1.0, 0.84, 0.53), glow * 0.82);
	if (sun < 0.041) background = vec3(1.0, 0.97, 0.78);
	vec2 q = vec2(x, floor(y * 165.0) / 165.0);
	float cloud = 0.72 * value_noise(q * vec2(5.0, 22.0) + vec2(2.0, 8.0))
		+ 0.28 * value_noise(q * vec2(18.0, 37.0));
	if (cloud > 0.59 && y > 0.10 && sun > 0.034) {
		vec3 top = vec3(1.0, 0.91, 0.74);
		vec3 base = vec3(0.83, 0.73, 0.69);
		background = mix(background, cloud > 0.66 ? top : base, 0.68);
	}
	float crest = peaks(x, 0.006);
	float jag = value_noise(p * vec2(62.0, 35.0));
	float folds = value_noise(vec2((x + y * 0.49) * 21.0, y * 4.0));
	float ridge_x = x + max(0.0, crest - y) * 0.32;
	float face = peaks(ridge_x - 0.013, 0.006) - peaks(ridge_x + 0.013, 0.006)
		+ 0.037 * (folds + jag - 1.0);
	if (y < crest) {
		bool lit = face > 0.002;
		background = lit ? vec3(0.73, 0.61, 0.58) : vec3(0.46, 0.53, 0.64);
		if (y > 0.098 + 0.048 * jag && crest - y < 0.015 + 0.048 * jag)
			background = lit ? vec3(1.0, 0.86, 0.69) : vec3(0.72, 0.75, 0.8);
		background = mix(background, vec3(0.98, 0.75, 0.57), 0.52 * glow);
	}
	float ridge = peaks(x, 0.080) * 0.59 - 0.02;
	if (y < ridge) background = mix(vec3(0.31, 0.46, 0.57), vec3(0.65, 0.57, 0.56), glow);
	if (y < 0.048 * sin(13.0 * x) + 0.023 * value_noise(vec2(x * 155.0, 1.0)) - 0.024)
		background = vec3(0.27, 0.42, 0.48);
	return background;
}

void sky() {
	vec2 ray = EYEDIR.xy / max(0.01, -EYEDIR.z);
	float down = -ray.y;
	float warmth = 1.0 - smoothstep(0.02, 0.29, abs(ray.x - 0.302));
	float level = floor(smoothstep(0.012, 0.070, down) * 6.0) / 6.0;
	vec3 blue = vec3(0.42, 0.66, 0.76);
	vec3 peach = vec3(1.0, 0.77, 0.54);
	vec3 opening = mix(blue, peach, warmth * 0.86);
	COLOR = mix(opening, vec3(1.0, 0.89, 0.69), level);
	float ridge = value_noise(vec2(ray.x * 34.0, 4.0)) * 0.021;
	ridge += value_noise(vec2(ray.x * 160.0, 1.0)) * 0.006;
	if (down > 0.026 + ridge + warmth * 0.016) {
		COLOR = mix(vec3(0.40, 0.57, 0.65), vec3(0.91, 0.70, 0.55), warmth);
	}
	if (down > 0.068 + 0.009 * sin(ray.x * 56.0) + ridge * 0.4) {
		COLOR = vec3(0.39, 0.52, 0.61);
	}
	if (high_sky > 0.0) COLOR = mix(COLOR, alpine(ray), high_sky);
}
