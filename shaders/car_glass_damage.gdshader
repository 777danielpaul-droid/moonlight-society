shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 glass_color : source_color = vec4(0.025, 0.03, 0.05, 1.0);
uniform float glass_metallic : hint_range(0.0, 1.0) = 0.50;
uniform float glass_roughness : hint_range(0.0, 1.0) = 0.04;

// Up to 6 glass spiderweb fracture impact points in chassis-local meters!
// glass_hits[i] = (x, y, z, crack_radius_m)
uniform int crack_count = 0;
uniform vec4 glass_hits[6];

instance uniform vec4 m2c_r0 = vec4(1.0, 0.0, 0.0, 0.0);
instance uniform vec4 m2c_r1 = vec4(0.0, 1.0, 0.0, 0.0);
instance uniform vec4 m2c_r2 = vec4(0.0, 0.0, 1.0, 0.0);

varying vec3 v_car_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

// Crisp spiderweb radial + concentric tempered-glass crack pattern
float eval_spiderweb(vec3 cp, vec3 hit_p, float rad, float seed) {
	vec3 rel = cp - hit_p;
	float dist = length(rel);
	if (dist >= rad) {
		return 0.0;
	}
	float u = dist / max(rad, 0.08);
	// Project onto dominant glass plane
	vec2 p2 = vec2(rel.x + rel.z * 0.42, rel.y * 1.15 - rel.z * 0.25);
	float ang = atan(p2.y, p2.x);
	float spokes = 11.0 + floor(fract(seed * 7.1) * 6.0);
	float sector = floor((ang + 3.14159265) / 6.2831853 * spokes);
	float jitter = (hash21(vec2(sector, seed)) - 0.5) * 0.22;
	float radial_wave = abs(fract((ang + 3.14159265) / 6.2831853 * spokes + jitter + u * 0.45 * (hash21(vec2(sector + 3.0, seed)) - 0.5)) - 0.5);
	float radial_line = smoothstep(0.048 / max(u + 0.25, 0.25), 0.008, radial_wave);

	// Concentric shattered rings linking the radial spokes
	float ring_freq = 4.5 + hash21(vec2(sector, seed + 1.7)) * 3.0;
	float ring_wave = abs(fract(u * ring_freq + hash21(vec2(sector, seed + 5.3)) * 0.4) - 0.5);
	float ring_line = smoothstep(0.055, 0.010, ring_wave) * smoothstep(0.95, 0.20, u);

	// Dense milky crushed white impact bullseye
	float bullseye = smoothstep(0.18, 0.02, u);
	float fade = smoothstep(1.0, 0.22, u);
	return clamp((max(radial_line * 0.92, ring_line * 0.72) + bullseye * 0.85) * fade, 0.0, 1.0);
}

void vertex() {
	vec4 v4 = vec4(VERTEX, 1.0);
	v_car_pos = vec3(dot(m2c_r0, v4), dot(m2c_r1, v4), dot(m2c_r2, v4));
}

void fragment() {
	float crack = 0.0;
	for (int i = 0; i < 6; i++) {
		if (i >= crack_count) {
			break;
		}
		crack = max(crack, eval_spiderweb(v_car_pos, glass_hits[i].xyz, glass_hits[i].w, float(i) * 1.37 + 0.5));
	}
	vec3 crack_col = vec3(0.84, 0.90, 0.96);
	ALBEDO = mix(glass_color.rgb, crack_col, crack * 0.88);
	METALLIC = mix(glass_metallic, 0.12, crack);
	ROUGHNESS = mix(glass_roughness, 0.62, crack);
	CLEARCOAT = mix(1.0, 0.15, crack);
	CLEARCOAT_ROUGHNESS = mix(0.04, 0.48, crack);
	// Subtle light catch on sharp glass fracture edges at night!
	EMISSION = crack_col * (crack * 0.14);
}
