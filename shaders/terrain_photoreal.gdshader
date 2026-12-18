shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform float wetness : hint_range(0.0, 1.0) = 0.25;

varying vec3 v_world_pos;
varying vec3 v_world_norm;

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
		p = r * p * 2.06 + vec2(13.1, 7.4);
		a *= 0.48;
	}
	return v;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_norm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 wp = v_world_pos.xz;
	float elev = v_world_pos.y;
	float slope = 1.0 - clamp(v_world_norm.y, 0.0, 1.0);

	// 1. Multi-scale European meadow grass + crisp micro grass-blade detail (ZERO blurry green plane!)
	float macro = fbm2(wp * 0.025);
	float mid = fbm2(wp * 0.16);
	float tufts = noise2(wp * 2.8) * 0.45 + noise2(wp * 11.5) * 0.35 + noise2(wp * 32.0) * 0.20;

	vec3 grass_deep = vec3(0.068, 0.125, 0.048);
	vec3 grass_lush = vec3(0.125, 0.195, 0.068);
	vec3 grass_dry  = vec3(0.215, 0.205, 0.105);
	vec3 soil_col   = vec3(0.165, 0.135, 0.098);

	vec3 meadow = mix(grass_deep, grass_lush, smoothstep(0.22, 0.78, mid));
	meadow = mix(meadow, grass_dry, smoothstep(0.56, 0.88, macro) * 0.50);
	float soil_m = smoothstep(0.68, 0.88, noise2(wp * 0.38 + vec2(4.1, -2.8))) * 0.38;
	meadow = mix(meadow, soil_col, soil_m);
	meadow *= (0.76 + 0.48 * tufts);

	// 2. Stratified Alpine Limestone / Granite Cliff Rock on steep mountain slopes & high ridges!
	float strata = fbm2(vec2(wp.x * 0.05 + wp.y * 0.05, elev * 0.28)) * 0.65 + noise2(wp * 0.32 + vec2(elev * 0.5, 0.0)) * 0.35;
	vec3 rock_dark = vec3(0.15, 0.16, 0.175);
	vec3 rock_lite = vec3(0.36, 0.36, 0.35);
	vec3 rock = mix(rock_dark, rock_lite, smoothstep(0.22, 0.82, strata));

	float rock_mask = clamp(smoothstep(0.16, 0.44, slope + (strata - 0.5) * 0.14) + smoothstep(32.0, 62.0, elev) * 0.65, 0.0, 1.0);
	vec3 col = mix(meadow, rock, rock_mask);

	// Crisp procedural micro-relief normal bump (grass blade tufts vs rocky ledges)
	float eps = 0.08;
	float h0 = mix(tufts, strata, rock_mask);
	float hx = mix(noise2((wp + vec2(eps, 0.0)) * 11.5), fbm2(vec2((wp.x + eps) * 0.05 + wp.y * 0.05, elev * 0.28)), rock_mask);
	float hz = mix(noise2((wp + vec2(0.0, eps)) * 11.5), fbm2(vec2(wp.x * 0.05 + (wp.y + eps) * 0.05, elev * 0.28)), rock_mask);
	vec3 bump = normalize(vec3((h0 - hx) * mix(1.9, 3.2, rock_mask), (h0 - hz) * mix(1.9, 3.2, rock_mask), 1.0));

	// Rain moisture darkens soil, grass & alpine cliffs realistically
	col *= mix(1.0, 0.68, wetness * 0.85);

	ALBEDO = col;
	NORMAL_MAP = bump * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = mix(0.55, 0.95, rock_mask);
	METALLIC = 0.0;
	ROUGHNESS = mix(mix(0.92, 0.80, rock_mask), mix(0.68, 0.42, rock_mask), wetness);
}
