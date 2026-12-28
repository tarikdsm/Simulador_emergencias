// Distances below are metres. These materials are projected directly onto the
// common flight mesh so that the markings never float or fight with the runway.
uniform sampler2D asphalt : filter_linear_mipmap_anisotropic, repeat_enable;

float box2(vec2 p, vec2 h, float aa) {
	vec2 q = abs(p) - h;
	return 1.0 - smoothstep(-aa, aa, max(q.x, q.y));
}

float runway_digit(vec2 p, int value, float aa) {
	float s = 0.;
	if (value != 1) {
		s = box2(vec2(p.x,mod(p.y+4.0,8.0)-4.0),vec2(2.6, .74),aa)
				* box2(p,vec2(3.4,8.48),aa);
	}
	float offset = value == 1 ? .0 : 2.02;
	s = max(s,box2(p-vec2(offset,0.),vec2(.58,8.3),aa) *
			(value == 6 ? step(.0,p.y) : 1.));
	if (value == 6 || value == 8) {
		s = max(s,box2(p+vec2(2.02,0.),vec2(.58,8.3),aa));
	}
	return s;
}

vec3 airfield(vec2 p, vec3 base, float aa, float gravel) {
	float apron = box2(p-vec2(101.,229.),vec2(50.,177.),aa);
	float taxi = max(box2(p-vec2(57.,0.),vec2(6.,509.),aa),
			box2(vec2(p.x-28.5,abs(p.y)-503.),vec2(28.5,6.),aa));
	float strip = box2(p,vec2(15.,600.),aa);
	float parking = box2(p-vec2(191.,336.),vec2(12.,34.),aa);
	float pavement = max(max(strip,parking),max(apron,taxi));
	float alt = max(box2(p-vec2(2120.,-260.),vec2(14.,385.),aa),
			box2(p-vec2(-3650.,1570.),vec2(13.,440.),aa));
	if (alt > 0.) {
		vec3 dirt = p.x < 0.0 ? vec3(.27,.11,.044) : vec3(.105,.164,.03);
		return mix(base,dirt*(.5+gravel*.5),alt);
	}
	vec3 road = texture(asphalt,p/6.3).rgb;
	float wear = texture(asphalt,p/56.0).g;
	vec3 tarmac = mix(vec3(.039,.045,.051),vec3(.061,.064,.069),taxi*(1.0-strip));
	tarmac = mix(tarmac,vec3(.184,.175,.15),apron);
	tarmac = mix(tarmac,vec3(.153,.142,.114),parking);
	tarmac *= clamp(0.82 * road / .35 + 0.18 * wear/.35,vec3(.26),vec3(1.68));
	vec2 pp = p.y >= 0. ? p : -p;
	float dist = abs(pp.y);
	float edge = abs(pp.x);
	// Slab expansion joints and yellow lead-in lines on the apron.
	float joints = min(abs(mod(pp.x,6.)-3.),abs(mod(pp.y,6.)-3.));
	tarmac *= 1.0 - .34 * apron * (1.0-smoothstep(.012,.04+aa,joints));
	float bay = box2(vec2(p.x-187.,mod(p.y-310.,3.12)-1.56), vec2(3.52,.051),aa);
	tarmac = mix(tarmac,vec3(.41,.365,.318),bay*parking*step(p.y,342.));
	float pad = length(vec2(p.x-111.,mod(p.y+15.,30.)-15.));
	float ring = 1.-smoothstep(.04,.096+aa,abs(pad-6.8));
	tarmac *= 1.-.25 * apron * (1.-smoothstep(2.,6.,pad)) * (.39 + .94*wear);
	float yellow = max(box2(vec2(p.x-57.,p.y),vec2(.10,503.),aa),
			box2(vec2(p.x-35.,dist-503.),vec2(22.,.105),aa));
	yellow = max(yellow, box2(vec2(p.x-95.,mod(p.y+15.,30.)-15.),vec2(38.,.084),aa)*apron);
	yellow = max(yellow,box2(vec2(p.x-42.,dist-503.),vec2(.24,5.7),aa));
	yellow = max(yellow,ring*apron*step(72.,p.y)*step(p.y,350.));
	yellow = max(yellow,box2(vec2(abs(p.x-138.)-11.,p.y-381.),vec2(.116,7.),aa));
	yellow = max(yellow,box2(vec2(p.x-138.,abs(p.y-381.)-7.),vec2(11.,.116),aa));
	tarmac = mix(tarmac,vec3(.86,.493,.04),yellow*.88);
	// Touchdown rubber streaks over a slightly darker centre area.
	float tracks = exp(-pow((edge-1.35)*.89,2.)) + .43*exp(-pow((edge-3.15)*.8,2.));
	float mark = texture(asphalt,p/vec2(3.5,110.)).g;
	tarmac *= 1.-.74 * tracks * smoothstep(.14,.48,mark) * smoothstep(35.,347.,dist) * (1.-smoothstep(426.,533.,dist));
	float white = box2(vec2(edge-14.45,dist),vec2(.26,597.),aa);
	white = max(white,box2(vec2(pp.x,mod(dist+27.,54.)-27.),vec2(.265,15.5),aa)*step(dist,498.));
	float thresh = box2(vec2(mod(edge-1.,3.28)-1.64,dist-578.),vec2(.89,14.7),aa);
	white = max(white,thresh * box2(vec2(edge-7.5,dist-578.),vec2(6.6,15.),aa));
	white = max(white,box2(vec2(edge-7.55,dist-332.),vec2(2.18,18.5),aa));
	white = max(white,box2(vec2(abs(edge-7.55)-1.34,dist-447.),vec2(.71,10.5),aa));
	white = max(white,box2(vec2(edge,dist-595.),vec2(14.7,.85),aa));
	float digit = runway_digit(vec2(pp.x+3.9,dist-535.),p.y>=0.?3:1,aa) +
			runway_digit(vec2(pp.x-3.9,dist-535.),p.y>=0.?6:8,aa);
	white = max(white,min(1.,digit));
	tarmac = mix(tarmac,vec3(.77,.76,.671)*(.62+wear),white * .94);
	return mix(base,tarmac,pavement);
}

float river_x(float z){
	return -1460. + 360.*sin(z/855.) + 220.*sin(z/337.+1.) + 70.*sin(z/152.);
}

vec3 lanes(vec2 p, vec3 base, float aa, float gravel, float level){
	float a = abs(p.x - (690.+180.*sin(p.y/630.)+90.*cos(p.y/247.)));
	float b = abs(p.y - (1270.+186.*sin(p.x/653.)-80.*sin(p.x/390.)));
	float c = abs(p.x - (river_x(p.y) - 790. - 530.*exp(-pow((p.y+3150.)/1380.,2.))));
	c += 12. * (1.0-smoothstep(-2110.,-1750.,p.y));
	float road = abs(p.y-(339.+24.*sin((p.x-156.)/109.))) + 16.*step(p.x, 187.);
	road += 19.*smoothstep(793.,813.,p.x);
	float dist = min(a,min(b,c));
	dist = min(dist, road);
	float margin = dist + (gravel - 1.) * 1.58;
	float blend = 1. - smoothstep(2.65-aa,4.2+aa,margin);
	float edge = 1. - smoothstep(.27,.66+aa,abs(dist-1.4));
	float verges = smoothstep(1.65-aa,3.81+aa,margin);
	float ridge = 1. - smoothstep(.16,1.03+aa,dist);
	vec3 grit = vec3(.159,.092,.046)*(.5+.47*gravel);
	grit *= 1. + .25*edge - .13*ridge - .33*verges;
	return mix(base,grit,blend*level);
}
