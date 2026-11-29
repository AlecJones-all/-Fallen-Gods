shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, shadows_disabled;

// 远景背板：底部"苔绿灰雾"向上过渡到冷黑，给悬浮岛链与远景巨构一个可对比的底。
// 与第12关相比底色偏冷偏绿——法庭悬在仙灵荒原上空，没有余烬。

uniform vec3 low_color : source_color = vec3(0.070, 0.085, 0.070);
uniform vec3 high_color : source_color = vec3(0.030, 0.034, 0.038);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = smoothstep(-10.0, 42.0, world_pos.y);
	ALBEDO = mix(low_color, high_color, t);
}
