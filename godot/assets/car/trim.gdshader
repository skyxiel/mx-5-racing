shader_type spatial;
render_mode cull_disabled;
// Leather, grained plastic, suede and cloth for the cockpit, worked out in object space: no texture files or UVs.
// The pattern fades to its mean where it is finer than a pixel, so it never shimmers.

uniform vec3 color : source_color = vec3(0.1);
uniform float rough = 0.7;
uniform float spec = 0.3;
uniform float grain = 0.0025;      // size of the pattern [m]
uniform float depth = 0.35;        // how strongly it bends the light
uniform int kind = 0;              // 0 leather or plastic grain, 1 woven cloth, 2 suede

varying vec3 obj;
varying vec3 onrm;

void vertex() {
	obj = VERTEX;
	onrm = NORMAL;
}

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void fragment() {
	float fade = clamp(1.4 - length(fwidth(obj)) / grain, 0.0, 1.0);
	vec3 c = color;
	if (fade > 0.0) {
		float h;
		if (kind == 1) {
			vec3 a = abs(onrm);
			vec2 p = (a.y > a.x && a.y > a.z ? obj.xz : (a.x > a.z ? obj.zy : obj.xy)) / grain;
			h = 0.5 + 0.5 * sin(p.x * PI) * sin(p.y * PI);
		} else {
			h = noise(obj / grain);
		}
		float d = (h - 0.5) * fade;
		c *= 1.0 + d * (kind == 2 ? 0.55 : 0.40);
		// Tilt the normal along the slope of the pattern on screen.
		vec3 px = dFdx(VERTEX);
		vec3 py = dFdy(VERTEX);
		float hx = dFdx(h);
		float hy = dFdy(h);
		vec3 g = cross(py, NORMAL) * hx + cross(NORMAL, px) * hy;
		float det = dot(px, cross(py, NORMAL));
		if (abs(det) > 1e-12) {
			NORMAL = normalize(NORMAL - clamp(g / det * grain * depth, vec3(-0.6), vec3(0.6)) * fade);
		}
	}
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = spec;
}
