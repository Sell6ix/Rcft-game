shader_type canvas_item;
// Холмы «Канонады» в разрезе: трава или снег сверху, под ними грунт с пластами и камнями, внизу скала.
// Рисуется один раз в текстуру после каждого изменения земли (scripts/cannon_view.gd).

uniform sampler2D heights : filter_nearest, repeat_disable;   // R — высота сейчас, G — в начале раунда
uniform vec2 origin;
uniform vec2 size;
uniform float pixel = 0.0;        // 1 — пиксельный стиль
uniform vec3 grass : source_color = vec3(0.46, 0.69, 0.3);
uniform vec3 soil : source_color = vec3(0.66, 0.46, 0.3);
uniform vec3 rock : source_color = vec3(0.4, 0.4, 0.46);
uniform vec3 ink : source_color = vec3(0.08, 0.07, 0.11);
const float STEP = 2.0;
const float N = 801.0;
const float BED = 800.0;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 345.45));
	p += dot(p, p + 34.345);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

vec2 hh(float x) {
	float f = clamp(x / STEP, 0.0, N - 1.001);
	float i = floor(f);
	vec2 a = texture(heights, vec2((i + 0.5) / N, 0.5)).rg;
	vec2 b = texture(heights, vec2((i + 1.5) / N, 0.5)).rg;
	return mix(a, b, f - i);
}

// Камень: ячейка со случайным центром, плоский тёмный низ и светлый верх.
vec3 stones(vec3 base, vec2 p, float cell, float chance, vec3 tone) {
	vec2 g = floor(p / cell);
	float rnd = hash(g + 7.0);
	if (rnd > chance) {
		return base;
	}
	vec2 c = (g + 0.3 + 0.4 * vec2(hash(g + 1.0), hash(g + 2.0))) * cell;
	float r = cell * (0.13 + 0.13 * hash(g + 3.0));
	vec2 q = (p - c) * vec2(0.8, 1.15);
	float d = length(q) + (noise(p * 0.21) - 0.5) * r * 0.5;
	float edge = pixel > 0.5 ? 2.0 : 2.2;
	if (d > r + edge) {
		return base;
	}
	if (d > r) {
		return base * 0.5;
	}
	return dot(q, vec2(0.5, 0.86)) < -r * 0.15 ? tone * 1.22 : (dot(q, vec2(0.5, 0.86)) > r * 0.45 ? tone * 0.72 : tone);
}

void fragment() {
	vec2 p = origin + UV * size;
	vec2 now = hh(p.x);
	float inside = p.y - now.x;
	// настоящее расстояние до поверхности, а не по вертикали: иначе контур на крутых склонах тонкий
	float d = abs(inside);
	for (int i = -10; i <= 10; i++) {
		float dx = float(i) * 2.0;
		float y0 = hh(p.x + dx).x;
		float dy = inside >= 0.0 ? max(0.0, p.y - y0) : max(0.0, y0 - p.y);
		d = min(d, length(vec2(dx, dy)));
	}
	float line = pixel > 0.5 ? 2.0 : 3.2;
	if (inside < 0.0) {
		COLOR = vec4(ink, d < line ? 1.0 : 0.0);
	} else {
		float slope = (hh(p.x + 8.0).x - hh(p.x - 8.0).x) / 16.0;     // > 0 — склон вправо вниз (в тени)
		float n1 = noise(p * vec2(0.013, 0.02));
		float n2 = noise(p * 0.05 + 31.0);
		// грунт: пласты повторяют рельеф начала раунда, крупные пятна, к низу темнее ступенями
		float depth = p.y - now.y;
		float strata = depth + (n1 - 0.5) * 60.0;
		vec3 c = soil;
		if (mod(strata, 92.0) < 34.0) {
			c = soil * 0.9;
		}
		if (n2 > 0.66) {
			c *= 0.93;
		} else if (n2 < 0.3) {
			c *= 1.06;
		}
		float k = clamp((p.y - 420.0) / 420.0 + (n1 - 0.5) * 0.16, 0.0, 1.0);
		c *= mix(1.08, 0.62, floor(k * 5.0) / 5.0);
		c = stones(c, p, 74.0, 0.42, mix(rock, soil, 0.35) * mix(1.15, 0.8, k));
		c = stones(c, p + 40.0, 31.0, 0.2, soil * mix(0.86, 0.55, k));
		// скала: неразрушаемое дно
		float bed = p.y - BED + 6.0 + (noise(vec2(p.x * 0.05, 3.0)) - 0.5) * 16.0;
		if (bed > 0.0) {
			c = rock * (noise(p * vec2(0.03, 0.06)) > 0.55 ? 0.62 : 0.52);
			c = stones(c, p + 11.0, 46.0, 0.6, rock * 0.75);
			if (bed < 3.0) {
				c = ink;
			} else if (bed < 7.0) {
				c = rock * 0.95;
			}
		}
		// объём: у поверхности освещённая кромка слева и тень на правых склонах
		float edge = 26.0 + (n2 - 0.5) * 12.0;
		if (d < edge) {
			c *= slope > 0.35 ? 0.8 : (slope < -0.25 ? 1.12 : 1.0);
		}
		bool fresh = abs(now.x - now.y) > 5.0;
		if (!fresh && bed < 0.0) {
			float tuft = noise(vec2(p.x * 0.16, 1.0)) * 9.0 + noise(vec2(p.x * 0.045, 5.0)) * 9.0;
			float thick = 11.0 + tuft;
			if (d < thick) {
				c = grass;
				if (d < 5.0) {
					c = grass * 1.24;
				} else if (d > thick - 5.0) {
					c = grass * 0.72;
				}
				c *= slope > 0.45 ? 0.86 : 1.0;
			} else if (d < thick + line) {
				c = mix(ink, soil, 0.35);
			}
		} else if (bed < 0.0) {
			// свежая воронка или насыпь: по краю подпалина
			float burn = now.x > now.y ? 1.0 : 0.0;
			if (d < 6.0) {
				c = mix(soil * 1.12, ink, burn * 0.62);
			} else if (d < 12.0 + n2 * 6.0) {
				c = mix(c, ink, burn * 0.32);
			}
		}
		if (d < line) {
			c = ink;
		}
		COLOR = vec4(c, 1.0);
	}
}
