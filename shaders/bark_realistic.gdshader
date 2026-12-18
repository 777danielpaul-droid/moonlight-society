shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 bark_dark : source_color = vec3(0.11, 0.09, 0.075);
uniform vec3 bark_light : source_color = vec3(0.28, 0.23, 0.185);
uniform vec3 moss_color : source_color = vec3(0.12, 0.20, 0.09);
uniform float wetness : hint_range(0.0, 1.0) = 0.25;

varying vec3 v_local_pos;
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

float bark_height(vec2 uv) {
	// Deep vertical fissured European oak / linden bark furrows!
	vec2 p = vec2(uv.x * 16.0, uv.y * 3.4);
	float warp = noise2(p * 1.4) * 1.3;
	float furrow = 1.0 - abs(noise2(vec2(p.x + warp, p.y)) * 2.0 - 1.0);
	float fine = noise2(vec2(uv.x * 46.0, uv.y * 14.0));
	return furrow * 0.72 + fine * 0.28;
}

void vertex() {
	v_local_pos = VERTEX;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float h0 = bark_height(UV);
	float hx = bark_height(UV + vec2(0.006, 0.0));
	float hy = bark_height(UV + vec2(0.0, 0.006));
	vec3 bump = normalize(vec3((h0 - hx) * 4.5, (h0 - hy) * 2.2, 1.0));
	NORMAL_MAP = bump * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 1.15;

	float bark_var = noise2(v_world_pos.xz * 0.45 + UV * 4.0);
	vec3 col = mix(bark_dark, bark_light, smoothstep(0.18, 0.86, h0) * (0.78 + 0.36 * bark_var));

	// Subtle mossy base near tree roots (y < 1.25m) for grounded natural realism
	float moss_n = noise2(vec2(UV.x * 8.0, v_local_pos.y * 2.5));
	float moss = smoothstep(1.35, 0.15, v_local_pos.y) * smoothstep(0.42, 0.76, moss_n) * 0.58;
	col = mix(col, moss_color, moss);

	// Rain moisture darkens bark furrows naturally
	col *= mix(1.0, 0.64, wetness);
	ALBEDO = col;
	METALLIC = 0.0;
	ROUGHNESS = mix(0.92, 0.52, wetness);
}
