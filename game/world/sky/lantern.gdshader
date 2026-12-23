shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled;

void fragment() {
	vec2 p = (UV - 0.5) * 2.;
	float r = length(p);
	float core = 1.0 - smoothstep(0.086, 0.14, r);
	float halo = (1.0 - smoothstep(0.05, 1.0, r));
	ALBEDO = mix(vec3(0.96, 0.755, 0.13),vec3(1.0, 1.0, 0.71),core);
	ALPHA = (core + 0.38 * halo * halo) * COLOR.a;
}
