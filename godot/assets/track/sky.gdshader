// Clean sky (docs/STYLE_GUIDE.md): a wide band of haze on the horizon, sun or moon glow, stars after dark (DayCycle) and a
// few large flat clouds. No TIME, so its light map is baked once.
shader_type sky;

uniform vec3 top : source_color = vec3(0.09, 0.45, 0.74);
uniform vec3 horizon : source_color = vec3(0.82, 0.92, 0.90);
uniform vec3 cloud_lit : source_color = vec3(1.0, 0.98, 0.94);
uniform vec3 cloud_shade : source_color = vec3(0.82, 0.83, 0.88);
uniform float cover = 0.50;
uniform float glow = 1.0;             // of the sun, or the moon at night
uniform float stars = 0.0;            // 0 day .. 1 clear night

float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(p) + ivec2(65536)) * uvec2(1597334673u, 3812015801u);
	uint n = (q.x ^ q.y) * 1597334673u;
	n ^= n >> 15u;
	n *= 2246822519u;
	n ^= n >> 13u;
	return float(n) * (1.0 / 4294967295.0);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p, int octaves) {
	float a = 0.5, s = 0.0;
	for (int k = 0; k < octaves; k++) {
		s += a * vnoise(p);
		p = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 2.07 + vec2(13.7, 5.1);   // turned per octave: no aligned creases
		a *= 0.5;
	}
	return s;
}

void sky() {
	float h = max(EYEDIR.y, 0.0);
	vec3 c = 1.15 * mix(horizon, top, pow(h, 0.38));
	if (LIGHT0_ENABLED) {
		float d = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
		c += glow * LIGHT0_COLOR * (0.16 * pow(d, 6.0) + 0.30 * pow(d, 160.0));
		if (!AT_CUBEMAP_PASS) {
			c += max(glow, 0.3) * LIGHT0_COLOR * 6.0 * smoothstep(0.99985, 0.99993, d);
		}
	}
	if (stars > 0.0 && !AT_CUBEMAP_PASS && h > 0.0) {
		// One star at most per cell of a cube face: small round dots, a few of them brighter.
		vec3 a = abs(EYEDIR);
		vec2 f = a.y > max(a.x, a.z) ? EYEDIR.xz / a.y : (a.x > a.z ? vec2(EYEDIR.y, EYEDIR.z) / a.x + vec2(7.0) * sign(EYEDIR.x) : vec2(EYEDIR.y, EYEDIR.x) / a.z + vec2(19.0) * sign(EYEDIR.z));
		vec2 q = f * 90.0;
		vec2 cell = floor(q);
		float r = hash(cell);
		vec2 at = vec2(0.25) + 0.5 * vec2(hash(cell + 31.0), hash(cell + 57.0));
		float bright = r > 0.90 ? 0.25 + 0.9 * pow((r - 0.90) * 10.0, 6.0) : 0.0;
		c += stars * bright * vec3(0.90, 0.94, 1.0) * smoothstep(0.11, 0.03, distance(fract(q), at)) * smoothstep(0.0, 0.25, h);
	}
	if (h > 0.02) {
		vec2 p = EYEDIR.xz / (h + 0.16) * 0.95;
		float n = fbm(p + 4.0, 3);
		float m = smoothstep(cover, cover + 0.07, n) * smoothstep(0.05, 0.26, h);
		float lit = smoothstep(cover, cover + 0.30, fbm(p + 4.0 + LIGHT0_DIRECTION.xz * 0.18, 2));
		c = mix(c, 1.15 * mix(cloud_lit, cloud_shade, lit * 0.8), m * 0.9);
	}
	COLOR = c;
}
