shader_type spatial;
uniform vec4 stone_tint : source_color = vec4(0.85,0.83,0.78,1.0);
varying vec3 pos;
varying vec3 face;
void vertex(){
	pos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	face=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
float dust(vec2 p){
	vec2 f=fract(p), i=floor(p);f=f*f*(3.-2.*f);
	vec4 h=fract(sin(dot(i,vec2(13.1,73.7))+vec4(0,13.1,73.7,86.8))*12716.43);
	return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}
void fragment(){
	vec3 n=abs(normalize(face));
	vec2 uv=n.y>0.68?pos.xz:vec2(n.x>n.z?pos.z:pos.x,pos.y);
	float broad=dust(uv*1.35);
	float speck=dust(uv*6.7)*0.67+dust(uv*20.)*0.33;
	vec2 brick=uv*vec2(0.86,2.1);
	brick.x+=0.5*mod(floor(brick.y),2.);
	vec2 grid=min(fract(brick),1.-fract(brick));
	float edge=min(grid.x,grid.y);
	float joint=smoothstep(0.004,0.026+0.024*speck,edge);
	float patina=(0.63+0.23*broad+0.23*speck)*mix(0.68,1.,joint);
	ALBEDO=stone_tint.rgb*patina*mix(vec3(0.87,0.92,1.0),vec3(1.03,0.99,0.91),broad);
	ROUGHNESS=0.87;
}
