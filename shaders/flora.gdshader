shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// Gras, Blumen und Buesche des Landschafts-Rings (terrain_flora.gd).
// INSTANCE_CUSTOM: rgb = Bluetenfarbe (sRGB), a = Helligkeit. Wind wiegt die Spitzen.

uniform float wind_strength = 0.09;
uniform vec4 dark_col : source_color = vec4(0.13, 0.26, 0.07, 1.0);
uniform vec4 light_col : source_color = vec4(0.42, 0.58, 0.17, 1.0);
uniform vec4 center_col : source_color = vec4(1.0, 0.8, 0.12, 1.0);
varying vec4 inst;

void vertex() {
	inst = INSTANCE_CUSTOM;
	vec3 wp = MODEL_MATRIX[3].xyz;
	float w = sin(TIME * 1.7 + wp.x * 0.35 + wp.z * 0.27) + 0.5 * sin(TIME * 3.1 + wp.x * 0.9 + wp.z * 1.3);
	float k = clamp(VERTEX.y, 0.0, 1.0);
	k *= k;
	VERTEX.x += w * wind_strength * k;
	VERTEX.z += w * wind_strength * 0.6 * k;
}

void fragment() {
	// UV.x = Verlauf Basis -> Spitze, UV.y = 0 Blatt/Busch, 1 Bluetenblatt (Instanzfarbe), 2 Bluetenmitte
	vec3 c = mix(dark_col.rgb, light_col.rgb, clamp(UV.x, 0.0, 1.0));
	if (UV.y > 1.5) {
		c = center_col.rgb;
	} else if (UV.y > 0.5) {
		c = pow(inst.rgb, vec3(2.2));
	}
	ALBEDO = c * inst.a;
	ROUGHNESS = 0.85;
	SPECULAR = 0.15;
	BACKLIGHT = ALBEDO * 0.35;
}
