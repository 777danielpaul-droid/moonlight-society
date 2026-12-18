shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D leaf_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D leaf_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 tint_a : source_color = vec3(0.84, 0.94, 0.74);
uniform vec3 tint_b : source_color = vec3(1.04, 0.96, 0.72);
uniform vec3 backlight_col : source_color = vec3(0.46, 0.62, 0.18);
uniform float wind_strength : hint_range(0.0, 2.5) = 0.65;
uniform float wetness : hint_range(0.0, 1.0) = 0.25;

varying vec3 v_world_pos;
varying float v_ao;
varying float v_var;

void vertex() {
	vec3 wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_pos = wpos;
	v_ao = COLOR.r;
	v_var = COLOR.g;
	float flex = COLOR.b;

	// Natural multi-harmonic branch sway + outer leaf flutter (zero rigid robot motion!)
	float t = TIME * (1.35 + wind_strength * 0.65);
	float phase = wpos.x * 0.32 + wpos.z * 0.27;
	float sway_x = sin(t + phase) * 0.085 + sin(t * 2.7 + wpos.y * 1.9 + phase * 1.8) * 0.028;
	float sway_z = cos(t * 0.88 + phase * 1.2) * 0.072 + cos(t * 2.4 + wpos.x * 1.7) * 0.024;
	float sway_y = sin(t * 1.9 + phase) * 0.022;

	float w_amp = flex * (0.55 + wind_strength * 0.95);
	VERTEX += vec3(sway_x, sway_y, sway_z) * w_amp;
}

void fragment() {
	vec4 tex = texture(leaf_albedo, UV);
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = 0.42;

	// Per-tree world-space subtle color variation so no two street trees look identical!
	float tree_seed = fract(sin(dot(floor(v_world_pos.xz * 0.22), vec2(12.9898, 78.233))) * 43758.5453);
	vec3 species_tint = mix(tint_a, tint_b, clamp(v_var * 0.65 + tree_seed * 0.35, 0.0, 1.0));

	// Darken interior foliage via baked canopy AO & slight rain-wet moisture darkening
	float wet_dark = mix(1.0, 0.78, wetness);
	vec3 col = tex.rgb * species_tint * mix(0.32, 1.08, v_ao) * wet_dark;

	ALBEDO = col;
	NORMAL_MAP = texture(leaf_normal, UV).xyz;
	NORMAL_MAP_DEPTH = 0.72;
	METALLIC = 0.0;
	// Restrained natural botanical cuticle sheen (never flashes chalky white at glancing angles!)
	ROUGHNESS = mix(0.78, 0.38, wetness);
	SPECULAR = mix(0.18, 0.46, wetness);
	// Warm translucent sunlight glow shining THROUGH outer canopy leaves!
	BACKLIGHT = backlight_col * mix(0.22, 0.82, v_ao);
}
