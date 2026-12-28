shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;

uniform sampler2D elevation : filter_linear, repeat_disable;
uniform sampler2D ripples : filter_linear_mipmap, repeat_enable;
uniform float storm = 0.0;
uniform float clock = 0.0;
uniform vec4 trail = vec4(0.); // first water contact, current position
uniform vec3 touch = vec3(-1.,0.,0.); // age, groundspeed, descent speed
varying vec2 p;

void vertex() {
	p = (MODEL_MATRIX * vec4(VERTEX,1.0)).xz;
}

// Model the widening bands of displaced water and foam from a finite track.
// Their width depends on the time elapsed as the aircraft slows down.
vec3 wake(vec2 point, float turbulence, vec2 chop) {
	vec2 path = trail.zw - trail.xy;
	float traveled = length(path);
	vec2 axis = traveled > .05 ? path/traveled : vec2(0.,1.);
	vec2 rel = point-trail.xy;
	float along = clamp(dot(rel,axis),0.,traveled);
	vec2 off = rel - axis*along;
	float offset = length(off);
	float speed = clamp(touch.y/34., .15, 1.5);
	float impact = clamp(touch.z*.27+.25,.25,1.55);
	float age = max(0.,touch.x - along/max(8.,touch.y)*1.47);
	float envelope = 1.-smoothstep(2.,30.,age);
	float width = 1.25+sqrt(age)*1.83+min((traveled-along)*.135,4.);
	float delta = offset - width + turbulence*.58;
	float ridge = exp(-abs(delta)*.77);
	float bow = (1.-smoothstep(0.,width*1.21, offset))*speed;
	float front = length(rel) - 3.35*sqrt(touch.x);
	float ring = exp(-abs(front)*.68) * impact;
	float swash = .41 * ridge + .53 * bow + .82 * ring;
	// Noise displaces only the wake; with no displaced water it must never
	// create whitecaps across the whole lake at the instant of contact.
	float foam = smoothstep(.03,.93,swash+.24*turbulence) * smoothstep(.0,.21,swash);
	foam *= envelope * exp(-.13*age);
	vec2 wave = off / max(.1,offset) * (ridge*sin(delta*2.46) + ring*sin(front*2.85));
	return vec3((.19*wave + .23*bow*chop)*envelope, foam);
}

void fragment() {
	vec2 uv = (p / 16.0 + 1024.5) / 2049.0;
	float depth = max(-18.0-texture(elevation,uv).r,0.0);
	float t = clock * (1.+.61 * storm);
	// Four differently oriented scales. Gradients come from a periodic
	// spectrum, so the texture edges and all mip levels join continuously.
	mat2 rot = mat2(vec2(.8,.6),vec2(-.6,.8));
	vec3 wide = texture(ripples,p/2187.-vec2(.0015,-.00071)*t).rgb-.5;
	vec3 swell = texture(ripples,rot*p/316.-vec2(.0079,.0019)*t+.032*wide.xy).rgb-.5;
	vec3 wave = texture(ripples,p/54.-vec2(.024,.0063)*t+.023*swell.xy).rgb-.5;
	vec3 fine = texture(ripples,rot*p/11.3-vec2(.051,.037)*t+.011*wave.xy).rgb-.5;
	float shore = 1.-smoothstep(.05,2.5,depth);
	vec2 slope = .132*wide.rg + .314*(transpose(rot)*swell.rg) + .419*wave.rg + .45*(transpose(rot)*fine.rg);
	slope *= (.73+1.46*storm)*(.97 + .81*wide.b)*(1.-.5*shore);
	float scatter = wave.b + .67*fine.b + .29*swell.b;
	float rim = (1.-smoothstep(.02,.16,depth+.125*scatter))*(.18+.61*storm);
	float foam = rim * (.63+scatter);
	if (touch.x >= 0.) {
		vec3 displaced = wake(p,3.8*scatter,wave.rg+fine.rg);
		slope += displaced.xy;
		foam = max(foam,displaced.z);
	}
	vec3 n = normalize(vec3(-slope.x,1.,-slope.y));
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	float fresnel = pow(1.0 - max(dot(VIEW,NORMAL),0.),4.);
	vec3 deep = mix(vec3(.005,.042,.045),vec3(.009,.022,.024),storm);
	vec3 shallow = mix(vec3(.092,.161,.097),vec3(.21,.159,.067),shore)*(1.-.52*storm);
	float dirt = smoothstep(.0,8.8,depth+.96*swell.b);
	vec3 water = mix(shallow,deep,dirt)*(.94+wide.b*.26+scatter*.09);
	water += vec3(.014,.029,.033)*fresnel;
	ALBEDO = mix(water,vec3(.67,.76,.73),min(.93,foam));
	ROUGHNESS = clamp(.154+.22*storm+.07*wide.g+.64*foam,.075,.95);
	SPECULAR = .29 - .13*foam;
}
