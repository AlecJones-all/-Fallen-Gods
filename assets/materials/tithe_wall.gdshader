shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// 第2关墙体：白灰墙 + 墙脚湿污 + 竖向雨痕 + 剥落露砖。
// 与第4关礼拜堂的 chalk 不同：这条路是"有编制的教会设施"，白灰要脏、要潮、
// 要能看出被反复粉刷过的层层边界——所以剥落斑块用两级阈值，边缘带一圈浅色新灰。

uniform sampler2D wall_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D wall_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;

uniform vec3 wall_tint : source_color = vec3(0.395, 0.378, 0.342);
uniform vec3 grime_tint : source_color = vec3(0.100, 0.090, 0.078);
uniform vec3 brick_tint : source_color = vec3(0.245, 0.190, 0.150);
uniform vec3 streak_tint : source_color = vec3(0.135, 0.130, 0.120);

uniform float tex_scale : hint_range(0.05, 1.0) = 0.28;
uniform float grime_height : hint_range(0.3, 4.0) = 1.25;
uniform float grime_amount : hint_range(0.0, 1.0) = 0.70;
uniform float peel_amount : hint_range(0.0, 1.0) = 0.35;
uniform float streak_amount : hint_range(0.0, 1.0) = 0.45;
uniform float top_darken : hint_range(0.0, 1.0) = 0.26;
uniform float coping : hint_range(0.0, 1.0) = 0.0;   // 1 = 压顶石，换冷灰石质
uniform float block_amount : hint_range(0.0, 1.0) = 0.55;  // 错缝石砌的灰缝强度
uniform float course_h : hint_range(0.2, 1.2) = 0.62;      // 每皮石高度（米）

varying vec3 world_pos;
varying vec3 world_normal;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	return 0.56 * vnoise(p) + 0.28 * vnoise(p * 2.07) + 0.16 * vnoise(p * 4.13);
}

vec3 triplanar(sampler2D tex, vec3 p, vec3 n, float scale) {
	vec3 w = abs(n);
	w /= max(w.x + w.y + w.z, 0.0001);
	vec3 x = texture(tex, p.zy * scale).rgb;
	vec3 y = texture(tex, p.xz * scale).rgb;
	vec3 z = texture(tex, p.xy * scale).rgb;
	return x * w.x + y * w.y + z * w.z;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = normalize(world_normal);
	float y = world_pos.y;
	vec3 tex = triplanar(wall_tex, world_pos, n, tex_scale);
	vec3 col = wall_tint * (0.70 + 0.60 * tex.r);

	// —— 竖向雨痕：把噪声在 Y 上拉长 12 倍，再乘一个随高度的衰减
	float streak = fbm(vec2(world_pos.x + world_pos.z, y) * vec2(1.6, 0.13));
	streak = smoothstep(0.58, 0.92, streak) * (1.0 - smoothstep(0.0, 2.6, y));
	col = mix(col, streak_tint, streak * streak_amount);

	// —— 墙脚湿污：贴地最浓，1.25 m 以上基本没有
	float grime = (1.0 - smoothstep(0.0, grime_height, y)) * grime_amount;
	grime *= 0.62 + 0.55 * fbm(world_pos.xz * 1.4);
	col = mix(col, grime_tint, clamp(grime, 0.0, 1.0));

	// —— 剥落：两级阈值，外圈留一圈新灰（粉刷边界）
	float peel = fbm(world_pos.xz * 0.85 + vec2(world_pos.y * 0.6, 3.7));
	float hole = smoothstep(0.63, 0.66, peel) * peel_amount;
	float rim = smoothstep(0.585, 0.63, peel) * smoothstep(0.70, 0.66, peel) * peel_amount;
	col = mix(col, brick_tint * (0.8 + 0.4 * tex.r), hole);
	col = mix(col, wall_tint * 1.10, rim * 0.4);

	// —— 顶部压暗，压住正交俯视下墙顶的一条亮边
	col *= 1.0 - top_darken * smoothstep(1.9, 3.4, y);

	if (coping > 0.5) {
		col = vec3(0.170, 0.165, 0.155) * (0.75 + 0.55 * tex.r);
		col *= 0.86 + 0.20 * vnoise(world_pos.xz * 4.0);
	}

	// —— 错缝石砌：正交俯视下墙面没有缝就是一块塑料板，这是最省的一条层次
	float row = floor(y / course_h);
	float row_shift = mod(row, 2.0) * 0.62;
	float along = world_pos.x + world_pos.z;
	float bx = (along + row_shift) / 1.24;
	float jy = abs(fract(y / course_h) - 0.5);
	float jx = abs(fract(bx) - 0.5);
	float joint = smoothstep(0.435, 0.492, jy) * 1.0 + smoothstep(0.452, 0.495, jx) * 0.7;
	// 每块石头微差：同一面墙不会所有砖一个色
	float shade = hash(vec2(floor(bx), row));
	col *= 0.84 + 0.30 * shade;
	col *= 1.0 - clamp(joint, 0.0, 1.0) * block_amount;

	ALBEDO = col;
	ROUGHNESS = mix(0.93, 0.92, coping);
	SPECULAR = mix(0.30, 0.08, coping);
	METALLIC = 0.0;
	NORMAL_MAP = triplanar(wall_normal, world_pos, n, tex_scale);
	NORMAL_MAP_DEPTH = mix(0.75, 0.35, coping);
}
