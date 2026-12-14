shader_type canvas_item;

uniform float y_top = 8.0;
uniform float y_bottom = 44.0;
uniform float shine_pos = -1.0;

varying float v_y;
varying float v_x;

void vertex() {
	v_y = VERTEX.y;
	v_x = VERTEX.x;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float t = clamp((v_y - y_top) / max(y_bottom - y_top, 1.0), 0.0, 1.0);
	vec3 c0 = vec3(1.00, 0.99, 0.86);
	vec3 c1 = vec3(1.00, 0.88, 0.42);
	vec3 c2 = vec3(0.88, 0.64, 0.18);
	vec3 c3 = vec3(0.99, 0.84, 0.36);
	vec3 gold = t < 0.34 ? mix(c0, c1, t / 0.34)
		: (t < 0.74 ? mix(c1, c2, (t - 0.34) / 0.40)
		: mix(c2, c3, (t - 0.74) / 0.26));
	if (shine_pos >= 0.0) {
		float glint = clamp(1.0 - abs(v_x - shine_pos) / 56.0, 0.0, 1.0);
		gold = mix(gold, vec3(1.0, 1.0, 0.94), glint * 0.52);
	}
	// Solo tiñe el relleno claro; mantiene oscura la sombra.
	float lum = max(COLOR.r, max(COLOR.g, COLOR.b));
	vec3 rgb = lum > 0.5 ? gold * COLOR.rgb : COLOR.rgb;
	COLOR = vec4(rgb, tex.a * COLOR.a);
}
