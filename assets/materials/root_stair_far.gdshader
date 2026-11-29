shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, shadows_disabled;

// 远景背板：一条从"近地暖黑"到"上方冷黑"的竖直渐变。
// 目的是给远处的巨构一个可对比的底，不然黑背景上的暗色肋骨等于没画。

uniform vec3 low_color : source_color = vec3(0.085, 0.045, 0.042);
uniform vec3 high_color : source_color = vec3(0.030, 0.026, 0.030);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = smoothstep(-12.0, 46.0, world_pos.y);
	ALBEDO = mix(low_color, high_color, t);
}
