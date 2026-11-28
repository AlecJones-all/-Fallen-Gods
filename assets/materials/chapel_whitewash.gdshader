shader_type spatial;
render_mode cull_disabled;
uniform sampler2D relief_colour : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D relief_normal : hint_normal, filter_linear_mipmap_anisotropic;
void fragment(){
	vec3 original=texture(relief_colour,UV).rgb;
	float value=dot(original,vec3(0.30,0.58,0.12));
	float lime=smoothstep(0.015,0.32,value);
	ALBEDO = mix(original*0.90,vec3(0.58,0.53,0.44)*sqrt(max(value,0.0))+vec3(0.085,0.081,0.074),0.35+0.55*lime);
	NORMAL_MAP=texture(relief_normal,UV).rgb;
	ROUGHNESS=0.89;
}
