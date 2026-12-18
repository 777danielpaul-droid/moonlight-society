shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Base automotive paint / trim PBR properties (matches StandardMaterial3D 1:1 when undamaged!)
uniform vec4 paint_color : source_color = vec4(0.18, 0.04, 0.34, 1.0);
uniform float paint_metallic : hint_range(0.0, 1.0) = 0.85;
uniform float paint_roughness : hint_range(0.0, 1.0) = 0.14;
uniform float paint_clearcoat : hint_range(0.0, 1.0) = 1.0;
uniform float paint_clearcoat_roughness : hint_range(0.0, 1.0) = 0.05;
uniform vec3 paint_emission : source_color = vec3(0.0, 0.0, 0.0);
uniform float paint_emission_energy : hint_range(0.0, 4.0) = 0.0;
// 0 = metallic painted bodywork (exposes primer + bare steel), 1 = carbon/matte bumper polymer
uniform int surface_kind = 0;

// Up to 16 independent 3D impact & wall-scrape sites in chassis-local meters!
// dent_pos_rad[i]  = (x, y, z, radius_m)
// dent_dir_amp[i]  = (inward_dir_x, inward_dir_y, inward_dir_z, dent_depth_m)
// dent_scrape[i]   = (scrape_tangent_x, scrape_tangent_y, scrape_tangent_z, scrape_length_m)
// dent_meta[i]     = (scratch_intensity 0..1, seed_offset, unused, unused)
uniform int dent_count = 0;
uniform vec4 dent_pos_rad[16];
uniform vec4 dent_dir_amp[16];
uniform vec4 dent_scrape[16];
uniform vec4 dent_meta[16];

// Wheel arch positions in chassis-local meters so bodywork never clips through rotating wheels
uniform vec4 wheel_zones[4];

// Exact static per-mesh transform between mesh-local space and chassis_root space (meters)
// Set ONCE at car build time -> 0.00ms per-frame CPU overhead & immune to world precision/speed!
instance uniform vec4 m2c_r0 = vec4(1.0, 0.0, 0.0, 0.0);
instance uniform vec4 m2c_r1 = vec4(0.0, 1.0, 0.0, 0.0);
instance uniform vec4 m2c_r2 = vec4(0.0, 0.0, 1.0, 0.0);
instance uniform vec3 c2m_r0 = vec3(1.0, 0.0, 0.0);
instance uniform vec3 c2m_r1 = vec3(0.0, 1.0, 0.0);
instance uniform vec3 c2m_r2 = vec3(0.0, 0.0, 1.0);

varying vec3 v_car_pos;
varying vec3 v_car_norm;
varying vec3 v_ch_x_view;
varying vec3 v_ch_y_view;
varying vec3 v_ch_z_view;

float hash31(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.53);
	return fract(p.x * p.y);
}

float noise3d(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float n000 = hash31(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));
	float nx00 = mix(n000, n100, u.x);
	float nx10 = mix(n010, n110, u.x);
	float nx01 = mix(n001, n101, u.x);
	float nx11 = mix(n011, n111, u.x);
	return mix(mix(nx00, nx10, u.y), mix(nx01, nx11, u.y), u.z);
}

// Broad, authentic pressed-steel sheet-metal buckling folds (NO bumpy golf-ball dimples!)
float sheet_metal_fold(vec3 p) {
	float f1 = 1.0 - abs(noise3d(p * 2.35) * 2.0 - 1.0);
	float f2 = 1.0 - abs(noise3d(p * 4.40 + vec3(9.4, 3.7, 6.2)) * 2.0 - 1.0);
	return f1 * 0.72 + f2 * 0.28;
}

float wheel_guard(vec3 cp) {
	float g = 1.0;
	for (int w = 0; w < 4; w++) {
		float wr = wheel_zones[w].w;
		if (wr > 0.01) {
			float d = length(cp - wheel_zones[w].xyz);
			g *= smoothstep(wr * 0.78, wr * 1.24, d);
		}
	}
	// Protect tight cabin core & lower floorpan edge
	float cabin_core = smoothstep(0.45, 0.80, abs(cp.x)) + smoothstep(0.92, 1.42, abs(cp.z));
	float height_guard = smoothstep(0.10, 0.24, cp.y);
	return g * clamp(cabin_core, 0.22, 1.0) * height_guard;
}

// Evaluates exact 3D chassis-space dent displacement (meters) at point cp
vec3 eval_dent_displacement(vec3 cp) {
	vec3 total_disp = vec3(0.0);
	float guard = wheel_guard(cp);

	for (int i = 0; i < 16; i++) {
		if (i >= dent_count) {
			break;
		}
		vec3 dp = dent_pos_rad[i].xyz;
		float rad = max(dent_pos_rad[i].w, 0.14);
		float depth = dent_dir_amp[i].w;
		if (depth <= 0.001) {
			continue;
		}
		vec3 rel = cp - dp;
		float dist = length(rel);
		if (dist >= rad * 1.25) {
			continue;
		}

		float u = clamp(dist / rad, 0.0, 1.25);
		// Smooth broad inward sheet-metal crush + subtle buckled crease lip around rim
		float core = pow(clamp(1.0 - u, 0.0, 1.0), 1.60);
		float rim_buckle = sin(clamp(u, 0.0, 1.0) * 3.14159265);
		rim_buckle = rim_buckle * rim_buckle * smoothstep(0.42, 0.88, u) * (1.0 - smoothstep(0.88, 1.22, u));

		float seed = dent_meta[i].y;
		float fold = sheet_metal_fold(cp + vec3(seed * 2.1, seed * 0.9, seed * 1.7));
		float shaped = core * (0.76 + 0.34 * fold) - rim_buckle * 0.14 * (0.7 + 0.3 * fold);

		vec3 inward = dent_dir_amp[i].xyz;
		vec3 to_center = normalize(vec3(-cp.x, -max(cp.y - 0.55, 0.0) * 0.30, -cp.z * 0.45) + vec3(0.0001));
		vec3 push_dir = normalize(mix(inward, to_center, 0.25));

		total_disp += push_dir * (shaped * depth * guard);
	}

	// Keep physical vertex push deep & sculpted while preventing inner headlight housings/intakes from poking out!
	float max_d = (abs(cp.z) < 1.25) ? 0.082 : 0.118;
	float mag = length(total_disp);
	if (mag > max_d) {
		total_disp *= (max_d / mag);
	}
	return total_disp;
}

// Smooth broad sheet-metal heightfield for realistic warped clearcoat reflections in fragment()
float eval_dent_height_scalar(vec3 cp) {
	float h = 0.0;
	for (int i = 0; i < 16; i++) {
		if (i >= dent_count) {
			break;
		}
		vec3 dp = dent_pos_rad[i].xyz;
		float rad = max(dent_pos_rad[i].w, 0.14);
		float depth = dent_dir_amp[i].w;
		if (depth <= 0.001) {
			continue;
		}
		float dist = length(cp - dp);
		if (dist >= rad * 1.25) {
			continue;
		}
		float u = clamp(dist / rad, 0.0, 1.25);
		float core = pow(clamp(1.0 - u, 0.0, 1.0), 1.60);
		float rim = sin(clamp(u, 0.0, 1.0) * 3.14159265);
		rim = rim * rim * smoothstep(0.42, 0.88, u) * (1.0 - smoothstep(0.88, 1.22, u));
		float seed = dent_meta[i].y;
		float fold = sheet_metal_fold(cp + vec3(seed * 2.1, seed * 0.9, seed * 1.7));
		// Subtle crease sharpness near the dent fold without golf-ball micro-bumps
		h += (-core * (0.76 + 0.38 * fold) + rim * 0.16) * depth;
	}
	return h;
}

// Generates crisp, razor-sharp parallel automotive scratch lines (Kratzer) along a scrape ribbon!
// Returns vec3(hairline_clearcoat_scratch, primer_rim, deep_bare_metal_gouge)
vec3 eval_scratch_ribbon(float u_along, float u_across, float s_len, float band_w, float seed, out float out_edge) {
	// Taper length cleanly at start & end of wall/bumper contact
	float len_half = max(s_len * 0.52, 0.14);
	float along_t = abs(u_along) / len_half;
	if (along_t >= 1.08) {
		out_edge = 0.0;
		return vec3(0.0);
	}

	// Organic subtle curvature so long side-swipe lines follow the fender contour naturally
	float curve = sin(u_along * 2.8 + seed * 4.3) * 0.014 + (noise3d(vec3(u_along * 2.0, seed, 0.0)) - 0.5) * 0.018;
	float y_c = u_across + curve;
	float across_t = abs(y_c) / max(band_w, 0.08);
	if (across_t >= 1.15) {
		out_edge = 0.0;
		return vec3(0.0);
	}

	float env = smoothstep(1.08, 0.12, along_t) * smoothstep(1.12, 0.10, across_t);

	// 1. Hairline parallel clearcoat micro-scratches (razor-thin 0.5mm-1.5mm bright streaks!)
	float lane_fine = floor(y_c * 145.0 + seed * 11.0);
	float frac_fine = fract(y_c * 145.0 + seed * 11.0) - 0.5;
	float h_fine = hash21(vec2(lane_fine, floor(seed * 10.0) + 1.0));
	// Each individual scratch line has its own start/end length along the scrape!
	float line_span_f = smoothstep(0.0, 0.18, 0.55 + 0.45 * h_fine - along_t) * smoothstep(0.15, 0.92, noise3d(vec3(u_along * 3.2 + h_fine * 12.0, lane_fine * 0.7, seed)));
	float fine_active = step(0.56, h_fine) * line_span_f;
	float hairline = smoothstep(0.24, 0.03, abs(frac_fine)) * fine_active * env;

	// 2. Deeper medium gouge lines (1.5mm-3.5mm scraped grooves with primer border & gleaming steel core!)
	float lane_deep = floor(y_c * 52.0 + seed * 23.0);
	float frac_deep = fract(y_c * 52.0 + seed * 23.0) - 0.5;
	float h_deep = hash21(vec2(lane_deep, floor(seed * 10.0) + 7.0));
	float wobble_d = (noise3d(vec3(u_along * 5.5, lane_deep, seed)) - 0.5) * 0.24;
	float d_dist = abs(frac_deep + wobble_d);
	float line_span_d = smoothstep(0.0, 0.22, 0.45 + 0.52 * h_deep - along_t * 1.12);
	float deep_active = step(0.68, h_deep) * line_span_d * smoothstep(0.22, 0.78, noise3d(vec3(u_along * 4.5 + h_deep * 9.0, lane_deep, seed * 2.0)));

	float primer_line = smoothstep(0.26, 0.08, d_dist) * deep_active * env;
	float metal_line = smoothstep(0.13, 0.025, d_dist) * deep_active * step(0.76, h_deep) * env;

	// Signed edge slope across each groove so streetlights catch sharp metallic scratch glints!
	out_edge = sign(frac_deep + wobble_d) * smoothstep(0.26, 0.04, d_dist) * deep_active * env;
	return vec3(hairline, primer_line, metal_line);
}

// Evaluates all active scratches across all 16 impact/scrape slots!
// Returns vec4(clearcoat_scuff_and_hairlines, primer_mask, bare_metal_mask, impact_grime)
vec4 eval_scratches(vec3 cp, vec3 cn, out float out_groove_grad) {
	float hairlines = 0.0;
	float scuff_haze = 0.0;
	float primer = 0.0;
	float metal = 0.0;
	float grime = 0.0;
	float groove = 0.0;

	for (int i = 0; i < 16; i++) {
		if (i >= dent_count) {
			break;
		}
		vec3 dp = dent_pos_rad[i].xyz;
		float rad = max(dent_pos_rad[i].w, 0.14);
		float s_inten = dent_meta[i].x;
		float seed = dent_meta[i].y;
		if (s_inten <= 0.01) {
			continue;
		}

		vec3 s_dir = dent_scrape[i].xyz;
		float s_len = max(dent_scrape[i].w, rad * 0.90);
		vec3 rel = cp - dp;

		float max_reach = s_len * 0.65 + rad * 0.85;
		if (dot(rel, rel) > max_reach * max_reach) {
			continue;
		}

		// Project surface point into local scrape ribbon tangent frame
		vec3 t_dir = normalize(s_dir + vec3(0.0001));
		// Remove normal component so scratches wrap seamlessly around curved fenders & bumpers!
		vec3 surf_t = t_dir - cn * dot(t_dir, cn);
		if (length(surf_t) < 0.08) {
			surf_t = cross(cn, vec3(0.0, 1.0, 0.05));
		}
		surf_t = normalize(surf_t);
		vec3 surf_b = normalize(cross(cn, surf_t));

		float u_along = dot(rel, surf_t);
		float u_across = dot(rel, surf_b);
		float u_ortho = abs(dot(rel, cn));
		// Prevent scratches on left door from bleeding through onto the right door!
		float depth_fade = smoothstep(rad * 0.68, rad * 0.15, u_ortho);
		if (depth_fade <= 0.005) {
			continue;
		}

		float band_w = clamp(rad * 0.34, 0.11, 0.28);
		float g1 = 0.0;
		vec3 r1 = eval_scratch_ribbon(u_along, u_across, s_len, band_w, seed, g1);

		// Secondary slightly angled cross-scrape streaks right at hard crash impact core
		float ang = 0.24;
		float u_a2 = u_along * cos(ang) - u_across * sin(ang);
		float u_b2 = u_along * sin(ang) + u_across * cos(ang);
		float g2 = 0.0;
		vec3 r2 = eval_scratch_ribbon(u_a2, u_b2, s_len * 0.52, band_w * 0.85, seed + 4.9, g2) * 0.72;

		float w_m = depth_fade * s_inten;
		hairlines = max(hairlines, max(r1.x, r2.x) * w_m);
		primer = max(primer, max(r1.y, r2.y) * w_m);
		metal = max(metal, max(r1.z, r2.z) * w_m);
		groove += (g1 + g2 * 0.6) * w_m;

		// Subtle directional matte clearcoat abrasion ONLY tightly inside the scrape core (NO white blotches!)
		float core_d = sqrt((u_along / max(s_len * 0.48, 0.14)) * (u_along / max(s_len * 0.48, 0.14)) + (u_across / max(band_w * 0.9, 0.09)) * (u_across / max(band_w * 0.9, 0.09)));
		float core_mask = smoothstep(1.0, 0.15, core_d) * w_m;
		float micro_abrade = noise3d(vec3(u_along * 6.0, u_across * 68.0, seed));
		scuff_haze = max(scuff_haze, core_mask * smoothstep(0.35, 0.85, micro_abrade) * 0.42);

		// Crisp dark rubber/asphalt transfer mark tightly at the hardest impact center
		float dent_depth = dent_dir_amp[i].w;
		float impact_core = smoothstep(rad * 0.42, rad * 0.06, length(rel)) * clamp(dent_depth / 0.12, 0.0, 1.0) * depth_fade;
		grime = max(grime, impact_core * smoothstep(0.42, 0.82, micro_abrade) * 0.55);
	}

	out_groove_grad = clamp(groove, -1.0, 1.0);
	float combined_scuff = clamp(max(hairlines, scuff_haze), 0.0, 1.0);
	return vec4(combined_scuff, clamp(primer, 0.0, 1.0), clamp(metal, 0.0, 1.0), clamp(grime, 0.0, 1.0));
}

void vertex() {
	vec4 v4 = vec4(VERTEX, 1.0);
	vec3 car_p = vec3(dot(m2c_r0, v4), dot(m2c_r1, v4), dot(m2c_r2, v4));
	vec3 car_n = normalize(c2m_r0 * NORMAL.x + c2m_r1 * NORMAL.y + c2m_r2 * NORMAL.z);

	v_car_pos = car_p;
	v_car_norm = car_n;

	mat3 m2v = mat3(MODELVIEW_MATRIX);
	v_ch_x_view = normalize(m2v * vec3(c2m_r0.x, c2m_r1.x, c2m_r2.x));
	v_ch_y_view = normalize(m2v * vec3(c2m_r0.y, c2m_r1.y, c2m_r2.y));
	v_ch_z_view = normalize(m2v * vec3(c2m_r0.z, c2m_r1.z, c2m_r2.z));

	if (dent_count > 0) {
		vec3 car_disp = eval_dent_displacement(car_p);
		VERTEX += vec3(dot(c2m_r0, car_disp), dot(c2m_r1, car_disp), dot(c2m_r2, car_disp));
	}
}

void fragment() {
	vec3 base_col = paint_color.rgb;
	float met = paint_metallic;
	float rgh = paint_roughness;
	float cc = paint_clearcoat;
	float cc_rgh = paint_clearcoat_roughness;
	vec3 emi = paint_emission * paint_emission_energy;

	// Authentic 2-layer automotive metallic flake clearcoat + subtle lower-sill road micro-dust!
	if (surface_kind == 0) {
		float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
		// Deep rich metallic flop: richer hue straight-on, brighter metallic sheen toward edges
		float flop = pow(1.0 - ndv, 2.2);
		base_col *= mix(0.84, 1.12, flop * met + (1.0 - met) * 0.55);

		// Fine automotive metallic paint micro-flakes (catches sunlight & streetlights like real lacquer!)
		float flake = hash31(floor(v_car_pos * 185.0));
		float sparkle = smoothstep(0.76, 0.99, flake) * met;
		rgh = clamp(rgh - sparkle * 0.045, 0.05, 0.95);
		base_col += paint_color.rgb * (sparkle * 0.14);

		// Subtle lower-body sill road micro-patina (y < 0.28m) for grounded real-world authenticity
		float sill_dust = smoothstep(0.30, 0.10, v_car_pos.y) * noise3d(v_car_pos * 9.0) * 0.16;
		base_col = mix(base_col, vec3(0.24, 0.23, 0.22), sill_dust);
		rgh = mix(rgh, 0.62, sill_dust * 1.4);
		cc = mix(cc, 0.35, sill_dust * 1.8);
	}

	if (dent_count > 0) {
		// 1. Broad, authentic sheet-metal reflection warping across every Beule!
		float eps = 0.028;
		float h0 = eval_dent_height_scalar(v_car_pos);
		float hx = eval_dent_height_scalar(v_car_pos + vec3(eps, 0.0, 0.0));
		float hy = eval_dent_height_scalar(v_car_pos + vec3(0.0, eps, 0.0));
		float hz = eval_dent_height_scalar(v_car_pos + vec3(0.0, 0.0, eps));
		vec3 grad_car = vec3(hx - h0, hy - h0, hz - h0) / eps;
		vec3 cn = normalize(v_car_norm);
		vec3 tang_grad = grad_car - cn * dot(grad_car, cn);

		// 2. Razor-sharp directional Kratzer (hairlines -> primer rim -> gleaming bare steel)
		float groove_g = 0.0;
		vec4 scr = eval_scratches(v_car_pos, cn, groove_g);
		float scuff = scr.x;
		float primer = scr.y;
		float metal = scr.z;
		float grime = scr.w;

		vec3 scratch_bump = cross(cn, vec3(0.0, 1.0, 0.05));
		if (length(scratch_bump) < 0.05) {
			scratch_bump = vec3(1.0, 0.0, 0.0);
		}
		scratch_bump = normalize(scratch_bump) * (groove_g * 0.42);

		vec3 car_n_delta = -tang_grad * 1.18 + scratch_bump;
		vec3 view_delta = v_ch_x_view * car_n_delta.x + v_ch_y_view * car_n_delta.y + v_ch_z_view * car_n_delta.z;
		NORMAL = normalize(NORMAL + view_delta);

		// Crisp dent crease ambient occlusion so crushed folds read clearly even on bright white paint!
		float dent_ao = clamp(-h0 * 4.8, 0.0, 0.44);
		base_col *= (1.0 - dent_ao);
		emi *= (1.0 - clamp(dent_ao * 1.6 + primer * 0.8 + metal, 0.0, 1.0));

		if (surface_kind == 0) {
			// Adapt hairline/primer contrast smoothly for both dark metallic & bright white paints!
			float paint_luma = dot(paint_color.rgb, vec3(0.299, 0.587, 0.114));
			// a) Fine clearcoat hairline scratches
			vec3 hairline_col = mix(vec3(0.76, 0.79, 0.84), vec3(0.36, 0.38, 0.42), smoothstep(0.55, 0.88, paint_luma));
			base_col = mix(base_col, hairline_col, scuff * 0.58);
			cc = mix(cc, 0.10, clamp(scuff * 0.92 + dent_ao * 0.72, 0.0, 1.0));
			cc_rgh = mix(cc_rgh, 0.40, scuff);
			rgh = mix(rgh, 0.50, scuff * 0.80);
			met = mix(met, 0.28, scuff * 0.55);

			// b) Crisp automotive e-coat / primer rim along deep gouges (darker graphite under light paint!)
			vec3 primer_col = mix(vec3(0.46, 0.48, 0.52), vec3(0.22, 0.24, 0.27), smoothstep(0.50, 0.85, paint_luma));
			base_col = mix(base_col, primer_col, primer * 0.92);
			rgh = mix(rgh, 0.74, primer);
			met = mix(met, 0.06, primer);
			cc = mix(cc, 0.0, primer);

			// c) Razor-sharp exposed gleaming brushed steel/aluminum gouge core!
			vec3 steel_col = mix(vec3(0.80, 0.83, 0.88), vec3(0.54, 0.57, 0.62), smoothstep(0.60, 0.90, paint_luma));
			base_col = mix(base_col, steel_col, metal * 0.96);
			met = mix(met, 0.95, metal);
			rgh = mix(rgh, 0.20, metal);
			cc = mix(cc, 0.0, metal);

			// d) Dark rubber/concrete scuff transfer right at hard collision core
			base_col = mix(base_col, vec3(0.05, 0.05, 0.06), grime * 0.72);
			rgh = mix(rgh, 0.88, grime * 0.75);
		} else {
			// Dark carbon fiber / matte bumper polymer scrapes (crisp pale-grey frayed streaks)
			vec3 poly_scuff = vec3(0.38, 0.39, 0.42);
			base_col = mix(base_col, poly_scuff, clamp(scuff * 0.55 + primer * 0.68 + metal * 0.85, 0.0, 0.92));
			rgh = mix(rgh, 0.86, clamp(scuff + metal, 0.0, 1.0));
			met = mix(met, 0.08, scuff);
			cc = mix(cc, 0.0, scuff);
		}
	}

	ALBEDO = base_col;
	METALLIC = met;
	ROUGHNESS = rgh;
	CLEARCOAT = cc;
	CLEARCOAT_ROUGHNESS = cc_rgh;
	EMISSION = emi;
}
