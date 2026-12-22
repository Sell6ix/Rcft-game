shader_type canvas_item;
// Задник «Канонады»: небо ступенями, светило, облака и два ряда дальних гор. Рисуется один раз за раунд.

uniform vec2 origin;
uniform vec2 size;
uniform float pixel = 0.0;
uniform float seed = 0.0;
uniform float stars = 0.0;
uniform float snowcap = 0.0;
uniform vec3 sky_top : source_color;
uniform vec3 sky_low : source_color;
uniform vec3 sun : source_color;
uniform vec3 cloud : source_color;
uniform vec3 far : source_color;
uniform vec3 near : source_color;
uniform vec2 sun_at = vec2(1240.0, 210.0);

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 345.45));
	p += dot(p, p + 34.345);
	return fract(p.x * p.y);
}

float n1(float x) {
	float i = floor(x);
	float f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(hash(vec2(i, seed)), hash(vec2(i + 1.0, seed)), f);
}

float ridge(float x, float s) {
	return n1(x * 0.0042 + s) * 0.62 + abs(n1(x * 0.011 + s * 3.0) - 0.5) * 0.5 + n1(x * 0.045 + s) * 0.06;
}

// Облако из кругов: 0 — мимо, 1 — низ (тень), 2 — верх.
float puff(vec2 p) {
	vec2 cell = vec2(430.0, 150.0);
	vec2 g = floor(p / cell);
	float best = 0.0;
	for (int gx = -1; gx <= 1; gx++) {
		vec2 c = g + vec2(float(gx), 0.0);
		if (hash(c + seed) > 0.55) {
			continue;
		}
		vec2 o = (c + vec2(0.3 + 0.4 * hash(c + 5.0), 0.55)) * cell;
		float k = 0.7 + 0.6 * hash(c + 9.0);
		if (p.y > o.y + 14.0 * k) {
			continue;
		}
		for (int i = 0; i < 5; i++) {
			float t = float(i) - 2.0;
			vec2 q = o + vec2(t * 32.0 * k, -abs(sin(t * 1.7 + hash(c) * 6.0)) * 12.0 * k);
			float r = (34.0 - abs(t) * 7.0) * k;
			if (length(p - q) < r) {
				best = max(best, length(p - q - vec2(-5.0, -8.0) * k) < r * 0.86 ? 2.0 : 1.0);
			}
		}
	}
	return best;
}

void fragment() {
	vec2 p = origin + UV * size;
	float t = clamp((p.y + 40.0) / 700.0, 0.0, 1.0);
	float bands = 9.0;
	float dith = pixel > 0.5 ? (mod(floor(p.x / 2.0) + floor(p.y / 2.0), 2.0) - 0.5) * 0.5 : (n1(p.x * 0.012) - 0.5) * 0.9;
	vec3 c = mix(sky_top, sky_low, floor(t * bands + dith) / bands);
	if (stars > 0.5) {
		vec2 g = floor(p / 46.0);
		vec2 o = (g + 0.15 + 0.7 * vec2(hash(g + 3.0), hash(g + 4.0))) * 46.0;
		if (hash(g + seed) < 0.4 && length(p - o) < 1.6 + hash(g) * 1.2) {
			c = mix(c, vec3(1.0), 0.75 * (1.0 - t));
		}
	}
	float ds = length(p - sun_at);
	if (ds < 128.0) {
		c = mix(c, sun, 0.14);
	}
	if (ds < 88.0) {
		c = mix(c, sun, 0.2);
	}
	if (ds < 52.0) {
		c = sun;
		if (length(p - sun_at - vec2(-8.0, -9.0)) > 47.0) {
			c = sun * 0.88;
		}
		if (stars > 0.5 && (length(p - sun_at - vec2(14.0, -12.0)) < 10.0 || length(p - sun_at - vec2(-16.0, 14.0)) < 7.0)) {
			c = sun * 0.84;
		}
	}
	float cl = puff(p + vec2(seed * 97.0, 0.0));
	if (cl > 0.5 && p.y < 430.0) {
		c = cl > 1.5 ? cloud : mix(cloud, sky_top, 0.28);
	}
	for (int i = 0; i < 2; i++) {
		float s = seed + float(i) * 17.0;
		float base = i == 0 ? 470.0 : 600.0;
		float amp = i == 0 ? 330.0 : 230.0;
		float y = base - ridge(p.x, s) * amp + 60.0;
		vec3 m = i == 0 ? far : near;
		if (p.y > y - 3.0) {
			c = m * 0.78;
		}
		if (p.y > y) {
			// свет слева, тень на правых склонах
			float sl = ridge(p.x + 14.0, s) - ridge(p.x - 14.0, s);
			float fold = n1(p.x * 0.017 + (p.y - y) * 0.004 + n1(p.y * 0.021 + s) * 1.6 + s);
			c = m * (sl < -0.004 && fold > 0.4 ? 0.93 : (fold > 0.82 ? 1.05 : 1.0));
			if (snowcap > 0.5 && p.y < y + 22.0 + fold * 30.0) {
				c = mix(m, vec3(1.0), sl < -0.004 ? 0.45 : 0.75);
			}
			c = mix(c, sky_low, clamp((p.y - y) / 420.0, 0.0, 0.55));
		}
	}
	COLOR = vec4(c, 1.0);
}
