shader_type spatial;
render_mode cull_disabled;
// Our own livery for the procedural MX-5 body (no maker or sponsor marks):
// chosen base colour with race stripes, a rally scheme or nothing.
// Works in the body's object space (X right, Y up, -Z forward, metres).

uniform vec3 base_color : source_color = vec3(0.90, 0.91, 0.93);
uniform vec3 stripe_color : source_color = vec3(0.04, 0.28, 0.52);
uniform vec3 accent_color : source_color = vec3(0.95, 0.42, 0.04);

uniform bool bare_metal = false;   // unpainted aluminium (the Seven)
uniform bool side_band = true;
uniform int livery = 1;   // 0 plain, 1 race stripes, 2 rally

varying vec3 obj;
varying vec3 onrm;

void vertex() {
	obj = VERTEX;
	onrm = NORMAL;
}

void fragment() {
	vec3 c = base_color;
	float ax = abs(obj.x);
	if (livery == 1 && abs(onrm.y) > 0.45 && ax > 0.06 && ax < 0.16 && obj.y > 0.4) {
		c = stripe_color;
	}
	float band = obj.y - (0.40 + 0.06 * obj.z);
	if (side_band && livery == 1 && abs(onrm.x) > 0.55 && band > 0.0 && band < 0.045) {
		c = accent_color;
	}
	float rough = 0.22;
	if (livery == 2) {
		// Two slanted bands over the rear half of the flanks and the tail, blue ahead of orange.
		float slant = obj.z - 0.55 * (obj.y - 0.5);
		if (abs(onrm.y) < 0.75 || obj.z > 0.9) {
			if (slant > 0.36 && slant < 0.66) c = stripe_color;
			if (slant > 0.70 && slant < 0.86) c = accent_color;
		}
		// Matt black bonnet top, so the sun does not glare into the driver's eyes.
		if (abs(onrm.y) > 0.45 && obj.y > 0.55 && obj.z < -0.36 && obj.z > -1.78 && ax < 0.50 - 0.05 * (obj.z + 1.78)) {
			c = vec3(0.025);
			rough = 0.95;
		}
	}
	if (bare_metal) {
		rough = 0.38;
	}
	ALBEDO = c;
	METALLIC = bare_metal ? 0.7 : 0.0;
	ROUGHNESS = rough;
	SPECULAR = 0.6;
	CLEARCOAT = rough > 0.3 ? 0.0 : 0.6;
	CLEARCOAT_ROUGHNESS = 0.1;
}
