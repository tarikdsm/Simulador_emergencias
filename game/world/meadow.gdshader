shader_type spatial;
render_mode world_vertex_coords, cull_disabled, specular_disabled;

uniform sampler2D elevation : filter_nearest, repeat_disable;
uniform sampler2D countryside : source_color, filter_linear, repeat_disable;
uniform sampler2D farm_sites : hint_default_black, filter_nearest, repeat_disable;
uniform float step_size = .57;
uniform int side = 256;
uniform float far_distance = 78.;
varying vec3 tone;

vec3 hash(vec2 p) {
	vec3 p3 = fract(p.xyx * vec3(.1731, .2299, .1397));
	p3 += dot(p3, p3.yzx + 22.48);
	return fract((p3.xxy+p3.yzz)*p3.zyx);
}

float land(vec2 p) {
	vec2 uv = clamp(p/16.+1024.,vec2(0.),vec2(2047.99));
	ivec2 i = ivec2(floor(uv));
	vec2 w = fract(uv);
	float b = texelFetch(elevation,i+ivec2(1,0),0).r;
	float c = texelFetch(elevation,i+ivec2(0,1),0).r;
	if(w.x+w.y<1.) return texelFetch(elevation,i,0).r*(1.-w.x-w.y)+w.x*b+w.y*c;
	return texelFetch(elevation,i+ivec2(1),0).r*(w.x+w.y-1.)+(1.-w.x)*c+(1.-w.y)*b;
}

// Sparse 64 m pages. Only tiles containing a yard or a driveway have pixels.
bool farm_floor(vec2 p) {
	ivec2 cell = ivec2(floor(p/64.)) + ivec2(128);
	if (any(lessThan(cell,ivec2(0))) || any(greaterThan(cell,ivec2(255)))) return false;
	if (textureSize(farm_sites,0).x != 1024) return false;
	ivec2 key = ivec2(cell.x*2+(cell.y%2)*512,cell.y/2);
	int col = int(round(texelFetch(farm_sites,key,0).r*255.));
	if (col == 0) return false;
	int row = int(round(texelFetch(farm_sites,key+ivec2(1,0),0).r*255.));
	ivec2 pixel = ivec2(col-1,row+2)*64+ivec2(mod(p,64.));
	return texelFetch(farm_sites,pixel,0).r > .5;
}

bool trimmed(vec2 p) {
	if(abs(p.x)<15.15 && abs(p.y)<601.) return true;
	if(abs(p.x-57.)<6.18 && abs(p.y)<509.) return true;
	if(p.x>0. && p.x<57. && abs(abs(p.y)-503.)<6.1) return true;
	if(p.x>50.9 && p.x<151.1 && p.y>51.9 && p.y<406.1) return true;
	if(abs(p.x+3650.)<13. && abs(p.y-1570.)<440.) return true;
	if(abs(p.x-2120.)<14. && abs(p.y+260.)<385.) return true;
	if(abs(p.x-191.)<12.1 && abs(p.y-336.)<34.1) return true;
	if(p.x>187. && p.x<805. && abs(p.y-(339.+24.*sin((p.x-156.)/109.)))<4.2) return true;
	// Same valley roads as airfield.gdshaderinc. Skip trigonometry off route.
	if(p.x>415. && p.x<965. && abs(p.x-(690.+180.*sin(p.y/630.)+90.*cos(p.y/247.)))<4.1) return true;
	if(p.y>999. && p.y<1541. && abs(p.y-(1270.+186.*sin(p.x/653.)-80.*sin(p.x/390.)))<4.1) return true;
	if(p.x< -1590. && p.x> -3400. && p.y> -1980.) {
		float river = -1460.+360.*sin(p.y/855.)+220.*sin(p.y/337.+1.)+70.*sin(p.y/152.);
		float west = river-790.-530.*exp(-pow((p.y+3150.)/1380.,2.));
		if(abs(p.x-west)+12.*(1.-smoothstep(-2110.,-1750.,p.y))<4.1) return true;
	}
	return farm_floor(p);
}

void vertex() {
	vec2 index = vec2(float(INSTANCE_ID%side),float(INSTANCE_ID/side));
	vec2 cell = floor(CAMERA_POSITION_WORLD.xz/step_size) + index - float(side)*.5;
	vec3 jitter = hash(cell);
	vec2 p = (cell+jitter.xy)*step_size;
	float h = land(p);
	float d = distance(CAMERA_POSITION_WORLD.xyz,vec3(p.x,h,p.y));
	float count = 1.0 - smoothstep(far_distance*.46,far_distance,d);
	float height = (.31+.64*jitter.z)*count;
	// Keep grass short inside the airfield fence.
	if(abs(p.x-30.)<188. && abs(p.y)<725.) height *= .36;
	vec2 uv = (p/16.+1024.5)/2049.;
	vec3 a = textureLod(countryside,uv,0.).rgb;
	float tilt = TAU*jitter.z;
	mat2 rot = mat2(vec2(cos(tilt),sin(tilt)),vec2(-sin(tilt),cos(tilt)));
	vec2 tuft = rot*VERTEX.xz*step_size;
	float gust = sin(TIME*2.27+p.x*.62+p.y*.27)*.078;
	vec2 lean = vec2(gust+.04,gust*.56)*UV.y*min(1.,height*1.8);
	float y = VERTEX.y*height;
	if(h <= -17.98 || count<.002 || trimmed(p) || a.g<a.r*.78){
		VERTEX=vec3(p.x,h-1.,p.y);
	}else{
		VERTEX=vec3(p.x+tuft.x+lean.x,h-.036+y,p.y+tuft.y+lean.y);
	}
	// Keep clumps continuous with the shaded ground when distant blades
	// shrink. Occasional dry stems stand out without a fluorescent fringe.
	vec3 straw = mix(vec3(.86, .92, .65), vec3(1.19, .87, .58), smoothstep(.71,.98,jitter.y));
	tone = a * mix(vec3(.22,.26,.15),straw,UV.y) * (.68+.54*jitter.x);
	NORMAL = vec3(0.,1.,0.);
}
void fragment(){
	// On the back of a blade the renderer flips the normal. Light both faces
	// like the canopy so the meadow does not shimmer black against the sun.
	NORMAL = VIEW_MATRIX[1].xyz;
	ALBEDO = tone;
	ROUGHNESS = .98;
}
