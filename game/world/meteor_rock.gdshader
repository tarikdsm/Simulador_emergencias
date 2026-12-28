// SPDX-License-Identifier: GPL-3.0-only
// Cooled, dark fusion crust. Its surface is carried by the stone itself.
shader_type spatial;
render_mode cull_disabled;
uniform bool preparing = false;
varying vec3 local;

void vertex() {
	local = VERTEX;
	if (preparing) VERTEX = vec3(0.);
}

float speck(vec3 p) {
	p = fract(floor(p)*vec3(.1031,.103,.0973));
	p += dot(p,p.yxz+33.33);
	return fract((p.x+p.y)*p.z);
}

void fragment() {
	float chondrule = speck(local*16.);
	float fine = speck(local*94.);
	vec3 coal = mix(vec3(.011,.009,.009),vec3(.049,.037,.03),chondrule*.63+fine*.37);
	ALBEDO = mix(coal,vec3(.17,.131,.097),step(.945,chondrule)*smoothstep(.12,.88,fine));
	ROUGHNESS = .56+.28*chondrule;
	METALLIC = .18;
}
