shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, shadows_disabled;

// 远景背板：底部"疤色余烬"向上过渡到冷黑，给后殿巨构一个可对比的底。
// 与第6关相比底色更暖、更红一点（后殿的疤窗是全关最亮的元素）。

uniform vec3 low_color : source_color = vec3(0.110, 0.055, 0.050);
uniform vec3 high_color : source_color = vec3(0.032, 0.028, 0.036);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = smoothstep(-10.0, 42.0, world_pos.y);
	ALBEDO = mix(low_color, high_color, t);
}
