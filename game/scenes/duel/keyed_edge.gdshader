shader_type canvas_item;
// Reconstrucción vectorial C0-continua (MLAA sobre máscara alfa 0/1) + nitidez interior
// Catmull-Rom bicúbica con anti-ringing para gráficos con color clave (alfa 0/255).
// - En píxeles totalmente interiores o vacíos (vecindad 3x3 uniforme) no camina por el borde.
// - En bordes, mide la longitud real del escalón (hasta 16 téxeles) y reconstruye rectas
//   continuas en diagonales empinadas y arcos suaves en curvas, buscando el cruce en ±1 col/fila.
// - Usa TEXTURE directamente en fragment() (sin pasarlo como parámetro sampler2D) para evitar
//   avisos del compilador dummy de Godot en modo headless.
// - COLOR en fragment() ya trae la textura multiplicada: se usa el del vértice (modulate).
// Las texturas con alfa continuo conservan su cobertura original.
uniform bool preserve_soft_alpha = false;
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

vec4 catmull_rom(float t) {
	float t2 = t * t;
	float t3 = t2 * t;
	return vec4(
		-0.5 * t + t2 - 0.5 * t3,
		1.0 - 2.5 * t2 + 1.5 * t3,
		0.5 * t + 2.0 * t2 - 1.5 * t3,
		-0.5 * t2 + 0.5 * t3
	);
}

vec2 reconstruct_edge(float coord_along, float coord_across, int base_along, int base_across, int lo_steps, int hi_steps, float s_lo, float s_hi, float sign_side) {
	float a_lo = float(base_along - lo_steps) - 0.5;
	float a_hi = float(base_along + hi_steps) + 0.5;
	float len = max(a_hi - a_lo, 1.0);
	float t = clamp((coord_along - a_lo) / len, 0.0, 1.0);

	float d_across = 0.0;
	float slope = 0.0;
	if (s_lo != 0.0 && s_hi != 0.0) {
		if (s_lo == -s_hi) {
			d_across = mix(0.5 * s_lo, 0.5 * s_hi, t);
			slope = 1.0 / len;
		} else {
			float u = 2.0 * t - 1.0;
			d_across = 0.5 * s_lo * (u * u);
			slope = abs(2.0 * u / len);
		}
	} else if (s_lo != 0.0) {
		d_across = 0.5 * s_lo * (1.0 - t) * (1.0 - t);
		slope = abs((1.0 - t) / len);
	} else if (s_hi != 0.0) {
		d_across = 0.5 * s_hi * t * t;
		slope = abs(t / len);
	}

	float edge_pos = float(base_across) + 0.5 + d_across;
	float sd = (coord_across - edge_pos) * sign_side * inversesqrt(1.0 + slope * slope);
	return vec2(sd, len);
}

void fragment() {
	ivec2 size = textureSize(TEXTURE, 0);
	ivec2 hi = size - 1;
	vec2 p = UV * vec2(size) - 0.5;
	ivec2 base = ivec2(floor(p));
	vec2 f = fract(p);

	// 1. Color RGB nítido: Catmull-Rom 4x4 ponderado por alfa con anti-ringing.
	vec4 cx = catmull_rom(f.x);
	vec4 cy = catmull_rom(f.y);
	vec3 rgb_cr = vec3(0.0);
	float w_cr = 0.0;
	vec3 rgb_bi = vec3(0.0);
	float w_bi = 0.0;
	vec3 spread = vec3(0.0);
	float w_spread = 0.0;
	vec3 min_c = vec3(1.0);
	vec3 max_c = vec3(0.0);
	bool has_center = false;
	for (int j = 0; j < 4; j++) {
		for (int i = 0; i < 4; i++) {
			vec4 c = texelFetch(TEXTURE, clamp(base + ivec2(i - 1, j - 1), ivec2(0), hi), 0);
			float coverage = preserve_soft_alpha ? c.a : (c.a > 0.5 ? 1.0 : 0.0);
			vec2 dv = vec2(float(i - 1) - f.x, float(j - 1) - f.y);
			float ws = exp(-dot(dv, dv) * 0.6) * coverage;
			spread += c.rgb * ws;
			w_spread += ws;
			float wc = cx[i] * cy[j] * coverage;
			rgb_cr += c.rgb * wc;
			w_cr += wc;
			if (i >= 1 && i <= 2 && j >= 1 && j <= 2) {
				float wb = (i == 1 ? 1.0 - f.x : f.x) * (j == 1 ? 1.0 - f.y : f.y) * coverage;
				rgb_bi += c.rgb * wb;
				w_bi += wb;
				if (coverage > 0.0) {
					min_c = min(min_c, c.rgb);
					max_c = max(max_c, c.rgb);
					has_center = true;
				}
			}
		}
	}
	vec3 rgb;
	if (has_center && w_bi > 1e-4) {
		vec3 bi = rgb_bi / w_bi;
		if (w_cr > 0.25) {
			vec3 cr = clamp(rgb_cr / w_cr, min_c, max_c);
			rgb = clamp(bi + (cr - bi) * 1.25, min_c, max_c);
		} else {
			rgb = bi;
		}
	} else {
		rgb = spread / max(w_spread, 1e-5);
	}

	// 2. Contorno alfa C0-continuo: salida rápida fuera de la vecindad 3x3 del borde.
	ivec2 ic = ivec2(floor(p + 0.5));
	float a_center = texelFetch(TEXTURE, clamp(ic, ivec2(0), hi), 0).a > 0.5 ? 1.0 : 0.0;
	float sum3 = 0.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			sum3 += texelFetch(TEXTURE, clamp(ic + ivec2(i, j), ivec2(0), hi), 0).a > 0.5 ? 1.0 : 0.0;
		}
	}

	float alpha = 0.0;
	if (preserve_soft_alpha) {
		alpha = texture(TEXTURE, UV).a;
	} else if (sum3 < 0.5) {
		alpha = 0.0;
	} else if (sum3 > 8.5) {
		alpha = 1.0;
	} else {
		const int MAX_WALK = 16;
		bool has_v = false;
		vec2 best_v = vec2(1e6, 0.0);
		for (int dx = -1; dx <= 0; dx++) {
			int x0 = ic.x + dx;
			float aL = texelFetch(TEXTURE, clamp(ivec2(x0, ic.y), ivec2(0), hi), 0).a > 0.5 ? 1.0 : 0.0;
			float aR = texelFetch(TEXTURE, clamp(ivec2(x0 + 1, ic.y), ivec2(0), hi), 0).a > 0.5 ? 1.0 : 0.0;
			if (aL != aR) {
				int up = 0;
				float s_up = 0.0;
				for (int k = 1; k <= MAX_WALK; k++) {
					float l = texelFetch(TEXTURE, clamp(ivec2(x0, ic.y - k), ivec2(0), hi), 0).a > 0.5 ? 1.0 : 0.0;
					float r = texelFetch(TEXTURE, clamp(ivec2(x0 + 1, ic.y - k), ivec2(0), hi), 0).a > 0.5 ? 1.0 : 0.0;
					if (l == aL && r == aR) {
						up = k;
					} else {
						if (l == aR && r == aR) s_up = -1.0;
						else if (l == aL && r == aL) s_up = 1.0;
						break;
					}
				}
				int dn = 0;
				float s_dn = 0.0;
				for (int k = 1; k <= MAX_WALK; k++) {
					float l = texelFetch(TEXTURE, clamp(ivec2(x0, ic.y + k), ivec2(0), hi), 0).a > 0.5 ? 1.0 : 0.0;
					float r = texelFetch(TEXTURE, clamp(ivec2(x0 + 1, ic.y + k), ivec2(0), hi), 0).a > 0.5 ? 1.0 : 0.0;
					if (l == aL && r == aR) {
						dn = k;
					} else {
						if (l == aR && r == aR) s_dn = -1.0;
						else if (l == aL && r == aL) s_dn = 1.0;
						break;
					}
				}
				vec2 rv = reconstruct_edge(p.y, p.x, ic.y, x0, up, dn, s_up, s_dn, (aR > aL) ? 1.0 : -1.0);
				if (!has_v || abs(rv.x) < abs(best_v.x)) {
					best_v = rv;
					has_v = true;
				}
			}
		}

		bool has_h = false;
		vec2 best_h = vec2(1e6, 0.0);
		for (int dy = -1; dy <= 0; dy++) {
			int y0 = ic.y + dy;
			float aT = texelFetch(TEXTURE, clamp(ivec2(ic.x, y0), ivec2(0), hi), 0).a > 0.5 ? 1.0 : 0.0;
			float aB = texelFetch(TEXTURE, clamp(ivec2(ic.x, y0 + 1), ivec2(0), hi), 0).a > 0.5 ? 1.0 : 0.0;
			if (aT != aB) {
				int lf = 0;
				float s_lf = 0.0;
				for (int k = 1; k <= MAX_WALK; k++) {
					float t0 = texelFetch(TEXTURE, clamp(ivec2(ic.x - k, y0), ivec2(0), hi), 0).a > 0.5 ? 1.0 : 0.0;
					float b0 = texelFetch(TEXTURE, clamp(ivec2(ic.x - k, y0 + 1), ivec2(0), hi), 0).a > 0.5 ? 1.0 : 0.0;
					if (t0 == aT && b0 == aB) {
						lf = k;
					} else {
						if (t0 == aB && b0 == aB) s_lf = -1.0;
						else if (t0 == aT && b0 == aT) s_lf = 1.0;
						break;
					}
				}
				int rt = 0;
				float s_rt = 0.0;
				for (int k = 1; k <= MAX_WALK; k++) {
					float t0 = texelFetch(TEXTURE, clamp(ivec2(ic.x + k, y0), ivec2(0), hi), 0).a > 0.5 ? 1.0 : 0.0;
					float b0 = texelFetch(TEXTURE, clamp(ivec2(ic.x + k, y0 + 1), ivec2(0), hi), 0).a > 0.5 ? 1.0 : 0.0;
					if (t0 == aT && b0 == aB) {
						rt = k;
					} else {
						if (t0 == aB && b0 == aB) s_rt = -1.0;
						else if (t0 == aT && b0 == aT) s_rt = 1.0;
						break;
					}
				}
				vec2 rh = reconstruct_edge(p.x, p.y, ic.x, y0, lf, rt, s_lf, s_rt, (aB > aT) ? 1.0 : -1.0);
				if (!has_h || abs(rh.x) < abs(best_h.x)) {
					best_h = rh;
					has_h = true;
				}
			}
		}

		float sd = (a_center > 0.5) ? 1.0 : -1.0;
		if (has_v && !has_h) {
			sd = best_v.x;
		} else if (has_h && !has_v) {
			sd = best_h.x;
		} else if (has_v && has_h) {
			if (best_v.y > best_h.y + 0.5) {
				sd = best_v.x;
			} else if (best_h.y > best_v.y + 0.5) {
				sd = best_h.x;
			} else {
				sd = 0.5 * (best_v.x + best_h.x);
			}
		}

		float px_scale = max(length(vec2(dFdx(p.x), dFdy(p.y))), 1e-4);
		alpha = smoothstep(-0.65 * px_scale, 0.65 * px_scale, sd);
	}
	COLOR = vec4(rgb, alpha) * tint;
}
