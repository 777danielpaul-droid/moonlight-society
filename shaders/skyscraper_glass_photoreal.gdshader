shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D facade_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D facade_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D facade_rough : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D facade_emission : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

uniform float base_metallic : hint_range(0.0, 1.0) = 0.62;
uniform float base_roughness : hint_range(0.0, 1.0) = 0.14;
uniform float base_clearcoat : hint_range(0.0, 1.0) = 0.94;
uniform float night_factor : hint_range(0.0, 1.0) = 0.20;
uniform float wetness : hint_range(0.0, 1.0) = 0.25;

varying vec3 v_world_pos;
varying vec3 v_world_norm;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.53);
	return fract(p.x * p.y);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_norm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// Crisp world-aligned triplanar facade UV (zero stretching on arbitrary tower widths/heights!)
	vec3 an = abs(v_world_norm);
	vec2 f_uv;
	if (an.x > an.z) {
		f_uv = vec2(v_world_pos.z / 18.0, -v_world_pos.y / 22.0);
	} else {
		f_uv = vec2(v_world_pos.x / 18.0, -v_world_pos.y / 22.0);
	}

	// Subtle per-pane glass reflection tint & slight view-parallax interior depth shift!
	vec3 view_world = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec2 parallax_off = vec2(
		(an.x > an.z ? view_world.z : view_world.x),
		-view_world.y
	) * 0.016;

	vec3 alb = texture(facade_albedo, f_uv).rgb;
	vec3 nrm = texture(facade_normal, f_uv).rgb;
	float rgh_t = texture(facade_rough, f_uv).r;
	// Sample interior office lights with subtle depth parallax so rooms look recessed behind glass!
	vec3 emi_tex = texture(facade_emission, f_uv + parallax_off).rgb;

	// Per-pane subtle architectural glass waviness & color-temperature shift (eliminates flat CAD planes!)
	vec2 pane_id = floor(f_uv * vec2(8.0, 6.0));
	float pane_rnd = hash21(pane_id + floor(v_world_pos.xz * 0.04));
	float is_glass = smoothstep(0.45, 0.16, rgh_t);

	// Subtle individual glass-pane tint & realistic Fresnel reflection boost at grazing angles!
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, 3.2);
	alb *= mix(0.90, 1.12, pane_rnd);
	// Slight cool sky tint on glass at glancing angles
	alb = mix(alb, alb * 1.18 + vec3(0.06, 0.09, 0.13), is_glass * fresnel * 0.65);

	// Base street-level splash weathering near ground podium
	float base_grime = smoothstep(3.2, 0.0, v_world_pos.y) * 0.25 * (1.0 - is_glass);
	alb *= (1.0 - base_grime);

	// Glass panes stay razor-sharp & glossy (0.05..0.12); mullions stay brushed architectural metal/stone
	float final_rgh = mix(clamp(rgh_t * 0.85, 0.35, 0.88), clamp(base_roughness * (0.65 + 0.35 * pane_rnd), 0.04, 0.22), is_glass);
	final_rgh = mix(final_rgh, final_rgh * 0.62, wetness * 0.65);

	ALBEDO = alb;
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = 0.58;
	METALLIC = mix(0.24, base_metallic, is_glass);
	SPECULAR = mix(0.55, 0.98, is_glass);
	ROUGHNESS = final_rgh;
	CLEARCOAT = is_glass * base_clearcoat;
	CLEARCOAT_ROUGHNESS = mix(0.08, 0.03, wetness);
	// Office lights glow naturally at dusk/night, virtually zero in sunny daylight!
	EMISSION = emi_tex * mix(0.02, 1.12, night_factor) * is_glass;
}
