shader_type canvas_item;
render_mode unshaded;
uniform float strength : hint_range(0.0, 1.0) = .8;
uniform float side_drift = .0;
uniform float speed = 0.0;
uniform bool glass = false;
uniform vec2 center = vec2(.5);
uniform float clock;

float hash(vec2 p){
	vec3 q=fract(p.xyx*vec3(.4131,.127,.1381));
	q+=dot(q,q.yzx+31.0);
	return fract((q.x+q.y)*q.z);
}
float sheet(vec2 coord, float scale, float t){
	vec2 uv=coord*scale;
	float col = floor(uv.x);
	float offset = hash(vec2(col,1.0));
	uv.y -= t*(1.04+.6*offset)+offset*97.;
	vec2 id=floor(uv);
	float random = hash(id);
	vec2 c = fract(uv)-.5;
	c.x += .41*sin(79.0*random);
	float w = .048+.092*random;
	float coverage = smoothstep(0.,.21,1.-length(vec2(c.x/w,c.y*3.82)));
	return coverage * max(random-.42,0.);
}
void fragment(){
	vec2 v = UV-center;
	v.x *= SCREEN_PIXEL_SIZE.y/SCREEN_PIXEL_SIZE.x;
	vec2 radial = v * speed;
	vec2 p = v;
	p.x -= p.y * (side_drift + .17 * radial.x);
	p.y *= .115;
	float rain = sheet(p,125.,clock*15.3) + .55*sheet(p+.31,187.,clock*21.1);
	float glint = .0;
	float ring = .0;
	if(glass){
		// Highlights are restricted to the forward windscreen.
		vec2 glass_uv = (UV-vec2(.5,.39)) * vec2(43.,25.);
		float j = hash(floor(glass_uv));
		vec2 drop = fract(glass_uv)-.5;
		drop += vec2(.28*sin(j*213.),.22*cos(j*138.));
		float fade = .5+.5*cos(clock*(1.3+3.5*j)+27.*j);
		drop.y *= .78;
		float shape = length(drop);
		float coverage = smoothstep(.84,.98,j) * smoothstep(.14,.41,fade);
		coverage *= 1.-smoothstep(.39,.59,UV.y);
		ring = (1.-smoothstep(.012,.055,abs(shape-.121))) * coverage;
		glint = (1.-smoothstep(.021,.065,length(drop-vec2(.042,.073)))) * coverage;
		rain *= 1.-smoothstep(.37,.62,UV.y);
	}
	float a = strength*(rain*.26 + .28*ring + .74*glint);
	COLOR = vec4(mix(vec3(.77,.83,.9),vec3(1.),glint),a);
}
