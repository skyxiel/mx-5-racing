// Low-poly grass tufts around the camera. Instances sit on a square lattice that wraps with the camera (nothing is
// rebuilt while driving); height and "is this grass?" come from the drive surface's own maps, so no tuft lands on a road.
shader_type spatial;
render_mode cull_disabled, specular_disabled, skip_vertex_transform;

uniform sampler2D height_map : filter_linear, repeat_disable;
uniform sampler2D grass_map : filter_linear, repeat_disable;
uniform vec4 map_rect;                 // world x, z of texel 0 and size [m] (z and x run backwards: ISO -> Godot)
uniform float extent = 60.0;           // lattice half size [m]
uniform vec3 base_col : source_color = vec3(0.38, 0.49, 0.20);
uniform vec3 tip_col : source_color = vec3(0.57, 0.64, 0.28);
uniform vec3 dry_col : source_color = vec3(0.72, 0.63, 0.36);

varying vec3 tint;

float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p)) + ivec2(65536)) * uvec2(1597334673u, 3812015801u);
	uint n = (q.x ^ q.y) * 1597334673u;
	return float(n) * (1.0 / 4294967295.0);
}

void vertex() {
	vec2 cam = CAMERA_POSITION_WORLD.xz;
	vec2 home = MODEL_MATRIX[3].xz;
	vec2 cell = floor((cam - home) / (2.0 * extent) + 0.5);
	vec2 at = home + cell * 2.0 * extent;
	float r1 = hash(at * 7.0), r2 = hash(at * 7.0 + 91.0), r3 = hash(at * 3.0 + 17.0);
	// ISO x = -z, ISO y = -x: texture u along ISO x, v along ISO y.
	vec2 uv = (vec2(-at.y, -at.x) - map_rect.xy) / map_rect.zw;
	float ok = step(0.98, textureLod(grass_map, uv, 0.0).r) * step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
	float d = distance(cam, at);
	float size = ok * (0.55 + 0.75 * r1) * (1.0 - smoothstep(0.65 * extent, 0.98 * extent, d));
	float a = r2 * 6.2831853;
	mat2 rot = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
	vec3 v = VERTEX * size;
	v.xz = rot * v.xz;
	v.x += 0.05 * UV.y * size * sin(TIME * 1.7 + at.x * 0.35 + at.y * 0.21);
	vec3 w = vec3(at.x + v.x, textureLod(height_map, uv, 0.0).r + v.y - 0.03, at.y + v.z);
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(w, 1.0));
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	tint = mix(base_col, mix(tip_col, dry_col, step(0.86, r3)), UV.y);
}

void fragment() {
	ALBEDO = tint;
	ROUGHNESS = 1.0;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
