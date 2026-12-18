shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Dual 1K real asphalt PBR textures blended in world space -> zero visible tiling!
uniform sampler2D asphalt_albedo_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_normal_a : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_rough_a : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_albedo_b : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_normal_b : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

uniform bool show_markings = true;
uniform float road_wetness : hint_range(0.0, 1.0) = 0.36;
uniform float rain_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float night_factor : hint_range(0.0, 1.0) = 0.0;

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
	mat2 r = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < 4; i++) {
		v += a * noise2(p);
		p = r * p * 2.05 + vec2(17.3, 9.1);
		a *= 0.48;
	}
	return v;
}

// Animated concentric raindrop ripples inside water puddles!
vec2 eval_rain_ripples(vec2 wp, float t) {
	vec2 cell = floor(wp * 2.6);
	vec2 f = fract(wp * 2.6);
	vec2 grad = vec2(0.0);
	for (int dy = -1; dy <= 1; dy++) {
		for (int dx = -1; dx <= 1; dx++) {
			vec2 nb = cell + vec2(float(dx), float(dy));
			float rnd = hash21(nb);
			vec2 center = vec2(float(dx), float(dy)) + vec2(rnd, fract(rnd * 37.3));
			float life = fract(t * (1.25 + fract(rnd * 13.7) * 0.65) + rnd * 9.0);
			vec2 diff = f - center;
			float dist = length(diff);
			float ring_r = life * 0.58;
			float band = exp(-pow((dist - ring_r) * 26.0, 2.0)) * (1.0 - life) * smoothstep(0.0, 0.08, life);
			float wave = sin((dist - ring_r) * 52.0) * band;
			grad += normalize(diff + vec2(0.0001)) * wave;
		}
	}
	return grad;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 wp = v_world_pos.xz;

	// 1. Multi-scale world-space dual asphalt blend (completely eliminates UV tiling!)
	vec2 uv_a = wp * 0.24;
	vec2 uv_b = wp * 0.095 + vec2(3.7, -5.2);
	float macro_n = fbm2(wp * 0.055);
	float detail_n = noise2(wp * 0.85);
	float mix_ab = smoothstep(0.28, 0.72, macro_n);

	vec3 alb_a = texture(asphalt_albedo_a, uv_a).rgb;
	vec3 alb_b = texture(asphalt_albedo_b, uv_b).rgb;
	vec3 nrm_a = texture(asphalt_normal_a, uv_a).rgb * 2.0 - 1.0;
	vec3 nrm_b = texture(asphalt_normal_b, uv_b).rgb * 2.0 - 1.0;
	float rgh_a = texture(asphalt_rough_a, uv_a).r;

	vec3 asphalt_col = mix(alb_a, alb_b, mix_ab) * vec3(0.30, 0.32, 0.36);
	// Natural mineral aggregate sun-bleaching & subtle color temperature shift across blocks
	asphalt_col *= mix(0.86, 1.14, fbm2(wp * 0.022));

	// 2. Repaired rectangular tarmac patches (authentic European urban road maintenance!)
	vec2 patch_cell = floor(wp * 0.065);
	float p_rnd = hash21(patch_cell);
	float patch_mask = 0.0;
	float patch_seam = 0.0;
	if (p_rnd > 0.78) {
		vec2 pf = fract(wp * 0.065) - vec2(0.5);
		vec2 psize = vec2(0.18 + fract(p_rnd * 17.0) * 0.16, 0.14 + fract(p_rnd * 41.0) * 0.18);
		vec2 pd = abs(pf) - psize;
		float box_d = max(pd.x, pd.y);
		patch_mask = smoothstep(0.015, -0.015, box_d);
		patch_seam = smoothstep(0.016, 0.0, abs(box_d)) * 0.72;
	}
	// Newer darker bitumen patch tarmac
	asphalt_col = mix(asphalt_col, asphalt_col * 0.76, patch_mask * 0.82);

	// 3. Subtle dark tar-sealed bitumen cracks across aged asphalt (NEVER bright white veins!)
	float crack_f = abs(fbm2(wp * 0.38 + vec2(macro_n * 0.7, -macro_n * 0.5)) - 0.50);
	float tar_crack = smoothstep(0.0065, 0.001, crack_f) * smoothstep(0.60, 0.86, noise2(wp * 0.10 + 4.0));
	tar_crack = max(tar_crack, patch_seam);
	asphalt_col = mix(asphalt_col, vec3(0.025, 0.027, 0.032), tar_crack * 0.86);

	// 4. Tire-worn wheel tracks along left & right lanes + slight oil darkening in lane centers!
	float ux = fract(UV.x);
	float track_l = exp(-pow((ux - 0.24) * 11.0, 2.0)) + exp(-pow((ux - 0.38) * 11.0, 2.0));
	float track_r = exp(-pow((ux - 0.62) * 11.0, 2.0)) + exp(-pow((ux - 0.76) * 11.0, 2.0));
	float tire_wear = clamp(track_l + track_r, 0.0, 1.0);
	float shoulder_dust = smoothstep(0.14, 0.02, min(ux, 1.0 - ux));
	asphalt_col *= mix(1.0, 0.88, tire_wear * 0.75);
	asphalt_col = mix(asphalt_col, vec3(0.24, 0.24, 0.23), shoulder_dust * 0.22 * (1.0 - road_wetness * 0.5));

	// 5. Realistic weathered thermoplastic road markings (micro-chipped, ZERO fake glowing strips!)
	float paint_mask = 0.0;
	if (show_markings) {
		float edge_l = smoothstep(0.016, 0.004, abs(ux - 0.065));
		float edge_r = smoothstep(0.016, 0.004, abs(ux - 0.935));
		float center_line = smoothstep(0.015, 0.004, abs(ux - 0.50));
		float dash = smoothstep(0.03, 0.08, fract(UV.y * 0.72)) * smoothstep(0.56, 0.50, fract(UV.y * 0.72));
		float raw_mark = max(max(edge_l, edge_r) * 0.85, center_line * dash);
		// Authentic wear: tiny aggregate stones peeking through worn road paint!
		float paint_chip = smoothstep(0.26, 0.62, detail_n * 0.65 + (1.0 - rgh_a) * 0.45);
		paint_mask = raw_mark * paint_chip;
		vec3 marking_col = vec3(0.76, 0.80, 0.86); // Clean slightly cool European road paint
		asphalt_col = mix(asphalt_col, marking_col, paint_mask * 0.86);
	}

	// 6. Physically accurate puddles (Pfuetzen) + porous wet-tarmac darkening!
	float puddle_field = fbm2(wp * 0.088 + vec2(2.3, -4.1)) * 0.70 + noise2(wp * 0.24) * 0.30;
	// Subtle tendency for puddles to collect in worn wheel ruts & curb gutters!
	puddle_field += tire_wear * 0.07 + shoulder_dust * 0.08;
	float puddle_thresh = mix(1.06, 0.42, clamp(road_wetness, 0.0, 1.0));
	float puddle = smoothstep(puddle_thresh, puddle_thresh + 0.085, puddle_field) * smoothstep(0.14, 0.34, road_wetness);
	float wet_rim = smoothstep(puddle_thresh - 0.14, puddle_thresh + 0.02, puddle_field) * smoothstep(0.08, 0.30, road_wetness);

	// Wet asphalt physically darkens due to internal total reflection in water-filled mineral pores!
	float damp_dark = clamp(road_wetness * 0.58 + wet_rim * 0.36 + puddle * 0.28, 0.0, 0.68);
	asphalt_col *= mix(1.0, 0.44, damp_dark);

	// Normal map: crisp mineral gravel texture on dry asphalt -> mirror-flat water inside puddles + rain ripples!
	vec3 road_n = normalize(mix(nrm_a, nrm_b, mix_ab));
	road_n.xy *= mix(0.68, 0.38, damp_dark);
	vec3 water_n = vec3(0.0, 0.0, 1.0);
	if (rain_intensity > 0.04 && puddle > 0.05) {
		vec2 rip = eval_rain_ripples(wp, TIME) * rain_intensity * 0.14;
		water_n = normalize(vec3(rip.x, rip.y, 1.0));
	}
	vec3 final_n = normalize(mix(road_n, water_n, puddle));

	// Roughness: Dry matte mineral asphalt (0.76..0.92), keep tar seams matte so they never flash white!
	float dry_rgh = clamp(mix(0.76, 0.93, rgh_a) - tire_wear * 0.07 - tar_crack * 0.06, 0.66, 0.96);
	float damp_rgh = mix(dry_rgh, clamp(0.24 + rgh_a * 0.26, 0.22, 0.50), clamp(road_wetness * 0.85 + wet_rim * 0.35, 0.0, 1.0));
	damp_rgh = mix(damp_rgh, 0.62, paint_mask * (1.0 - puddle) * 0.65);
	float final_rgh = mix(damp_rgh, 0.024, puddle);

	ALBEDO = asphalt_col;
	NORMAL_MAP = final_n * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.85;
	METALLIC = mix(0.0, 0.06, puddle);
	SPECULAR = mix(0.44, 0.88, max(puddle, road_wetness * 0.55));
	ROUGHNESS = final_rgh;
	CLEARCOAT = clamp(puddle * 1.0 + wet_rim * road_wetness * 0.42, 0.0, 1.0);
	CLEARCOAT_ROUGHNESS = mix(0.18, 0.02, puddle);
	// Subtle retro-reflective glass-bead road paint catch at night under headlights (NEVER neon!)
	EMISSION = vec3(0.72, 0.78, 0.88) * (paint_mask * night_factor * 0.09);
}
