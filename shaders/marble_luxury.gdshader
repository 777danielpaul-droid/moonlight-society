shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// Polierter Luxus-Marmor (prozedural, 3D): weisser Carrara/Calacatta und schwarzer Nero Marquina.
// Die Adern werden im Objektraum berechnet, laufen also ueber Kanten und Flaechen hinweg
// durchgehend weiter - wie bei echten, aus einem Block geschnittenen Platten.

uniform vec3 base_color : source_color = vec3(0.93, 0.925, 0.915);
uniform vec3 vein_color : source_color = vec3(0.40, 0.41, 0.45);
uniform vec3 vein_color2 : source_color = vec3(0.78, 0.68, 0.52);
uniform float vein_scale : hint_range(0.05, 1.5) = 0.30;
uniform float vein_width : hint_range(0.005, 0.2) = 0.05;
uniform float vein_amount : hint_range(0.0, 1.0) = 0.85;
uniform float halo_amount : hint_range(0.0, 1.0) = 0.22;
uniform float cloud_amount : hint_range(0.0, 0.5) = 0.10;
uniform float polish_roughness : hint_range(0.0, 1.0) = 0.10;
uniform float clearcoat_strength : hint_range(0.0, 1.0) = 0.9;

varying vec3 v_pos;

void vertex() {
	v_pos = VERTEX;
}

float hash13(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash13(i);
	float n100 = hash13(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash13(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash13(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash13(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash13(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash13(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash13(i + vec3(1.0, 1.0, 1.0));
	return mix(
		mix(mix(n000, n100, f.x), mix(n010, n110, f.x), f.y),
		mix(mix(n001, n101, f.x), mix(n011, n111, f.x), f.y),
		f.z
	);
}

float fbm(vec3 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 4; i++) {
		s += a * vnoise(p);
		p = p * 2.02 + vec3(3.1, 1.7, 5.3);
		a *= 0.5;
	}
	return s;
}

void fragment() {
	vec3 p = v_pos * vein_scale;

	// Domain-Warping: macht aus geraden Streifen die typischen, geschwungenen Marmoradern.
	vec3 warp = vec3(
		fbm(p * 0.9),
		fbm(p * 0.9 + vec3(7.3, 2.1, 4.4)),
		fbm(p * 0.9 + vec3(1.9, 8.2, 6.6))
	);

	// Hauptadern
	float t1 = dot(p, vec3(0.62, 0.31, 0.45)) + 3.2 * (warp.x - 0.5) + 1.6 * (fbm(p * 1.7 + warp * 2.2) - 0.5);
	float d1 = abs(fract(t1 + 0.5) - 0.5);
	float vein1 = 1.0 - smoothstep(0.0, vein_width, d1);
	float halo1 = 1.0 - smoothstep(0.0, vein_width * 5.0, d1);
	float patch1 = smoothstep(0.30, 0.70, fbm(p * 0.6 + vec3(11.0)));

	// Feine Nebenadern
	float t2 = dot(p, vec3(-0.40, 0.55, 0.35)) * 2.3 + 2.0 * (warp.y - 0.5) + 0.9 * (fbm(p * 3.1 + warp) - 0.5);
	float d2 = abs(fract(t2 + 0.5) - 0.5);
	float vein2 = (1.0 - smoothstep(0.0, vein_width * 0.55, d2)) * smoothstep(0.35, 0.75, fbm(p * 0.8 + vec3(21.0)));

	// Wolkige Grundtoene
	float cloud = fbm(p * 2.6 + vec3(5.0));
	vec3 col = base_color * (1.0 - cloud_amount + cloud_amount * 2.0 * cloud);
	col = mix(col, vein_color2, halo1 * patch1 * halo_amount * vein_amount);
	col = mix(col, vein_color, vein1 * patch1 * vein_amount);
	col = mix(col, vein_color, vein2 * 0.55 * vein_amount);

	ALBEDO = col;
	METALLIC = 0.0;
	SPECULAR = 0.62;
	ROUGHNESS = clamp(polish_roughness + 0.06 * cloud, 0.02, 1.0);
	CLEARCOAT = clearcoat_strength;
	CLEARCOAT_ROUGHNESS = 0.04;
}
