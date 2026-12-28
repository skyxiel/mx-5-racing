shader_type spatial;
render_mode cull_disabled;
// Our own livery for the procedural MX-5 body (no maker or sponsor marks):
// chosen base colour with race stripes, a rally scheme or nothing.
// Works in the body's object space (X right, Y up, -Z forward, metres).

uniform vec3 base_color : source_color = vec3(0.90, 0.91, 0.93);
uniform vec3 stripe_color : source_color = vec3(0.04, 0.28, 0.52);
uniform vec3 accent_color : source_color = vec3(0.95, 0.42, 0.04);

uniform bool bare_metal = false;   // unpainted aluminium (the Seven)
uniform bool side_band = true;     // colours along the flanks (not on the Seven)
uniform float metallic_paint = 0.35;   // share of metal flake in the paint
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
	bool upper = abs(onrm.y) > 0.45 || (obj.z > 1.70 && obj.y > 0.59);     // runs on over the edge of the boot
	bool header = obj.y > 1.05 && obj.z < 0.30;                            // not on the windscreen frame
	if (livery == 1 && upper && !header && ax > 0.06 && ax < 0.16 && obj.y > (side_band ? 0.53 : 0.4)) {
		c = stripe_color;
	}
	if (side_band && livery == 1 && obj.y < 0.75) {
		// Blue lower flank that sweeps up over the rear wing, under an orange line with a gap of paint between them.
		float edge = 0.375 + 0.05 * smoothstep(-0.8, 0.8, obj.z) + 0.17 * smoothstep(0.75, 1.60, obj.z);
		edge = mix(0.235, edge, smoothstep(-1.80, -0.85, obj.z));          // low on the front bumper
		float over = obj.y - edge;
		bool flank = ax > 0.56;
		if (flank && over < 0.0) c = stripe_color;
		if (flank && over > 0.014 && over < 0.040) c = accent_color;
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
	bool lacquer = rough < 0.3;
	if (lacquer) {
		// Metallic paint under clear lacquer: the colour deepens towards the edges of the car.
		float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		c *= mix(0.62, 1.06, facing);
		rough = 0.36;
	}
	ALBEDO = c;
	METALLIC = bare_metal ? 0.7 : (lacquer ? metallic_paint : 0.0);
	ROUGHNESS = rough;
	SPECULAR = 0.6;
	CLEARCOAT = lacquer ? 1.0 : 0.0;
	CLEARCOAT_ROUGHNESS = 0.04;
}
