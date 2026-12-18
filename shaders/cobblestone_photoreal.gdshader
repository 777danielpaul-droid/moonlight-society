shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D cobble_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cobble_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cobble_rough : filter_linear_mipmap_anisotropic, repeat_enable;

uniform float tile_scale = 0.32;
uniform float road_wetness : hint_range(0.0, 1.0) = 0.36;
uniform float rain_intensity : hint_range(0.0, 1.0) = 0.0;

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

float fbm2(vec2 p) {
	float v = 0.0;
	float a = 0.52;
	for (int i = 0; i < 4; i++) {
		v += a * noise2(p);
		p = p * 2.03 + vec2(11.3, 7.7);
		a *= 0.48;
	}
	return v;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 wp = v_world_pos.xz;
	vec2 uv = wp * tile_scale;

	vec3 alb = texture(cobble_albedo, uv).rgb;
	vec3 nrm = texture(cobble_normal, uv).rgb * 2.0 - 1.0;
	float rgh_t = texture(cobble_rough, uv).r;

	// Break repetition with warm/cool natural granite quarry color variation + mossy/sandy joints
	float macro_var = fbm2(wp * 0.08);
	vec3 stone_tint = mix(vec3(0.56, 0.55, 0.54), vec3(0.66, 0.64, 0.60), macro_var);
	vec3 col = alb * stone_tint;

	// Natural puddle pools collecting in low plaza hollows & stone joints (ZERO chrome mirror when dry!)
	float p_field = fbm2(wp * 0.11 + vec2(-5.4, 3.2)) * 0.72 + (1.0 - rgh_t) * 0.18 + noise2(wp * 0.35) * 0.10;
	float p_thresh = mix(1.04, 0.44, clamp(road_wetness, 0.0, 1.0));
	float puddle = smoothstep(p_thresh, p_thresh + 0.09, p_field) * smoothstep(0.16, 0.36, road_wetness);
	float damp = clamp(road_wetness * 0.65 + puddle * 0.35, 0.0, 1.0);

	col *= mix(1.0, 0.48, damp * 0.78);

	// Flattened reflective water surface inside puddle pools
	vec3 water_n = vec3(0.0, 0.0, 1.0);
	if (rain_intensity > 0.05 && puddle > 0.05) {
		float rip = sin(length(fract(wp * 2.2) - 0.5) * 44.0 - TIME * 12.0) * 0.08 * rain_intensity;
		water_n = normalize(vec3(rip, rip * 0.7, 1.0));
	}
	vec3 final_n = normalize(mix(nrm * vec3(0.75, 0.75, 1.0), water_n, puddle));

	// Authentic matte dry stone (0.64..0.88) -> damp polished cobbles (0.28..0.46) -> reflective puddles (0.03)
	float dry_rgh = clamp(mix(0.62, 0.88, rgh_t), 0.56, 0.92);
	float damp_rgh = mix(dry_rgh, clamp(0.24 + rgh_t * 0.28, 0.22, 0.52), damp);
	float final_rgh = mix(damp_rgh, 0.03, puddle);

	ALBEDO = col;
	NORMAL_MAP = final_n * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.72;
	METALLIC = mix(0.0, 0.04, puddle);
	SPECULAR = mix(0.42, 0.84, max(puddle, damp * 0.45));
	ROUGHNESS = final_rgh;
	CLEARCOAT = clamp(puddle * 0.96 + damp * road_wetness * 0.24, 0.0, 1.0);
	CLEARCOAT_ROUGHNESS = mix(0.20, 0.03, puddle);
}
