shader_type spatial;
uniform bool roof = false;
varying vec3 local;
varying vec3 tint;
varying vec3 pos;
void vertex(){
	local = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	pos = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	tint = pow(COLOR.rgb, vec3(2.2));
}
void fragment(){
	float u = roof ? local.z : local.x + local.z;
	float w = smoothstep(.26,1.0,cos(29.4*u));
	float v = 1.0 - smoothstep(.035,.32,fwidth(u));
	float grain = .97 + .03 * sin(pos.y * 6. + 1.7*cos(pos.z)*sin(pos.x*.33));
	ALBEDO = tint * grain * (1.0 + (.189*w - .066) * v);
	ROUGHNESS = roof ? .69 : .87;
}
