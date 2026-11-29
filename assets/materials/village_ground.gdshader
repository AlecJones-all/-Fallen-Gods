shader_type spatial;
// 第 1 关地面：风扫雪纹 / 踩实的村道 / 墙脚焦土 / 炭粒 / 灰下余烬。
//
// 为什么地面要单独一支：这一关 60% 的画面是地面，一块均匀的雪面会让整张图
// 读成"白纸上的几块黑"。所有信息都刷在这支 shader 里，不用几何贴片——
// `_overlay` 那种薄片在 40—48° 俯视下会露出生硬的直边（村道那一版就是这样被否的）。
//
// 三条硬规则（第 4 关地面闪烁 + 第 6 关裂缝的教训）：
// 1. 所有细线（车辙、村道边、裂缝）按 `fwidth` 取宽，远处融进底色而不是变成粗条；
// 2. 村道边界必须用世界噪声打碎，不允许沿某个 x 值画一条直边；
// 3. 明度分层要够狠：雪 0.62—0.85 / 村道 0.44 / 焦土 0.10，三层同色就等于没有分层。

render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 snow_color : source_color = vec4(0.56, 0.61, 0.72, 1.0);
uniform vec4 snow_hi : source_color = vec4(0.82, 0.87, 0.96, 1.0);
uniform vec4 path_color : source_color = vec4(0.048, 0.046, 0.052, 1.0);
uniform vec4 ash_color : source_color = vec4(0.020, 0.019, 0.023, 1.0);
uniform vec4 earth_color : source_color = vec4(0.075, 0.062, 0.055, 1.0);
uniform vec4 ember_color : source_color = vec4(1.0, 0.36, 0.09, 1.0);

uniform float ash_amount : hint_range(0.0, 1.0) = 0.82;
uniform float ember_amount : hint_range(0.0, 2.0) = 0.04;
/// 踩实的村道：半宽（m）、南端（来路侧）与北端（院子侧）的淡出
uniform float lane_half = 5.0;
uniform float lane_near = 26.0;
uniform float lane_far = -10.0;
/// 摇篮院的无雪圈：圆心与半径（世界 xz）
uniform vec2 clear_center = vec2(-3.4, -12.4);
uniform float clear_radius = 2.4;
uniform float noise_scale = 0.20;
uniform float graybox : hint_range(0.0, 1.0) = 0.0;

varying vec3 w_pos;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash13(i);
	float n100 = hash13(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash13(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash13(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash13(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash13(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash13(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash13(i + vec3(1.0, 1.0, 1.0));
	return mix(
		mix(mix(n000, n100, f.x), mix(n010, n110, f.x), f.y),
		mix(mix(n001, n101, f.x), mix(n011, n111, f.x), f.y),
		f.z);
}

/// 一条带软边的条纹：`width` 是总宽，`foot` 是一像素多少米。
float band(float v, float center, float width, float foot) {
	float w = max(width * 0.5, foot * 1.1);
	return 1.0 - smoothstep(0.0, w, abs(v - center));
}

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = w_pos.xz;
	float foot = max(fwidth(p.x), fwidth(p.y));

	// 风扫方向对齐镜头 yaw 22°，雪纹因此是"斜着扫过去"的，不是横平竖直。
	vec2 dir = vec2(0.375, 0.927);
	float along = dot(p, dir);
	float across = dot(p, vec2(-dir.y, dir.x));

	float n1 = vnoise(vec3(p * noise_scale, 0.0));
	float n2 = vnoise(vec3(p * noise_scale * 4.1, 3.7));
	float grit = vnoise(vec3(p * 7.0, 1.0));
	// 拉长的低频噪声 = 风扫出来的雪垄；横跨 0.85、顺风 0.09，比例 9:1
	float drift = vnoise(vec3(across * 0.85, along * 0.09, 2.0));
	float drift2 = vnoise(vec3(across * 2.3, along * 0.22, 5.0));

	// 大尺度对比收窄：0.5 的振幅落在 3—5 m 上就是一片"雾斑"，看着像地面起了雾。
	vec3 col = mix(snow_color.rgb, snow_hi.rgb,
		clamp(0.38 + 0.30 * drift + 0.20 * drift2 + 0.14 * n2, 0.0, 1.0));

	// 踩实的村道：边界用 n1 打碎，绝不允许沿固定 x 画直边。
	float halfw = lane_half + (n1 - 0.5) * 1.9;
	float lane = 1.0 - smoothstep(halfw - 0.8, halfw + 0.8, abs(p.x));
	lane *= smoothstep(lane_far - 1.5, lane_far + 2.5, p.y);
	lane *= 1.0 - smoothstep(lane_near - 3.0, lane_near + 1.0, p.y);
	lane *= clamp(0.72 + 0.55 * n2, 0.0, 1.0);

	// 车辙：两条与中轴平行的压实带，压得更暗、更亮（湿）
	float rut = band(abs(p.x), 1.65, 1.0, foot) + band(abs(p.x), 3.35, 0.7, foot) * 0.65;
	col = mix(col, path_color.rgb * (0.86 + 0.42 * grit), lane * 0.82);
	col *= 1.0 - rut * lane * 0.34;

	// 焦土：街沿、村尾与噪声斑块。村道两侧压到近黑，画面才有"框"。
	float side = smoothstep(lane_half + 0.3, lane_half + 1.9, abs(p.x));
	float tail = 1.0 - smoothstep(-27.0, -19.5, p.y);
	float trench = (1.0 - smoothstep(1.4, 3.2, abs(p.x))) * (1.0 - smoothstep(-31.5, -23.0, p.y));
	// 斑点权重压到 0.08：0.30 时整片雪面会长出 3—5 m 的深色圆斑，
	// 俯视下像地面起了霉/雾，而不是踩脏的雪。焦土只留在街沿与村尾。
	float blotch = smoothstep(0.52, 0.80, n2);
	float ash = clamp(side * 0.94 + tail * 0.95 + trench * 0.5 + blotch * 0.08 - 0.08, 0.0, 1.0);
	ash *= ash_amount;

	// 摇篮院的无雪圈：雪被踩化、露出冻土，焦点才站得住。
	float clear = 1.0 - smoothstep(clear_radius - 0.6, clear_radius + 1.3, distance(p, clear_center));
	col = mix(col, earth_color.rgb * (0.84 + 0.38 * grit), clear * 0.88);
	ash *= 1.0 - clear * 0.75;

	col = mix(col, ash_color.rgb * (0.78 + 0.52 * grit), ash);

	// 中频雪壳：0.6—1.2 m 的冻雪块，把上面 3—5 m 的大斑打碎成"雪面"而不是"雾面"。
	float mid = vnoise(vec3(p * 1.6, 13.0)) * 0.6 + vnoise(vec3(p * 4.2, 17.0)) * 0.4;
	col *= 0.93 + 0.15 * mid;

	// 炭粒：高频点状，只在焦土里出现；远处按 footprint 淡出，否则会爬。
	float speck = smoothstep(0.62, 0.85, vnoise(vec3(p * 11.0, 9.0)));
	float speck_fade = 1.0 - smoothstep(0.04, 0.14, foot);
	col *= 1.0 - speck * ash * 0.55 * speck_fade;

	// 余烬裂缝：脊状噪声取窄带，只活在焦土深处；阈值一松整片雪地会长血管。
	float ridge = 1.0 - abs(vnoise(vec3(p * 1.35, 7.3)) * 2.0 - 1.0);
	float crack = smoothstep(0.93, 0.995, ridge) * pow(clamp(ash, 0.0, 1.0), 2.2) * ember_amount;
	crack *= 1.0 - smoothstep(0.03, 0.12, foot);

	if (graybox > 0.5) {
		ALBEDO = vec3(0.52, 0.53, 0.55);
		EMISSION = vec3(0.0);
		ROUGHNESS = 0.9;
		METALLIC = 0.0;
	} else {
		ALBEDO = col * (0.95 + 0.10 * grit);
		EMISSION = ember_color.rgb * crack * 0.55;
		// 踩实的雪泥比松雪更亮一点，焦土最哑
		ROUGHNESS = mix(mix(0.95, 0.62, lane), 0.98, ash);
		METALLIC = 0.0;
	}
}
