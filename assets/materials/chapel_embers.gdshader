shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, blend_add;
varying float level;
varying float flicker;
void vertex(){
	level = VERTEX.y+0.5;
	float phase = dot(MODEL_MATRIX[3].xz,vec2(7.1,3.8));
	flicker = sin(TIME*4.1+phase);
	VERTEX.xz *= 1.33*pow(1.0-level,1.75)+0.035;
	VERTEX.x += level*level*(0.18*flicker+0.12*sin(level*6.0+TIME*3.0+phase));
	VERTEX.y += level*level*0.18*flicker;
}
void fragment(){
	float heat=clamp(1.0-level+flicker*0.07,0.0,1.0);
	ALBEDO = mix(vec3(1.5,0.105,0.007),vec3(1.65,0.72,0.12),heat*heat);
	ALPHA = (0.34+0.22*heat)*(1.0-smoothstep(0.70,1.0,level));
}
