// River, harbour and sea of a street circuit: one flat sheet, cut out where the ground map says land, or where the road runs in a trench.
// After dark the lights of the far shore lie on it as soft warm streaks.
shader_type spatial;

uniform sampler2D cover : hint_default_black, filter_linear, repeat_disable;
uniform vec4 cover_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec3 near_col : source_color = vec3(0.24, 0.38, 0.40);
uniform vec3 far_col : source_color = vec3(0.30, 0.48, 0.52);
global uniform float night;

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = (vec2(-wp.z, -wp.x) - cover_rect.xy) / cover_rect.zw;
	vec2 rim = min(uv, 1.0 - uv);
	if (min(rim.x, rim.y) > 0.0) {
		vec4 d = texture(cover, uv);
		if (d.g < 0.47 || d.a > 0.5) {
			discard;
		}
	}
	float away = -VERTEX.z;
	ALBEDO = mix(near_col, far_col, smoothstep(30.0, 500.0, away));
	ROUGHNESS = 0.16;
	SPECULAR = 0.6;
	float near = 1.0 - smoothstep(30.0, 160.0, away);
	vec2 slope = vec2(sin(wp.x * 0.9 + wp.z * 0.4 + TIME * 0.8) + sin(wp.x * 0.4 - wp.z * 1.2 + TIME * 0.6),
			sin(wp.z * 1.1 - wp.x * 0.3 + TIME * 0.7) + sin(wp.z * 0.5 + wp.x * 0.8 - TIME)) * 0.012 * near;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(slope.x, 1.0, slope.y)), 0.0)).xyz);
	vec3 dir = normalize(wp - CAMERA_POSITION_WORLD);
	float at = atan(dir.x, dir.z) * 46.0;
	float cell = fract(sin(floor(at) * 91.7) * 4373.0);
	float streak = smoothstep(0.62, 1.0, cell) * (1.0 - smoothstep(0.10, 0.42, abs(fract(at) - 0.5))) * smoothstep(40.0, 260.0, away) * (1.0 - smoothstep(0.03, 0.14, -dir.y)) * (0.7 + 0.3 * sin(wp.x * 0.7 + wp.z * 0.7 + TIME * 1.7));
	EMISSION = night * (vec3(1.0, 0.72, 0.42) * streak * 0.16 + vec3(0.010, 0.014, 0.024));
}
