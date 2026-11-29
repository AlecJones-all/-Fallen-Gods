shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

// 第9关「债务线」：从穹顶织机架吊到原告/被告印记与卷宗龛的契约线。
// 无光照自发光；脉冲光点沿线从上往下跑（世界 Y 做相位，线是近垂直的）。
// 与第12关牵线的区别：基底是暗金而不是暗红——读作"金线"，不是"血线"。
// `flow` 由关卡脚本驱动：平时 0.3 左右，波次/判决节点拉满到 1.0。

uniform vec3 base_color : source_color = vec3(0.46, 0.30, 0.08);
uniform vec3 pulse_color : source_color = vec3(1.0, 0.80, 0.38);
uniform float flow_speed : hint_range(0.0, 3.0) = 0.50;
uniform float flow_scale : hint_range(0.05, 3.0) = 0.24;
uniform float flow : hint_range(0.0, 1.0) = 0.30;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = fract(world_pos.y * flow_scale - TIME * flow_speed);
	// 一个亮头拖一条暗尾，读作"债务沿着线被催收"
	float comet = smoothstep(0.86, 0.995, t) * smoothstep(1.0, 0.965, t);
	float comet_tail = smoothstep(0.30, 0.86, t) * 0.22;

	vec3 col = base_color + pulse_color * (comet * (0.9 * flow) + comet_tail * flow);
	ALBEDO = col;
	ALBEDO += pulse_color * flow * 0.10 * smoothstep(0.92, 1.0, sin(TIME * 2.2));
	ALPHA = 0.88;
}
