shader_type spatial;
render_mode blend_mix, specular_disabled;
// The lake surface. Its color comes from how deep the water is, read from the terrain's
// height texture, so no extra render pass is needed.
#include "res://world/shaders/palette.gdshaderinc"
#include "res://world/shaders/pixel_light.gdshaderinc"
#include "res://world/shaders/noise.gdshaderinc"
global uniform float world_time;
uniform float rainfall = 0.;
uniform float aurora = 0.;

// world.gd copies these from the Terrain node.
uniform sampler2D ground_height : filter_linear, repeat_disable;
uniform vec4 ground_area;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float ground_y(vec2 xz) {
	vec2 size = vec2(textureSize(ground_height, 0));
	vec2 uv = ((xz - ground_area.xy) / ground_area.zw * (size - 1.0) + 0.5) / size;
	return texture(ground_height, uv).r;
}

void fragment() {
	float depth = world_pos.y - ground_y(world_pos.xz);
	float t = world_time;
	vec2 cell = floor(world_pos.xz * 5.0) / 5.0;
	float ripple = sin(cell.x * 1.3 + cell.y * 0.5 + t * 1.1) + sin(cell.y * 2.1 - t * 0.8 + sin(cell.x * 0.7));
	int shade = depth < 0.3 ? 5 : (depth < 0.9 ? 4 : (depth < 1.8 ? 3 : 2));
	if (ripple > 1.6) {
		shade = min(shade + 1, 5);
	}
	if (ripple < -1.65) {
		shade = max(shade - 1, 0);
	}
	vec3 color = pal(WATER, shade);
	float foam_line = 0.08 + 0.05 * sin(t * 1.4 + cell.x * 0.9 + cell.y * 1.3);
	bool glint = hash(cell + floor(t * 1.5)) > 0.994 && depth > 0.6;
	if (depth < foam_line || glint) {
		color = pal(WATER, 6);
	}
	// Separate shallow shelves, a deep blue pool, and thin bands of moving
	// sky light. Moving the light carries its reflection across the water.
	float daylight = grove_phase.x;
	float sunset = grove_phase.z;
	float morning = grove_phase.y;
	float moon = (1.0-grove_orbit.z)*grove_orbit.w;
	vec3 deep = vec3(0.018,0.077,0.175);
	vec3 shelf = vec3(0.062,0.302,0.434);
	vec3 pool = mix(deep,shelf,smoothstep(0.0,6.0,float(shade)));
	if (depth < foam_line || glint) pool = vec3(0.32,0.64,0.755);
	vec3 lit = color * mix(vec3(0.64,0.755,1.0), vec3(1.),daylight);
	ALBEDO = mix(pool*0.83,lit,daylight);
	EMISSION = (1.0-daylight) * pool * 0.59;
	float edge = clamp(0.46 - cell.y*0.058,0.0,1.0);
	EMISSION += vec3(0.06,0.09,0.145)*edge*daylight*0.31;
	float axis = mix(1.22-2.4*grove_orbit.x, -3.5+4.65*grove_orbit.x, grove_orbit.z);
	axis += (cell.y+3.0) * (0.16-0.39*grove_orbit.x*grove_orbit.z);
	float wave = sin(cell.y*5.1+t*1.2) + 0.55*sin(cell.y*10.3-t*1.98+cell.x*0.77);
	float stripe = abs(cell.x - axis + wave*0.36);
	float reach = 1.0-smoothstep(0.2,1.05+edge*1.68,stripe);
	float broken = sin(cell.y*7.4+t*2.2+0.71*sin(cell.x*1.8+t))
		+ 0.48*sin(cell.x*3.0-cell.y*4.5-t*1.7);
	float streak = smoothstep(0.52,0.84,broken)*reach;
	float sparkle = smoothstep(1.02,1.31,broken)*reach;
	vec3 reflection = vec3(0.46,0.71,0.92)*moon + vec3(1.0,0.53,0.24)*sunset
		+vec3(0.97,0.56,0.53)*morning;
	EMISSION += reflection*grove_orbit.w*(0.15*reach+0.44*streak+0.41*sparkle)*smoothstep(0.0,0.72,depth);
	EMISSION += (morning*vec3(0.30,0.133,0.17)+sunset*vec3(0.37,0.117,0.065))*edge*edge;
	if (aurora>0.001) {
		float ribbon = sin(0.84*cell.x+0.35*wave+0.38*t);
		vec3 northern = mix(vec3(0.14,0.055,0.32),vec3(0.035,0.42,0.32),0.5+0.5*ribbon);
		EMISSION += northern*aurora*moon*smoothstep(0.0,0.85,depth)*(0.15+0.57*smoothstep(0.44,1.21,broken));
	}
	if (rainfall > 0.01) {
		vec2 tile = world_pos.xz * 1.38;
		float seed = hash(floor(tile));
		float age = fract(seed * 17.0 + t * (0.93 + seed * 0.5));
		float radius = length(fract(tile) - 0.5);
		float ring = 1.0 - smoothstep(0.009,0.044,abs(radius - age*0.46));
		EMISSION += vec3(0.31,0.51,0.63) * ring * (1.-age) * rainfall * (0.27+daylight*0.73);
	}
	ALPHA = depth < 0.5 ? 0.8 : 0.93;
	ROUGHNESS = 1.0;
}
