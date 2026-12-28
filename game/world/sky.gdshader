shader_type sky;

uniform sampler2D panorama : filter_linear, repeat_enable, source_color;
uniform vec2 align_sun = vec2(0.);
uniform vec3 sky_tint = vec3(1.);
uniform float contrast = 1.;
uniform float exposure = 1.;
uniform float horizon = 0.;

void sky() {
	vec2 uv = SKY_COORDS;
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
	if (AT_CUBEMAP_PASS) {
		radiance = min(radiance, vec3(1.85));
	} else {
		radiance *= exposure;
	}
	COLOR = radiance;
}
