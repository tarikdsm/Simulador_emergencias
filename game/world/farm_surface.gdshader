// SPDX-License-Identifier: GPL-3.0-only
shader_type spatial;
render_mode cull_back, diffuse_burley;

uniform sampler2D finish_map : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D patina : filter_linear_mipmap, repeat_enable;
uniform sampler2D shoots : filter_linear_mipmap, repeat_enable;
uniform float night = 0.0;
varying vec4 paint;
varying vec2 cloth;
varying vec3 across;
varying flat float lit_room;
varying vec2 wall;

void vertex() {
	paint = INSTANCE_CUSTOM;
	lit_room = 0.;
	if (paint.a == 10. && length(MODEL_MATRIX[1].xyz) > 1.) {
		// Escolha estável por vidraça, inclusive ao rever o voo.
		float light = fract(dot(MODEL_MATRIX[3].xz, vec2(.43195,.76319)));
		lit_room = night * smoothstep(.32,.96,light);
	}
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz),
		length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
	vec3 local = VERTEX * size;
	wall = vec2(0.);
	if ((paint.a == 0. || paint.a == 6.) && size.y > 2.36 && min(size.x,size.z) > 3.45) {
		// Keep the shade of the eaves and the dirt at the foot of masonry
		// when the rafters or dynamic shadow are too small to resolve.
		wall = vec2(VERTEX.y + .5, 1.);
	}
	vec3 n = abs(NORMAL);
	bool side = n.x > max(n.y,n.z);
	bool top = n.y >= max(n.x,n.z);
	vec3 axis = side ? vec3(0.,0.,1.) : vec3(1.,0.,0.);
	across = normalize((MODELVIEW_MATRIX * vec4(axis,0.)).xyz);
	cloth = side ? local.zy : (top ? local.xz : local.xy);
	if (paint.a == 1. || (paint.a == 4. && size.y < .25)) {
		cloth = side ? local.zx : local.xz;
	}
	if (paint.a != 7.) {
		cloth += floor(MODEL_MATRIX[3].xz)*.181;
	}
	if (paint.a > 10.5) {
		vec3 world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
		float bud = .083 * sin(world.x * 13.75 + world.z * 8.2);
		bud += .056 * cos(world.z * 19.81 + world.y * 16.4);
		VERTEX.xyz += NORMAL * bud;
		cloth = world.xz + world.y * vec2(.46, .29);
		wall.x = VERTEX.y + .5;
	}
}

void fragment() {
	float style = round(paint.a);
	vec3 tint = paint.rgb;
	float metal = .0;
	float rough = .86;
	float strength = 0.;
	if (style < 7.5) {
		vec2 units = vec2(3.75);
		strength = .28;
		if (style == 1.) {
			units = vec2(2.07,2.34);
			strength = .47;
			rough=.75;
		} else if (style == 2.) {
			units=vec2(2.16,2.48);
			strength=.39;
		} else if (style == 3.) {
			units=vec2(1.74,3.);
		} else if (style == 4.) {
			units=vec2(2.05,3.);
			metal=.46;
			rough=.59;
			strength=.43;
		} else if (style == 6.) {
			units=vec2(2.48,2.28);
		} else if (style == 7.) {
			units=vec2(1.1,1.86);
			metal=.32;
			rough=.19;
		}
		vec2 position = cloth/units;
		vec2 page = vec2(mod(style,4.),floor(style/4.));
		vec2 texel_span = vec2(256./1088.,256./544.);
		vec2 address = page*vec2(.25,.5) + (fract(position) + .03125)*texel_span;
		vec2 dx = dFdx(position)*texel_span;
		vec2 dy = dFdy(position)*texel_span;
		vec3 sample_rgb = textureGrad(finish_map,address,dx,dy).rgb*2.-1.;
		float blend = 1.-smoothstep(.08,.6,length(fwidth(position)));
		tint *= 1.+sample_rgb.r*blend;
		vec3 tx=normalize(across);
		vec3 ty=cross(NORMAL,tx);
		NORMAL=normalize(NORMAL+blend*strength*(tx*sample_rgb.g+ty*sample_rgb.b));
		if (style == 1. || style == 4.) {
			// Streaks run down each slope. The broad patches of old tiles
			// and oxide outlive the individual rows on a distant roof.
			float damp = texture(patina, cloth / vec2(6., 23.)).g;
			float lichen = texture(patina, cloth / 36.).r;
			float rust = smoothstep(.60, .87, damp + .52 * (lichen - .55));
			vec3 stain = style == 4. ? vec3(.103,.047,.025) : vec3(.062,.056,.033);
			tint = mix(tint, stain, rust * .48);
			tint *= vec3(.86,.89,.92) * (.68 + .69 * damp);
			rough += .16 * rust;
			metal *= 1. - rust;
		}
		if (wall.y > .5) {
			float streak = texture(patina, cloth / vec2(5., 19.)).g - .5;
			float eaves = smoothstep(.69, .97, wall.x + .21 * streak);
			float earth = 1. - smoothstep(.0, .26, wall.x + .26 * streak);
			tint = mix(tint, vec3(.113,.072,.045), .62 * earth);
			tint *= .83 + .55 * streak - .44 * eaves;
		}
	} else if (style == 9.) {
		metal=.60;
		rough=.47;
	} else if (style == 10.) {
		metal=.36;
		rough=.18;
		EMISSION = vec3(.90,.48,.18)*lit_room;
	} else if (style > 10.5) {
		vec3 leaves = texture(shoots, cloth / 11.7).rgb - .5;
		float leaf = clamp(.84 + leaves.b * 2.35, .25, 1.59);
		tint *= leaf * mix(.35, 1., smoothstep(.13, .99, wall.x));
		NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * vec3(leaves.x, .0, leaves.y) * .93);
	}
	ALBEDO=tint;
	METALLIC=metal;
	ROUGHNESS=rough;
}
