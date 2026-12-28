// SPDX-License-Identifier: GPL-3.0-only
// A real opening in both skins. The simulation clock drives the brief
// deformation pulse, including slow motion and backward seeking.
shader_type spatial;
render_mode cull_disabled;

// Identical instance layout to coating.gdshader on this same MeshInstance.
#include "res://aircraft/structure.gdshaderinc"
#include "res://aircraft/frame.gdshaderinc"
#include "res://aircraft/impact.gdshaderinc"
#include "res://aircraft/wing_markings.gdshaderinc"

uniform sampler2D paint : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D detail_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tone : source_color;
uniform float roughness;
uniform float metal;
uniform vec4 hole;
uniform float age;
// Delay to the second skin, stone / cut ratio, entry side, transit over one diameter.
uniform vec4 sheet_timing = vec4(.0017, .28, 1., .0016);
varying float skin_age;
uniform bool preparing;
varying vec2 uv_detail;
varying vec3 axis;
varying vec3 offset;
varying float style;

// Normalized wing section restricted to the trapezoidal bay. Built from
// the same profile as wing_cut.gd. The outer vertices stay bit-for-bit
// identical to their neighbours, regardless of hit location.
uniform vec4 template_hole;

vec2 section_at(float x) {
	float k = (abs(x)-2.37)/2.94;
	return vec2(-.633 + .158*k, 1.604 - .378*k);
}

vec2 profile(vec2 q) {
	vec2 section = section_at(q.x);
	float t = clamp((q.y-section.x)/section.y, .0, 1.);
	float c = t < .4 ? .125*(.8*t-t*t) : (.2+.8*t-t*t)/18.;
	float h = .2969*sqrt(t)-.126*t-.3516*t*t+.2843*t*t*t-.1015*t*t*t*t;
	float x = abs(q.x)-.46;
	float y = .778+.029*x+section.y*(c+(.4-t)*(.027-.021*x/5.04));
	return vec2(y,section.y*.6*h);
}

vec2 project_ring(vec2 p) {
	// Pin the ray at the fixed perimeter of the panel. Its direction
	// then follows the actual centre, even on off-centre impacts.
	vec2 d = p - template_hole.xz;
	float r = length(d);
	vec2 ray = d / max(.0001,r);
	vec2 q = template_hole.xz;
	vec2 c = section_at(q.x);
	vec2 at = c.x + vec2(.18475,.739)*c.y;
	vec2 slope = (vec2(.18475,.739)*.378-.158)/2.94;
	vec2 dz = vec2(ray.y) - ray.x * slope;
	float sx = (q.x+4.81)/max(.00001,-ray.x);
	if (ray.x > .0) {
		sx = (-3.30-q.x)/ray.x;
	}
	float sz = min((q.y-at.x)/max(.00001,-dz.x), (at.y-q.y)/max(.00001,dz.y));
	vec2 dir = normalize(q+ray*min(sx,sz) - hole.xz);
	return hole.xz + dir * (hole.w + (r-template_hole.w)*min(1.,hole.w*4.));
}

void fit_bay(inout vec3 p, inout vec2 uv, float layer) {
	if (layer == .0 || layer == 2.) {
		return;
	}
	vec3 start = p+mount.xyz;
	vec3 actual = start;
	if (abs(layer)==1.) {
		actual.xz = project_ring(start.xz);
		vec2 old = profile(start.xz);
		vec2 section = profile(actual.xz);
		float fold = start.y - old.x - old.y*layer;
		actual.y = section.x + section.y*layer + fold*min(1.,hole.w*5.);
		uv = vec2(abs(actual.x)/5.6,(actual.z+.80)/3.8 + (layer<.0 ? .5 : .0));
	} else {
		vec2 old = section_at(start.x);
		if (layer == 3.) {
			actual.x = hole.x + sign(start.x-template_hole.x)*(hole.w+.088);
			vec2 section = section_at(actual.x);
			actual.z = section.x + section.y*(start.z-old.x)/old.y;
		} else {
			float dx = start.x - template_hole.x;
			float length_x = max(hole.w*.94,abs(dx)+hole.w-template_hole.w);
			actual.x = hole.x + sign(dx)*length_x;
			actual.z = hole.z + (start.z-template_hole.z)*(hole.w/template_hole.w);
		}
		vec2 before = profile(start.xz);
		vec2 after = profile(actual.xz);
		actual.y = after.x + (start.y-before.x) * after.y/max(.001,before.y);
	}
	p = actual - mount.xyz;
}

void vertex() {
	style = UV2.x;
	skin_age = age - (UV2.y * sheet_timing.z < .0 ? sheet_timing.x : .0);
	fit_bay(VERTEX,UV,UV2.y);
	offset = VERTEX + mount.xyz - hole.xyz;
	uv_detail = vec2(VERTEX.x + VERTEX.z * .68, VERTEX.y + VERTEX.z * .82);
	local = VERTEX - strike.xyz;
	crushed = 0.;
	if (age < .38 && abs(UV2.y)==1.) {
		float r = length(offset.xz);
		float collar = min(.047, hole.w * .188);
		float weight = 1. - smoothstep(hole.w, hole.w + collar - .001, r);
		float t = max(.0, skin_age);
		float transit = max(.0005, sheet_timing.w);
		// The leading hemisphere pushes the skin first. The teeth then
		// open in a slightly irregular wave around the impact centre.
		float seed = dot(offset.xz,vec2(53.,87.));
		float grow = smoothstep(transit * .39, .018 + .003*sin(seed), t);
		float bore = sheet_timing.y * sqrt(smoothstep(.0, transit * .51, t));
		float opening = max(.006, mix(bore,1.,grow));
		float wave = sin(t * 116. - offset.x * 9. + offset.z * 5.);
		float decay = exp(-t * 16.) * min(1., 6. * hole.w);
		VERTEX.xz -= offset.xz * ((1. - opening) * weight);
		VERTEX.y += weight * decay * (.029 * wave - .018) * smoothstep(.0,transit,t);
	}
	flex_wing(VERTEX, NORMAL);
	if (strike.w > .0) {
		crushed = crumple(VERTEX,NORMAL);
	}
	vec3 up = abs(NORMAL.y) > .97 ? vec3(1.,0.,0.) : vec3(0.,1.,0.);
	axis = MODELVIEW_NORMAL_MATRIX * normalize(cross(NORMAL, up));
	if (preparing) {
		VERTEX = vec3(.0);
	}
}

void fragment() {
	vec3 dye = tone.rgb * texture(paint, wing_markings(UV)).rgb;
	vec3 field = texture(detail_map, uv_detail * 1.18).rgb - .5;
	float detail = field.r * 1.32 + field.g * .42 + field.b * .19;
	vec3 tx = normalize(axis);
	vec3 ty = cross(NORMAL,tx);
	NORMAL = normalize(NORMAL + (tx*field.r + ty*field.g) * .013);
	ALBEDO = max(vec3(.0), dye * vec3(1.01,1.016,1.012) * (1. + detail * .049));
	METALLIC = metal;
	ROUGHNESS = clamp(roughness + detail*.045, .12, 1.);
	CLEARCOAT = .38;
	CLEARCOAT_ROUGHNESS = .205;
	if (crushed > .02) {
		scuff(ALBEDO,ROUGHNESS,METALLIC,NORMAL,CLEARCOAT,VERTEX,field);
	}
	float radius = length(offset.xz);
	float range = min(.066, .38 * hole.w);
	if (style > .01 || radius < hole.w + range + .034) {
		float variation = noise3(offset * 99.) - .5 + field.r * .14;
		float fracture = radius-hole.w + variation*.023;
		float bare = 1. - smoothstep(.008, .027, fracture);
		float stain = 1. - smoothstep(.014, range + .02, fracture);
		vec3 raw = vec3(.245,.262,.283) * (.83 + variation * .58);
		float scorch = smoothstep(.02, .22, style) * .54 + .36;
		ALBEDO = mix(ALBEDO,vec3(.039,.028,.017),stain*scorch);
		ALBEDO = mix(ALBEDO,raw,bare);
		METALLIC = mix(METALLIC,.81,bare);
		ROUGHNESS = mix(ROUGHNESS,.45 + .27*variation,stain);
		CLEARCOAT *= 1. - stain;
		if (style > .58) {
			// Oxidized underside and exposed spars are in the shadow of
			// the upper skin. Torn, freshly exposed edges catch sunlight.
			ALBEDO = raw * (style < 1.3 ? .87 : .158);
			if (style > 2.8) {
				ALBEDO = vec3(.126,.116,.062) * (.79 + variation*.62 + (style-3.0));
			}
			METALLIC = style < 1.3 ? .53 : .42;
			ROUGHNESS = .41 + variation*.21;
			CLEARCOAT = .0;
		}
		float glint = smoothstep(.0,.0014,skin_age) * exp(-max(skin_age,.0)*68.);
		EMISSION = vec3(1.,.59,.26) * bare * glint * 1.86;
	}
	if (!FRONT_FACING && style < .05) {
		ALBEDO = vec3(.072,.071,.057) + detail*.017;
		METALLIC = .34;
		ROUGHNESS = .69;
		CLEARCOAT = .0;
	}
	if (soil.w != .0) {
		contamination(ALBEDO,ROUGHNESS,METALLIC,NORMAL,CLEARCOAT,field,tx,ty);
	}
}
