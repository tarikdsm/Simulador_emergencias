shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform float clock = 0.;
void vertex() {
	float phase=clock*INSTANCE_CUSTOM.y*TAU+INSTANCE_CUSTOM.x;
	float d=abs(VERTEX.x);
	if(d>.108) {
		float flap=sin(phase-.48*d)*INSTANCE_CUSTOM.z;
		float span=d-.108;
		VERTEX.y+=span*sin(flap)+.064*sin(phase-1.2)*span*span;
		VERTEX.x=sign(VERTEX.x)*(.108+cos(flap)*span);
	}
}
void fragment() {
	ALBEDO=COLOR.rgb;
	ROUGHNESS=1.;
}
