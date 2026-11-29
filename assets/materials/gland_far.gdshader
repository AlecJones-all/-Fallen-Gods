shader_type spatial;
render_mode diffuse_burley, cull_back;

// 第 8 关「腺海」远景腺柱 / 漂浮器官。
//
// 远景件只有一个任务：让海看起来"没有尽头"，同时不许抢戏。
// 上一版用 `far` 平色（#3b4155）+ 锥体，俯视下读成一块块贴纸；
// 这里补三件事：
//   1. 竖直渐变：柱脚沉进海雾，柱头略微提亮 —— 读得出"高"
//   2. 贴水面的消隐：柱脚与水面之间不能有硬边，否则一眼假
//   3. 极低强度的脉络自发光：和海的发光同色系，但只到"若有若无"

uniform vec4 base_color : source_color = vec4(0.14, 0.155, 0.21, 1.0);
uniform vec4 top_color : source_color = vec4(0.30, 0.32, 0.42, 1.0);
uniform vec4 mist_color : source_color = vec4(0.105, 0.115, 0.16, 1.0);
uniform vec4 vein_color : source_color = vec4(0.36, 0.72, 0.68, 1.0);
uniform float column_height = 34.0;
uniform float fade_height = 5.0;
uniform float vein_amount = 0.10;
uniform float pulse_period = 12.0;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// 柱脚沉进海雾：从水面往上一小段内渐隐到雾色，硬边就没了。
	float h = clamp(v_world.y / column_height, 0.0, 1.0);
	vec3 col = mix(base_color.rgb, top_color.rgb, pow(h, 0.75));
	float foot = 1.0 - smoothstep(-1.0, fade_height, v_world.y);
	col = mix(col, mist_color.rgb, foot * 0.85);

	// 脉络：低频竖向条纹，只在水线以上一点出现
	float stripe = sin(v_world.x * 1.7 + v_world.z * 1.3 + h * 6.0) * 0.5 + 0.5;
	float vein = smoothstep(0.72, 1.0, stripe) * smoothstep(0.0, 0.25, h) * (1.0 - foot);
	float pulse = 0.55 + 0.45 * sin(TIME * 6.2831853 / pulse_period);

	ALBEDO = col;
	ROUGHNESS = 0.96;
	METALLIC = 0.0;
	EMISSION = vein_color.rgb * vein * vein_amount * pulse;
}
