shader_type sky;

uniform sampler2D panorama : filter_linear, repeat_enable, source_color;
uniform vec2 align_sun = vec2(0.);
uniform vec3 sky_tint = vec3(1.);
uniform float contrast = 1.;
uniform float exposure = 1.;
uniform float horizon = 0.;
uniform bool moonlit = false;
uniform bool overcast = false;
uniform vec3 moon_direction = vec3(0., 1., 0.);
uniform sampler3D night_field : repeat_enable, filter_linear;

vec3 star_seed(vec2 cell) {
	vec3 p = fract(cell.xyx * vec3(.1031, .11369, .13787));
	p += dot(p, p.yzx + 19.19);
	return fract((p.xxy + p.yzz) * p.zyx);
}

vec3 stars(vec3 ray, float pixel, float frequency) {
	// Projeção estereográfica contínua no hemisfério superior.
	float projection = 1. + max(ray.y, 0.);
	vec2 grid = frequency * ray.xz / projection;
	vec3 seed = star_seed(floor(grid));
	vec2 p = (fract(grid) - .13 - .74 * seed.xy) * projection / frequency;
	float energy = pow(seed.z, 28.);
	float radius = .00025 + .00022 * energy;
	float variance = radius*radius + .19 * pixel*pixel;
	float core = exp(-.5 * dot(p,p) / variance) * radius*radius / variance;
	vec3 tint = mix(vec3(.64,.79,1.), vec3(1.,.86,.68), seed.x * seed.y);
	return tint * core * (.09 + 1.63 * energy) * smoothstep(.80, .87, seed.z);
}

float cloud_field(vec3 p) {
	return textureLod(night_field, p, 0.).r;
}

vec3 lunar_surface(vec3 local) {
	float limb = sqrt(max(0., 1. - dot(local, local)));
	vec3 p = local + moon_direction * limb;
	float maria = cloud_field(p*.64 + vec3(.67,.19,.4));
	float rock = cloud_field(p*3.7);
	float crust = smoothstep(.35, .62, maria + .22*(rock-.5));
	float reflectance = mix(.49, 1., crust) * (.58 + .42 * sqrt(limb));
	return vec3(1.71,1.78,1.86) * reflectance;
}

vec3 night(vec3 ray, bool cubemap) {
	float h = max(ray.y, 0.);
	float distance_to_moon = length(ray - moon_direction);
	vec3 color = mix(vec3(.008,.016,.047), vec3(.058,.102,.164), exp(-9.5*h));
	color += vec3(.08,.143,.191) * exp(-12. * distance_to_moon);
	if (cubemap) {
		color += vec3(.049,.075,.143) * smoothstep(-.5, .35, ray.y);
		color *= mix(.32, 1., smoothstep(-.24,.02,ray.y));
	} else if (!overcast) {
		float pixel = max(length(dFdx(ray)), length(dFdy(ray)));
		vec3 field = ray * vec3(.68, 3.86, .68);
		float broad = cloud_field(field);
		float fine = cloud_field(field.zxy * 3.42);
		float cirrus = smoothstep(.59,.81,broad + .29 * (fine - .5)) * (1. - smoothstep(.25,.74,h));
		float latitude = dot(ray, normalize(vec3(.48,.76,.332)));
		float belt = exp(-65.*latitude*latitude) * smoothstep(.09,.42,h);
		float clear = smoothstep(.035,.204,h) * smoothstep(.026,.22,distance_to_moon);
		vec3 points = stars(ray,pixel,83.);
		if (belt > .01) {
			float dust = cloud_field(ray * 2.085 + vec3(.59,.62,.28));
			color += vec3(.0045,.0047,.0091) * belt * smoothstep(.22,.73,dust+.22*(fine-.5));
			points += stars(vec3(ray.z,ray.y,-ray.x),pixel,177.) * (belt*.17);
		}
		color += points * clear * (1. - cirrus*.84);
		vec3 veil = mix(vec3(.038,.059,.101), vec3(.131,.192,.265), exp(-4.5*distance_to_moon));
		color = mix(color, veil, .34 * cirrus);
		color += vec3(.26,.34,.38) * exp(-81. * distance_to_moon);
		float radius = .0088;
		if (distance_to_moon < radius + pixel) {
			float disk = 1. - smoothstep(radius-.55*pixel, radius+.55*pixel, distance_to_moon);
			color = mix(color, lunar_surface((ray - moon_direction)/radius), disk);
		}
	}
	return color * (overcast ? .78 : 1.);
}

vec3 daylight_sky(vec2 uv, bool cubemap) {
	// Só o hemisfério superior do panorama contém céu fotografado.
	uv.x += align_sun.x;
	uv.y += min(align_sun.y * smoothstep(.16, .41, uv.y), max(0., .5 - uv.y) * horizon);
	vec3 radiance = texture(panorama, uv).rgb;
	if (contrast != 1.) {
		radiance = pow(clamp(radiance, vec3(.001), vec3(128.)), vec3(contrast));
	}
	radiance *= sky_tint;
	// Keep the photographic sun out of diffuse lighting. DirectionalLight3D
	// supplies the single solar source and casts shadows in the same direction.
	if (cubemap) {
		radiance = min(radiance, vec3(1.85));
	} else {
		radiance *= exposure;
	}
	return radiance;
}

void sky() {
	if (moonlit) {
		COLOR = night(EYEDIR, AT_CUBEMAP_PASS);
	} else {
		COLOR = daylight_sky(SKY_COORDS, AT_CUBEMAP_PASS);
	}
}
