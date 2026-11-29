shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// 第 8 关「腺海」海面。
//
// 三条硬约束（都是本项目正交相机实测出来的）：
// 1. 正交 45°/−55° 俯视下水面几乎正对镜头，**反射与 SSR 拿不到有效信息**，
//    深度只靠"颜色分层 + 自发光脉络"表达，不靠镜面。
// 2. 水面是一整块 300×210 m 的平面，法线不能靠贴图，用解析导数逐像素算，
//    否则 1 px 一个法线抖动，整片海会闪。
// 3. 近岸变浅用的是**离岸距离**，不是深度缓冲：正交相机下深度缓冲精度白白浪费，
//    而岸线位置是关卡里已知的常量（shore_z / shore_x），直接传进来更稳。

uniform vec4 deep_color : source_color = vec4(0.072, 0.090, 0.126, 1.0);
uniform vec4 shallow_color : source_color = vec4(0.185, 0.185, 0.250, 1.0);
uniform vec4 vein_color : source_color = vec4(0.36, 0.76, 0.72, 1.0);
uniform float opacity : hint_range(0.0, 1.0) = 0.93;
uniform float normal_strength : hint_range(0.0, 4.0) = 1.1;
uniform float vein_glow : hint_range(0.0, 3.0) = 0.34;
uniform float pulse_period = 12.0;
// 岸线位置：主岸在 Z = shore_z，两侧岸在 |X| = shore_x（米）。
uniform float shore_z = -30.0;
uniform float shore_x = 17.0;
// 浅水带宽度：离岸多少米之内算浅滩。
uniform float shallow_band = 14.0;
// 0 = 低潮，1 = 高潮。只影响浅带的宽窄与反照率，不移动几何（Y 由脚本控）。
uniform float tide : hint_range(0.0, 1.0) = 0.5;

varying vec3 v_world;

vec2 wave_slope(vec2 p, float t) {
	vec2 d = vec2(0.0);
	d += cos(dot(p, vec2(0.19, 0.34)) + t * 0.55) * 0.55 * vec2(0.19, 0.34);
	d += cos(dot(p, vec2(-0.41, 0.13)) - t * 0.82) * 0.32 * vec2(-0.41, 0.13);
	d += cos(dot(p, vec2(0.07, -0.55)) + t * 1.13) * 0.18 * vec2(0.07, -0.55);
	return d;
}

void vertex() {
	v_world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = TIME;
	vec2 p = v_world.xz;

	// 离岸距离：主岸（Z 方向）与两侧岸（X 方向）取较小值，0 就是岸边。
	float off_sea = shore_z - v_world.z;
	float off_side = abs(v_world.x) - shore_x;
	float shore_dist = max(min(off_sea, off_side), 0.0);

	// 高潮时浅带外扩，退潮时收窄，读起来像潮水在爬。
	float band = shallow_band * (0.72 + 0.42 * tide);
	float shallow = 1.0 - smoothstep(0.0, band, shore_dist);

	vec2 slope = wave_slope(p, t) * normal_strength;
	vec3 world_normal = normalize(vec3(-slope.x, 1.0, -slope.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_normal, 0.0)).xyz);

	// 相机世界坐标在 INV_VIEW_MATRIX 的平移列，不是 VIEW_MATRIX。
	vec3 view_dir = normalize(INV_VIEW_MATRIX[3].xyz - v_world);
	float fres = pow(1.0 - clamp(dot(world_normal, view_dir), 0.0, 1.0), 3.5);
	vec3 base = mix(deep_color.rgb, shallow_color.rgb, shallow * (0.66 + 0.28 * tide));
	base += shallow_color.rgb * fres * 0.55;

	// 生物发光脉络：取等值线（scalar 场的近零带），不是 sin×sin。
	// 上一版用乘积，得到一个一个的光斑网格，俯视下像水面上铺了一地荧光蛋。
	float warp = sin(p.x * 0.09 + p.y * 0.07 + t * 0.15);
	float field = sin(p.x * 0.55 + warp * 2.2) * 0.6
		+ sin(p.y * 0.47 - warp * 1.5 + t * 0.11) * 0.4;
	float line = 1.0 - smoothstep(0.0, 0.030, abs(field - 0.15));
	// 大尺度补丁：脉络只在几片区域出现，不能整片海都在发亮。
	float patch = smoothstep(0.45, 0.95, sin(p.x * 0.055 - t * 0.05) * sin(p.y * 0.048 + t * 0.04));
	float pulse = 0.5 + 0.5 * sin(t * TAU / pulse_period);
	// 岸边水浅、脉络更密；深海只剩偶尔一两道。
	float vein_local = line * patch * (0.35 + 0.65 * shallow);

	// 俯视下 N·L 几乎恒定，水面会读成一块死板的色块；
	// 让波纹直接调制反照率，才有"水面在动"的最低信息量。
	float ripple = sin(dot(p, vec2(0.19, 0.34)) + t * 0.55) * 0.5
		+ sin(dot(p, vec2(-0.41, 0.13)) - t * 0.82) * 0.5;

	// 岸线亮边：俯视下水面与滩面都是暗色时，只有这条 2—3 m 的亮边
	// 能把"岸在哪里"读出来。没有它，整块沙滩像浮在虚空里的毯子。
	float rim = 1.0 - smoothstep(0.0, 3.2, shore_dist);
	base += vec3(0.10, 0.125, 0.155) * rim;

	ALBEDO = base * (0.90 + 0.12 * ripple);
	ROUGHNESS = mix(0.09, 0.30, shallow);
	METALLIC = 0.10;
	SPECULAR = 0.45;
	ALPHA = mix(opacity, min(opacity + 0.06, 1.0), shallow);
	EMISSION = vein_color.rgb * vein_local * vein_glow * (0.45 + 0.55 * pulse);
}
