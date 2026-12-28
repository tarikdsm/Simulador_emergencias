shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;

uniform sampler2D elevation : filter_linear, repeat_disable;
uniform sampler2D ripples : filter_linear_mipmap, repeat_enable;
uniform float storm = 0.0;
varying vec2 p;

void vertex(){
	p = (MODEL_MATRIX * vec4(VERTEX,1.0)).xz;
}

void fragment() {
	vec2 uv = (p / 16.0 + 1024.5) / 2049.0;
	float bed = texture(elevation,uv).r;
	float depth = max(-18.0-bed,0.0);
	vec2 w = vec2(TIME*.025, -TIME*.036);
	vec2 n1 = texture(ripples,p / vec2(12., 6.) + w).rg;
	vec2 n2 = texture(ripples,p.yx / vec2(71.,115.) - w*.21).gr;
	vec2 n3 = texture(ripples,p / vec2(369.,123.) + w*.09).rg;
	vec2 wave = n1 + n2 + n3 - vec2(1.57,1.52);
	vec3 n = normalize(vec3(wave.x*(.24+storm*.5),1.,wave.y*(.33+storm*.6)));
	NORMAL = normalize((VIEW_MATRIX * vec4(n,0.)).xyz);
	float fresnel = pow(1.0 - max(dot(VIEW,NORMAL), 0.), 4.);
	vec3 deep = mix(vec3(.009,.048,.052), vec3(.008,.029,.032), storm);
	vec3 shallow = vec3(.046,.099,.067) * (1.0-storm*.5);
	ALBEDO = mix(shallow, deep, smoothstep(0.,6.5,depth)) * (.92 + n3.g*.16);
	ALBEDO += .026 * (1.-smoothstep(.0,.27,depth)) + vec3(.028,.059,.07) * fresnel;
	ROUGHNESS = .22 + .2 * storm + n3.x * .11;
	SPECULAR = .32;
	METALLIC = .0;
}
