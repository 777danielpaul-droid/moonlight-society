shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D tex_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_rough : filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec4 base_tint : source_color = vec4(0.84, 0.79, 0.70, 1.0);
uniform float base_roughness : hint_range(0.0, 1.0) = 0.86;
uniform float normal_strength : hint_range(0.0, 2.0) = 0.78;
uniform float grime_strength : hint_range(0.0, 1.0) = 0.42;
uniform float wetness : hint_range(0.0, 1.0) = 0.25;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.53);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 alb = texture(tex_albedo, UV).rgb * base_tint.rgb;
	vec3 nrm = texture(tex_normal, UV).rgb;
	float rgh_t = texture(tex_rough, UV).r;

	// World-space architectural aging & mineral plaster variation (eliminates repetitive uniform walls!)
	vec2 w_horiz = vec2(v_world_pos.x + v_world_pos.z, v_world_pos.y);
	float patch_age = noise2(w_horiz * 0.14) * 0.6 + noise2(w_horiz * 0.45) * 0.4;
	alb *= mix(0.88, 1.09, patch_age);

	// Vertical rainwater drip streaks & subtle soot patina along facade faces
	float streak = noise2(vec2((v_world_pos.x + v_world_pos.z) * 1.4, v_world_pos.y * 0.18));
	float drip = smoothstep(0.54, 0.86, streak) * grime_strength * 0.24;

	// Ground-level sidewalk splash grime & capillary rising damp (y < 1.4m)
	float base_n = noise2(vec2((v_world_pos.x + v_world_pos.z) * 0.9, v_world_pos.y * 1.6));
	float splash = smoothstep(1.55, 0.08, v_world_pos.y) * (0.45 + 0.55 * base_n) * grime_strength;

	vec3 grime_col = vec3(0.16, 0.155, 0.145);
	alb = mix(alb, grime_col, clamp(splash * 0.68 + drip, 0.0, 0.62));

	// Rain moisture darkening & wet surface sheen on exposed stone/plaster
	alb *= mix(1.0, 0.72, wetness * 0.68);
	float final_rgh = clamp(mix(base_roughness * 0.75, base_roughness * 1.08, rgh_t), 0.28, 0.98);
	final_rgh = mix(final_rgh, final_rgh * 0.58, wetness * 0.75);

	ALBEDO = alb;
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = normal_strength;
	METALLIC = 0.02;
	ROUGHNESS = final_rgh;
}
