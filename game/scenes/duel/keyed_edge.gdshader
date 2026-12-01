shader_type canvas_item;
// Bordes suaves para gráficos con color clave (alfa 0/255). El alfa se reconstruye con un
// B-spline cúbico 4x4 (contorno redondeado en vez de los escalones de la máscara) y su
// isolínea 0.5 se reduce a un píxel de pantalla, como una fuente SDF. El color es bilineal
// ponderado por alfa: los texeles transparentes no oscurecen el borde.
// COLOR en fragment() ya trae la textura multiplicada: se usa el del vértice (modulate).
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

vec4 bspline(float t) {
	float t2 = t * t;
	float t3 = t2 * t;
	return vec4(1.0 - 3.0 * t + 3.0 * t2 - t3, 4.0 - 6.0 * t2 + 3.0 * t3,
		1.0 + 3.0 * t + 3.0 * t2 - 3.0 * t3, t3) / 6.0;
}

void fragment() {
	ivec2 size = textureSize(TEXTURE, 0);
	ivec2 hi = size - 1;
	vec2 p = UV * vec2(size) - 0.5;
	ivec2 base = ivec2(floor(p));
	vec2 f = fract(p);
	vec4 wx = bspline(f.x);
	vec4 wy = bspline(f.y);
	float coverage = 0.0;
	vec3 rgb = vec3(0.0);
	float weight = 0.0;
	// Color de respaldo (B-spline) en la misma pasada: 16 lecturas por píxel, no 32.
	vec3 spread = vec3(0.0);
	for (int j = 0; j < 4; j++) {
		for (int i = 0; i < 4; i++) {
			vec4 c = texelFetch(TEXTURE, clamp(base + ivec2(i - 1, j - 1), ivec2(0), hi), 0);
			float s = wx[i] * wy[j] * c.a;
			coverage += s;
			spread += c.rgb * s;
			if (i >= 1 && i <= 2 && j >= 1 && j <= 2) {
				float w = (i == 1 ? 1.0 - f.x : f.x) * (j == 1 ? 1.0 - f.y : f.y) * c.a;
				rgb += c.rgb * w;
				weight += w;
			}
		}
	}
	// Fuera del borde bilineal no hay color propio: el texel opaco más cercano del bloque.
	if (weight < 1e-5) {
		rgb = spread;
		weight = coverage;
	}
	rgb /= max(weight, 1e-5);
	float edge = max(fwidth(coverage), 1e-4);
	float alpha = smoothstep(0.5 - edge, 0.5 + edge, coverage);
	COLOR = vec4(rgb, alpha) * tint;
}
