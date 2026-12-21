shader_type spatial;
render_mode cull_disabled;
// Our own livery for the procedural MX-5 body (no maker or sponsor marks):
// white base, twin blue stripes over the bonnet and boot, an orange side band.
// Works in the body's object space (X right, Y up, -Z forward, metres).

uniform vec3 base_color : source_color = vec3(0.90, 0.91, 0.93);
uniform vec3 stripe_color : source_color = vec3(0.04, 0.28, 0.52);
uniform vec3 accent_color : source_color = vec3(0.95, 0.42, 0.04);

varying vec3 obj;
varying vec3 onrm;

void vertex() {
	obj = VERTEX;
	onrm = NORMAL;
}

void fragment() {
	vec3 c = base_color;
	float ax = abs(obj.x);
	if (abs(onrm.y) > 0.45 && ax > 0.06 && ax < 0.16 && obj.y > 0.4) {
		c = stripe_color;
	}
	float band = obj.y - (0.40 + 0.06 * obj.z);
	if (abs(onrm.x) > 0.55 && band > 0.0 && band < 0.045) {
		c = accent_color;
	}
	ALBEDO = c;
	ROUGHNESS = 0.22;
	SPECULAR = 0.6;
	CLEARCOAT = 0.6;
	CLEARCOAT_ROUGHNESS = 0.1;
}
