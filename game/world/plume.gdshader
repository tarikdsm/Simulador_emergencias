shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;

uniform vec4 tint : source_color;
uniform int kind = 0;
varying float age;
varying float phase;
varying float fog;

float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(.1231,.3919,.103));
	q += dot(q,q.yzx+21.3);
	return fract((q.x+q.y)*q.z);
}
float noise(vec2 p){
	vec2 a = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash(a),hash(a+vec2(1,0)),f.x),mix(hash(a+vec2(0,1)),hash(a+vec2(1,1)),f.x),f.y);
}

void vertex() {
	age = INSTANCE_CUSTOM.y;
	phase = INSTANCE_CUSTOM.z*19.0 + float(INSTANCE_ID) * .781;
	float size = length(MODEL_MATRIX[0].xyz);
	float growth = kind==1 ? 0.74 - 0.49*age : .38 + age * (kind==0?2.74:1.14);
	if(kind==3) {
		VERTEX.x *= 0.27;
		growth=.21;
	}
	float rad = phase + age*1.5;
	mat2 rot = mat2(vec2(cos(rad),sin(rad)),vec2(-sin(rad),cos(rad)));
	VERTEX.xy = rot*VERTEX.xy * size * growth;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0],INV_VIEW_MATRIX[1],INV_VIEW_MATRIX[2],MODEL_MATRIX[3]);
	fog = smoothstep(.21,1.30,distance(CAMERA_POSITION_WORLD, MODEL_MATRIX[3].xyz));
}

void fragment() {
	vec2 p = UV*2.0-1.0;
	vec2 uv = p*3.0 + vec2(phase,age*1.6);
	float grain = noise(uv)*.55 + noise(uv*2.07)*.28 + noise(uv*4.18)*.17;
	float r = length(p) + (grain-.5)*.65;
	float edge = 1.0-smoothstep(.11,1.0,r);
	float alpha = edge * (1.-smoothstep(.2,1.,age)) * fog;
	vec3 color = tint.rgb * (.72+grain*.48);
	if(kind == 1) {
		color = mix(vec3(6.5,2.45,.24),vec3(1.09,.055,.008),clamp(r*.83 + age*.65,0.,1.));
		alpha *= .95;
	}
	if(kind == 3) color *= 3.;
	ALBEDO = color;
	ALPHA = alpha * tint.a;
}
