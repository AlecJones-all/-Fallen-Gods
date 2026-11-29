shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

// 第12关「牵线」：从穹顶线架吊到傀儡身上的细线。
// 无光照自发光；脉冲光点沿线从上往下跑（世界 Y 做相位，线是近垂直的）。
// `flow` 由关卡脚本驱动：平时 0.35，领唱人抬手/波次开始时拉满到 1.0。

uniform vec3 base_color : source_color = vec3(0.42, 0.075, 0.06);
uniform vec3 pulse_color : source_color = vec3(1.0, 0.62, 0.30);
uniform float flow_speed : hint_range(0.0, 3.0) = 0.55;
uniform float flow_scale : hint_range(0.05, 3.0) = 0.24;
uniform float flow : hint_range(0.0, 1.0) = 0.35;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = fract(world_pos.y * flow_scale - TIME * flow_speed);
	// 一个亮头拖一条暗尾，读作"指令沿着线传下去"
	float comet = smoothstep(0.86, 0.995, t) * smoothstep(1.0, 0.965, t);
	float comet_tail = smoothstep(0.30, 0.86, t) * 0.22;

	vec3 col = base_color + pulse_color * (comet * (0.9 * flow) + comet_tail * flow);
	ALBEDO = col;
	// 远处脉冲头偶尔整段提亮：轻微频闪，提醒玩家"线是活的"
	ALBEDO += pulse_color * flow * 0.12 * smoothstep(0.92, 1.0, sin(TIME * 2.4));
	ALPHA = 0.88;
}
