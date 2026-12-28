// Vehicles, people, animals and pit kit beside a track (PropMesh): flat vertex colours and one material code per face in UV.x:
// 0 plain, 1 paint, 2 glass, 3 metal, 4 lamp, 5 trousers, 6 skin, 7 hair or hat, 8 screen, 9 window lit after dark, 10 cloth in the paint colour.
// Copies in a MultiMesh carry their own paint in INSTANCE_CUSTOM.rgb and a number 0..1 in .a that picks trousers, skin and
// hair, so one mesh gives a mixed crowd. Colours are sRGB, as in building.gdshader.
shader_type spatial;
render_mode cull_disabled;              // seen from inside through the clear windows

global uniform float night;
global uniform float wetness;

varying flat vec4 own;

const vec3 TROUSERS[5] = vec3[](vec3(0.20, 0.25, 0.36), vec3(0.30, 0.30, 0.32), vec3(0.62, 0.54, 0.41), vec3(0.36, 0.44, 0.56), vec3(0.17, 0.17, 0.19));
const vec3 SKIN[5] = vec3[](vec3(0.88, 0.70, 0.58), vec3(0.80, 0.61, 0.48), vec3(0.62, 0.43, 0.32), vec3(0.42, 0.28, 0.21), vec3(0.92, 0.76, 0.66));
const vec3 HAIR[7] = vec3[](vec3(0.20, 0.14, 0.10), vec3(0.42, 0.29, 0.18), vec3(0.12, 0.11, 0.11), vec3(0.72, 0.58, 0.36), vec3(0.62, 0.62, 0.62), vec3(0.76, 0.20, 0.16), vec3(0.18, 0.32, 0.58));

void vertex() {
	own = INSTANCE_CUSTOM;
}

int pick(float seed, float mix_, int count) {
	return min(int(fract(seed * mix_) * float(count)), count - 1);
}

void fragment() {
	vec3 c = COLOR.rgb;
	float rough = 0.85, spec = 0.3, metal = 0.0;
	vec3 glow = vec3(0.0);
	int m = int(UV.x + 0.5);
	if (m == 10) {
		c *= own.rgb;
	} else if (m == 1) {
		c *= own.rgb;
		rough = 0.48;
		spec = 0.4;
	} else if (m == 2 || m == 9) {
		rough = 0.12;
		spec = 0.7;
		glow = m == 9 ? vec3(1.0, 0.76, 0.45) * 1.1 * night : vec3(0.0);
	} else if (m == 3) {
		rough = 0.35;
		metal = 0.4;
	} else if (m == 4) {
		rough = 0.25;
		spec = 0.6;
	} else if (m == 5) {
		c = TROUSERS[pick(own.a, 7.13, 5)];
	} else if (m == 6) {
		c = SKIN[pick(own.a, 23.7, 5)];
	} else if (m == 7) {
		c = HAIR[pick(own.a, 41.9, 7)];
	} else if (m == 8) {
		rough = 0.2;
		glow = pow(c, vec3(2.2)) * 0.8;
	}
	c = pow(max(c, vec3(0.0)), vec3(2.2));
	ALBEDO = c * (1.0 - 0.20 * wetness * float(m == 0 || m == 5));
	ROUGHNESS = mix(rough, 0.35, wetness * 0.6);
	SPECULAR = spec;
	METALLIC = metal;
	EMISSION = glow;
}
