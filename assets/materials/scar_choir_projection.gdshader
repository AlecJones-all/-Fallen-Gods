shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never;

// 第12关「塞维林投影」：半透明加色投影，菲涅尔金边 + 横向扫描线 + 轻微频闪。
// 投影必须始终"轮廓清楚"（22 号文档要求：台词期间轮廓仍清楚），
// 所以加色而不是透明：与暗背景叠加后整体提亮，不会糊成一团雾。

uniform vec3 body_color : source_color = vec3(0.30, 0.07, 0.34);
uniform vec3 rim_color : source_color = vec3(1.0, 0.78, 0.38);
uniform float rim_power : hint_range(0.5, 8.0) = 2.6;
uniform float body_energy : hint_range(0.0, 2.0) = 0.30;
uniform float scan_density : hint_range(1.0, 60.0) = 14.0;
uniform float flicker : hint_range(0.0, 1.0) = 0.22;

varying vec3 world_normal;
varying vec3 world_pos;
varying vec3 view_dir;

void vertex() {
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	view_dir = normalize(INV_VIEW_MATRIX[3].xyz - world_pos);
}

void fragment() {
	float fresnel = pow(1.0 - clamp(dot(normalize(world_normal), normalize(view_dir)), 0.0, 1.0), rim_power);
	// 横向扫描线：沿世界 Y 走，缓慢上移
	float scan = 0.55 + 0.45 * sin(world_pos.y * scan_density - TIME * 1.6);
	// 频闪：投影仪的呼吸感，随机相位
	float flick = 1.0 - flicker * (0.5 + 0.5 * sin(TIME * 9.3) * sin(TIME * 3.1 + 1.7));

	vec3 col = body_color * body_energy * scan * flick;
	col += rim_color * fresnel * 0.85 * flick;
	ALBEDO = col;
}
