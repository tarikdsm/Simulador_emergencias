shader_type spatial;
render_mode cull_disabled, world_vertex_coords, specular_disabled;

uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform float begin_distance = 650.;
uniform float end_distance = 6500.;
varying vec4 atlas_uv;
varying float blend_angle;
varying vec3 tint;

void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	vec3 to_eye = CAMERA_POSITION_WORLD - base;
	float range = length(to_eye);
	float shift = INSTANCE_CUSTOM.z;
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), 1.);
	vec3 center = base + vec3(0., .5 * size.y, 0.);
	vec3 eye = normalize(CAMERA_POSITION_WORLD - center);
	vec3 right = normalize(vec3(eye.z + .000001, 0., -eye.x));
	vec3 up = cross(eye, right);
	if (range < begin_distance * shift || range > end_distance * shift) {
		VERTEX = center;
	} else {
		float height = mix(size.y, size.x, eye.y * eye.y);
		VERTEX = center + 1.24 * ((UV.x - .5) * right * size.x + (.5 - UV.y) * up * height);
	}
	NORMAL = vec3(0., 1., 0.);
	// Two neighbours in the atlas keep the canopy visible through steep turns.
	float row = clamp(asin(clamp(eye.y, 0., 1.)) * 6. / PI, 0., 3.);
	vec2 local_uv = UV;
	if (INSTANCE_CUSTOM.w > .5) {
		local_uv.x = 1. - local_uv.x;
	}
	vec2 offset = vec2(INSTANCE_CUSTOM.x, floor(row));
	atlas_uv.xy = (local_uv + offset) * .25;
	atlas_uv.zw = (local_uv + vec2(offset.x, min(3., offset.y + 1.))) * .25;
	blend_angle = smoothstep(.1, .9, fract(row));
	float variation = INSTANCE_CUSTOM.w - .5;
	tint = vec3(1. + .32 * variation, .98, 1. - .27 * variation) * INSTANCE_CUSTOM.y * 1.05;
}

void fragment() {
	vec4 a = texture(atlas, atlas_uv.xy);
	vec4 b = texture(atlas, atlas_uv.zw);
	vec4 sample_color = mix(a, b, blend_angle);
	ALPHA = sample_color.a;
	ALPHA_SCISSOR_THRESHOLD = .32;
	ALBEDO = sample_color.rgb * tint * mix(.55, 1., 1. - UV.y);
	ROUGHNESS = 1.;
}
